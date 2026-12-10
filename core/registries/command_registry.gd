# command_registry.gd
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
extends RefCounted

var _commands: Dictionary = { } # primary name → DCDefinition
var _aliases: Dictionary = { } # alias name → primary name
var _owners: Dictionary = { } # owner ID → Array[String] of primary names


# Validates name then stores the definition and all its aliases.
# Returns false + warns on invalid name, collision, or bad alias.
func register(def: DCDefinition, owner: String = "") -> bool:
	if def == null:
		push_warning("CommandRegistry: register() — definition is null.")
		return false

	var err := _validate_name(def.name)
	if err != "":
		push_warning("CommandRegistry: register('%s') — %s" % [def.name, err])
		return false

	if _commands.has(def.name) or _aliases.has(def.name):
		push_warning("CommandRegistry: '%s' already registered — ignored." % def.name)
		return false

	_commands[def.name] = def

	if not owner.is_empty():
		if not _owners.has(owner):
			_owners[owner] = []

		_owners[owner].append(def.name)

	var requested := def.aliases.duplicate()
	def.clear_aliases()

	for a in requested:
		add_alias(def.name, a)

	return true


func unregister_owner(owner_id: String) -> void:
	if not _owners.has(owner_id):
		return

	for command_name in _owners[owner_id].duplicate():
		_remove_command(command_name)

	_owners.erase(owner_id)


# Removes a command and all its aliases. Returns false + warns if locked or absent.
func unregister(name: String) -> bool:
	var def: DCDefinition = get_definition(name)

	if def == null:
		push_warning("CommandRegistry: unregister('%s') — not found." % name)
		return false

	if def.locked:
		push_warning("CommandRegistry: '%s' is locked — unregister denied." % name)
		return false

	_remove_command(def.name)
	return true


## Replaces the param at `index` with a copy of `param`: name, description, spec and flags all come from it
## (an empty name becomes argN). On a free command a missing slot, and any gap before it, is created first.
func set_param(command: String, index: int, param: DCDefinition.Param) -> DCDefinition.Param:
	var def := _slot_def(command, index, param)
	if def == null or not _ensure_slots(def, index + 1):
		return null
	def.params[index] = _clone_param(param, index)
	return def.params[index]


## Merges `param` into the param at `index`: a non-empty name / description wins, the spec merges key by key,
## and is_rest / expects_value can only be turned on. Missing slots are created as in set_param.
func merge_param(command: String, index: int, param: DCDefinition.Param) -> DCDefinition.Param:
	var def := _slot_def(command, index, param)
	if def == null or not _ensure_slots(def, index + 1):
		return null
	return _merge_into(def.params[index], param)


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
func add_param(command: String, param: DCDefinition.Param) -> DCDefinition.Param:
	var def := get_definition(command)
	return null if def == null else insert_param(command, def.params.size(), param)


## Inserts a new param at `index`; the later ones move up. Free commands only.
func insert_param(command: String, index: int, param: DCDefinition.Param) -> DCDefinition.Param:
	var def := get_definition(command)
	if def == null or param == null or index < 0 or index > def.params.size():
		push_warning("CommandRegistry: cannot insert a param into '%s' at %d." % [command, index])
		return null
	if not _can_reshape(def, "insert a param") or not _within_cap(def, def.params.size() + 1):
		return null
	var p := _clone_param(param, index)
	def.params.insert(index, p)
	return p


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
func lock(name: String) -> void:
	var def := get_definition(name)
	if def != null:
		def.locked = true


func unlock(name: String) -> void:
	var def := get_definition(name)
	if def != null:
		def.locked = false


func get_aliases(command: String) -> PackedStringArray:
	var def := get_definition(command)
	return def.aliases if def else PackedStringArray()


func add_alias(command: String, alias: String) -> bool:
	var def := get_definition(command)
	if def == null:
		push_warning("CommandRegistry: add_alias — '%s' not found." % command)
		return false
	var err := _validate_name(alias)
	if err != "":
		push_warning("CommandRegistry: alias '%s' for '%s' — %s" % [alias, def.name, err])
		return false
	if _commands.has(alias) or _aliases.has(alias):
		push_warning(
			"CommandRegistry: alias '%s' for '%s' is already taken — ignored." % [alias, def.name]
		)
		return false
	def.alias(alias)
	_aliases[alias] = def.name
	return true


func remove_alias(alias: String) -> bool:
	if not _aliases.has(alias):
		return false
	var def: DCDefinition = _commands.get(_aliases[alias])
	if def != null:
		def.unalias(alias)
	_aliases.erase(alias)
	return true


func clear_aliases(command: String) -> void:
	var def := get_definition(command)
	if def == null:
		return
	for a in def.aliases:
		_aliases.erase(a)
	def.clear_aliases()


