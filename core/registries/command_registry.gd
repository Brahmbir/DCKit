# Flat case-sensitive map of command name → CommandDefinition.
# "player.warp" and "Player.Warp" are distinct keys.
# Rules:
#   register   — validates name, rejects collision (first-write wins)
#   unregister — rejects if locked or absent
#   lock/unlock — toggles locked flag only
#
# Aliases
#   Stored in _aliases (alias → primary name).  Aliases are transparent:
#   has(), get_definition(), get_handler() all resolve through them.
#   get_all() / get_matching() operate on PRIMARY names only — no duplicates.
#   get_alias_matches() gives autocomplete the alias labels it needs.
extends "./registry_base.gd"


# Validates name then stores the definition and all its aliases.
# Returns false + warns on invalid name, collision, or bad alias.
func register(def: DCDefinition, owner: String = "") -> bool:
	if def == null:
		push_warning("CommandRegistry: register() — definition is null.")
		return false

	var err := _check_new(def.name)
	if err != "":
		push_warning("CommandRegistry: register('%s') — %s" % [def.name, err])
		return false

	_insert(def, owner)
	var requested := def.aliases.duplicate()
	def.clear_aliases()
	for a in requested:
		add_alias(def.name, a)
	return true


# Removes a command and all its aliases. Returns false + warns if locked or absent.
func unregister(name: String) -> bool:
	var def: DCDefinition = get_definition(name)

	if def == null:
		push_warning("CommandRegistry: unregister('%s') — not found." % name)
		return false

	if def.locked:
		push_warning("CommandRegistry: '%s' is locked — unregister denied." % name)
		return false

	_remove(def.name)
	return true


## Replaces the param at `index` with a copy of `param`: name, description, spec and flags all come from it
## (an empty name becomes argN). On a free command a missing slot, and any gap before it, is created first.
func set_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	var def := _slot_def(command, index, param)
	if def == null or not _ensure_slots(def, index + 1):
		return false
	def.params[index] = _clone_param(param, index)
	return true


## Merges `param` into the param at `index`: a non-empty name / description wins, the spec merges key by key,
## and is_rest / expects_value can only be turned on. Missing slots are created as in set_param.
func merge_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	var def := _slot_def(command, index, param)
	if def == null or not _ensure_slots(def, index + 1):
		return false
	_merge_into(def.params[index], param)
	return true


## set_param for a positional list. null skips a slot; nothing is applied if the list can't be applied whole.
func set_param_list(command: String, params: Array) -> bool:
	var def := _list_def(command, params)
	if def == null:
		return false
	for i in params.size():
		if params[i] != null:
			def.params[i] = _clone_param(params[i], i)
	return true


## merge_param for a positional list. null skips a slot; nothing is applied if the list can't be applied whole.
func merge_param_list(command: String, params: Array) -> bool:
	var def := _list_def(command, params)
	if def == null:
		return false
	for i in params.size():
		if params[i] != null:
			_merge_into(def.params[i], params[i])
	return true


## Appends a new param after the existing ones.
func add_param(command: String, param: DCDefinition.Param) -> bool:
	var def := get_definition(command)
	return false if def == null else insert_param(command, def.params.size(), param)


## Inserts a new param at `index`; the later ones move up. Free commands only.
func insert_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	var def := get_definition(command)
	if def == null or param == null or index < 0 or index > def.params.size():
		push_warning("CommandRegistry: cannot insert a param into '%s' at %d." % [command, index])
		return false
	if not _can_reshape(def, "insert a param") or not _within_cap(def, def.params.size() + 1):
		return false
	def.params.insert(index, _clone_param(param, index))
	return true


## Removes the param at `index`; the later ones move down. Free commands only.
func remove_param(command: String, index: int) -> bool:
	var def := get_definition(command)
	if def == null or index < 0 or index >= def.params.size():
		push_warning("CommandRegistry: cannot remove param %d of '%s'." % [index, command])
		return false
	if not _can_reshape(def, "remove a param"):
		return false
	def.params.remove_at(index)
	return true


## Read-only access: these return detached copies, never the live params, so a caller can't change a command
## through them (use set_param / merge_param for that).
func get_param(command: String, index: int) -> DCDefinition.Param:
	var def := get_definition(command)
	if def == null or index < 0 or index >= def.params.size():
		return null
	return _clone_param(def.params[index], index)


func get_params(command: String) -> Array:
	var out := []
	var def := get_definition(command)
	if def == null:
		return out
	for i in def.params.size():
		out.append(_clone_param(def.params[i], i))
	return out


## -1 for an unknown command.
func get_param_count(command: String) -> int:
	var def := get_definition(command)
	return -1 if def == null else def.params.size()


func is_fixed_arity(command: String) -> bool:
	var def := get_definition(command)
	return def != null and def.is_fixed_arity


# lock/unlock accept both primary names and aliases.
func lock(name: String) -> bool:
	return _set_locked(name, true)


func unlock(name: String) -> bool:
	return _set_locked(name, false)


func _set_locked(name: String, value: bool) -> bool:
	var def := get_definition(name)
	if def == null:
		push_warning(
			"CommandRegistry: cannot %s unknown command '%s'."
			% ["lock" if value else "unlock", name]
		)
		return false
	def.locked = value
	return true


func get_aliases(command: String) -> PackedStringArray:
	var def := get_definition(command)
	return def.aliases if def else PackedStringArray()