# Replaces all aliases. Returns false if any one was rejected (the rest still apply).
func set_aliases(command: String, aliases: PackedStringArray) -> bool:
	if get_definition(command) == null:
		return false
	clear_aliases(command)
	var all_ok := true
	for a in aliases:
		all_ok = add_alias(command, a) and all_ok
	return all_ok


# Returns an invalid Callable when name (or alias) is unknown.
func get_handler(name: String) -> Callable:
	var def: DCDefinition = get_definition(name)
	return def.handler if def else Callable()


# Resolves primary names first, then aliases.
func get_definition(name: String) -> DCDefinition:
	if _commands.has(name):
		return _commands[name]
	var primary: String = _aliases.get(name, "")
	return _commands.get(primary) if not primary.is_empty() else null


# All definitions sorted by name — baseline for all query operations.
# Never returns duplicates for aliased commands.
func get_all() -> Array:
	var out := _commands.values()
	out.sort_custom(
		func(a, b):
			return a.name < b.name,
	)
	return out


# Segment-aware search with ranked ordering.
#
# A dotted name like "var.set" has two segments: ["var", "set"].
# The query matches a definition when it is a prefix of:
#   rank 0 — the full name exactly          "var.set" → "var.set"
#   rank 1 — the full name as prefix        "var"     → "var.set"
#   rank 2 — the first segment              "va"      → "var.set"
#   rank 3 — any non-first segment          "se"      → "var.set"
#
# Within each rank, results are sorted alphabetically.
# Empty query returns all definitions (same as get_all).
# Operates on primary names only — use get_alias_matches() for aliases.
func get_matching(query: String) -> Array:
	return _rank_matches(
		_commands.values(),
		query,
		func(def: DCDefinition):
			return def.name,
		func(a: DCDefinition, b: DCDefinition):
			return a.name < b.name,
	)


func get_alias_matches(query: String) -> Array:
	var aliases: Array = []

	for alias in _aliases:
		var def: DCDefinition = _commands.get(_aliases[alias])
		if def != null:
			aliases.append({ "alias": alias, "def": def })

	return _rank_matches(
		aliases,
		query,
		func(entry):
			return entry.alias,
		func(a, b):
			return a.alias < b.alias,
	)


func has(name: String) -> bool:
	return _commands.has(name) or _aliases.has(name)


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


func _remove_command(name: String) -> void:
	var def: DCDefinition = _commands.get(name)
	if def == null:
		return

	_commands.erase(name)

	for alias in def.aliases:
		_aliases.erase(alias)

	def.clear_aliases()

	for owner_id in _owners.keys():
		_owners[owner_id].erase(name)

		if _owners[owner_id].is_empty():
			_owners.erase(owner_id)


func _rank_matches(items: Array, query: String, text_fn: Callable, sort_fn: Callable) -> Array:
	if query.is_empty():
		var out := items.duplicate()
		out.sort_custom(sort_fn)
		return out

	var buckets: Array = [[], [], [], []]

	for item in items:
		var rank := _match_rank(text_fn.call(item), query)
		if rank >= 0:
			buckets[rank].append(item)

	var out: Array = []

	for bucket in buckets:
		bucket.sort_custom(sort_fn)
		out.append_array(bucket)

	return out


# Returns "" on success or a human-readable error string on failure.
# Rules mirror the tokenizer's identifier rules so the parser never chokes:
#   • Each dot-separated segment must start with [A-Za-z_]
#   • Continuation chars are [A-Za-z0-9_.]
#   • No empty segments (no leading dot, trailing dot, or double dot)
func _validate_name(name: String) -> String:
	if name.is_empty():
		return "name cannot be empty."
	# Walk once — validate first char of each segment and all continuation chars.
	var segment_start := true
	for i in name.length():
		var c := name[i]
		if c == ".":
			if segment_start:
				return "empty segment at position %d (leading/double dot)." % i
			segment_start = true
			continue
		if segment_start:
			if not _is_ident_start(c):
				return "segment at position %d must start with [A-Za-z_], got '%s'." % [i, c]
			segment_start = false
		elif not _is_ident_char(c):
			return "invalid character '%s' at position %d." % [c, i]
	if segment_start:
		return "name cannot end with a dot."
	return ""


func _is_ident_start(c: String) -> bool:
	var code := c.unicode_at(0)
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or c == "_"


func _is_ident_char(c: String) -> bool:
	var code := c.unicode_at(0)
	return (
		(code >= 65 and code <= 90) or (code >= 97 and code <= 122) \
				or (code >= 48 and code <= 57)
		or c == "_"
	)


# Returns the rank (0–3) of the best match, or -1 for no match.
func _match_rank(cmd_name: String, query: String) -> int:
	if cmd_name == query:
		return 0 # exact
	if cmd_name.begins_with(query):
		return 1 # full-name prefix
	var segs := cmd_name.split(".")
	if segs[0].begins_with(query):
		return 2 # first-segment prefix
	for i in range(1, segs.size()):
		if segs[i].begins_with(query):
			return 3 # any other segment
	return -1