func add_alias(command: String, alias: String) -> bool:
	var def := get_definition(command)
	if def == null:
		push_warning("CommandRegistry: add_alias — '%s' not found." % command)
		return false
	var err := _alias_error(def.name, alias)
	if err != "":
		push_warning("CommandRegistry: alias '%s' for '%s' — %s" % [alias, def.name, err])
		return false
	def.alias(alias)
	_link_alias(def.name, alias)
	return true


func remove_alias(alias: String) -> bool:
	var key: String = _aliases.get(_key(alias), "")
	if key.is_empty():
		return false
	_defs[key].unalias(alias)
	_unlink_alias(alias)
	return true


func clear_aliases(command: String) -> bool:
	var def := get_definition(command)
	if def == null:
		push_warning("CommandRegistry: cannot clear aliases of unknown command '%s'." % command)
		return false
	for a in def.aliases:
		_unlink_alias(a)
	def.clear_aliases()
	return true


# Replaces all aliases. Returns false if any one was rejected (the rest still apply).
func set_aliases(command: String, aliases: PackedStringArray) -> bool:
	if get_definition(command) == null:
		return false
	clear_aliases(command)
	var all_ok := true
	for a in aliases:
		all_ok = add_alias(command, a) and all_ok
	return all_ok


# Resolves primary names first, then aliases.
func get_definition(name: String) -> DCDefinition:
	return super(name)


# Returns an invalid Callable when name (or alias) is unknown.
func get_handler(name: String) -> Callable:
	var def: DCDefinition = get_definition(name)
	return def.handler if def else Callable()


func _merge_into(p: DCDefinition.Param, param: DCDefinition.Param) -> DCDefinition.Param:
	if not param.name.is_empty():
		p.name = param.name
	if not param.description.is_empty():
		p.description = param.description
	p.is_rest = p.is_rest or param.is_rest
	p.expects_value = p.expects_value or param.expects_value
	p.suggest(param.spec)
	return p


# The definition for a single-slot edit; warns and returns null on a bad command, index or param.
func _slot_def(command: String, index: int, param: DCDefinition.Param) -> DCDefinition:
	var def := get_definition(command)
	if def == null or index < 0 or param == null:
		push_warning(
			"CommandRegistry: unknown command '%s', bad param index %d or null param."
			% [command, index]
		)
		return null
	return def


# The definition for a list edit, once the whole list is known to fit; null (with a warning) otherwise.
func _list_def(command: String, params: Array) -> DCDefinition:
	var def := get_definition(command)
	if def == null:
		push_warning("CommandRegistry: unknown command '%s'." % command)
		return null
	var needed := 0
	for i in params.size():
		if params[i] == null:
			continue
		if not params[i] is DCDefinition.Param:
			push_warning(
				"CommandRegistry: param list entry %d for '%s' is not a Param or null."
				% [i, command]
			)
			return null
		needed = i + 1
	return def if _ensure_slots(def, needed) else null


# Slots 0..count-1 exist afterwards. Creating slots is a structural edit, so it is refused on locked and
# fixed-arity commands and capped by the max_param_slots setting. Existing slots are always fine.
func _ensure_slots(def: DCDefinition, count: int) -> bool:
	if count <= def.params.size():
		return true
	if not _can_reshape(def, "create param slots") or not _within_cap(def, count):
		return false
	while def.params.size() < count:
		def.params.append(DCDefinition.Param.new("arg%d" % def.params.size()))
	return true


func _can_reshape(def: DCDefinition, what: String) -> bool:
	if def.is_fixed_arity:
		push_warning(
			"CommandRegistry: cannot %s on '%s': built from a plain function (fixed at %d args)."
			% [what, def.name, def.params.size()]
		)
		return false
	if def.locked:
		push_warning(
			"CommandRegistry: cannot %s on '%s': the command is locked." % [what, def.name]
		)
		return false
	return true


func _within_cap(def: DCDefinition, count: int) -> bool:
	var cap := _DCKitSetting.get_max_param_slots()
	if count > cap:
		push_warning(
			"CommandRegistry: '%s' cannot have %d params (limit %d, setting max_param_slots)."
			% [def.name, count, cap]
		)
		return false
	return true


# A fresh Param holding a copy of `param`'s data, so the caller's object is never shared with the definition.
func _clone_param(param: DCDefinition.Param, index: int) -> DCDefinition.Param:
	var p := DCDefinition.Param.new(param.name if not param.name.is_empty() else "arg%d" % index)
	p.description = param.description
	p.is_rest = param.is_rest
	p.expects_value = param.expects_value
	p.is_required = param.is_required
	p.spec = DCDefinition.Param.spec_of(param)
	return p


# Names follow the lexer's word rules, so the parser never chokes: dot-separated segments, each
# [A-Za-z_][A-Za-z0-9_]*, none empty.
func _name_error(name: String, _is_alias: bool) -> String:
	if name.is_empty():
		return "name cannot be empty."
	for segment in name.split("."):
		if segment.is_empty():
			return "empty segment (leading, trailing or double dot)."
		if not segment.is_valid_ascii_identifier():
			return "segment '%s' must match [A-Za-z_][A-Za-z0-9_]*." % segment
	return ""


func _describe(def) -> String:
	return "command '%s'" % def.name


func _removed(def) -> void:
	def.clear_aliases()
