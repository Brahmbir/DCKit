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

	if _commands.has(def.name):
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

	var owned_commands: Array = _owners[owner_id]

	for command_name in owned_commands:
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


## Merges a built Param into the param at `index` (gaps are padded with argN). The existing Param object
## stays, because registered functions hold references to it.
func set_param(command: String, index: int, param: DCDefinition.Param) -> DCDefinition.Param:
	var p := _param_slot(command, index)
	return null if p == null or param == null else _merge_into(p, param)


## Names the param at `index` and merges `spec` into it: an Array / Callable / TYPE_* / spec Dictionary.
func set_param_spec(
	command: String,
	index: int,
	p_name: String,
	spec: Variant = null,
) -> DCDefinition.Param:
	var p := _param_slot(command, index)
	if p == null:
		return null
	p.name = p_name
	if spec != null:
		p.suggest(spec)
	return p


## Appends a new param after the existing ones.
func add_param(command: String, param: DCDefinition.Param) -> DCDefinition.Param:
	var def := get_definition(command)
	return null if def == null else insert_param(command, def.params.size(), param)


## Inserts a new param at `index`; the later ones move up.
func insert_param(command: String, index: int, param: DCDefinition.Param) -> DCDefinition.Param:
	var def := get_definition(command)
	if def == null or param == null or index < 0 or index > def.params.size():
		push_warning("CommandRegistry: cannot insert a param into '%s' at %d." % [command, index])
		return null
	var p := DCDefinition.Param.new(param.name if not param.name.is_empty() else "arg%d" % index)
	def.params.insert(index, p)
	return _merge_into(p, param)


## Defines every param at once: each entry is a Param, or any spec form (the existing name is kept).
func set_params(command: String, params: Array) -> void:
	for i in params.size():
		var entry = params[i]
		if entry is DCDefinition.Param:
			set_param(command, i, entry)
		else:
			var def := get_definition(command)
			var existing: String = def.params[i].name if def != null and i < def.params.size() else "arg%d" % i
			set_param_spec(command, i, existing, entry)


## Merges a built Param into the param at `index`. The existing Param object stays (registered functions
## hold references to it); the given one adds its name, description, flags and spec on top.
func apply_param(command: String, index: int, param: DCDefinition.Param) -> DCDefinition.Param:
	var p := _param_slot(command, index)
	if p == null or param == null:
		return null
	if not param.name.is_empty():
		p.name = param.name
	if not param.description.is_empty():
		p.description = param.description
	p.is_rest = p.is_rest or param.is_rest
	p.expects_value = p.expects_value or param.expects_value
	p.suggest(param.spec)
	return p


# Descriptive only: later params shift down. Doesn't change what the function accepts.
func remove_param(command: String, index: int) -> bool:
	var def := get_definition(command)
	if def == null or index < 0 or index >= def.params.size():
		return false
	def.params.remove_at(index)
	return true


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


func _param_slot(command: String, index: int) -> DCDefinition.Param:
	var def := get_definition(command)
	if def == null or index < 0:
		push_warning(
			"CommandRegistry: unknown command '%s' or bad param index %d." % [command, index]
		)
		return null
	while def.params.size() <= index:
		def.params.append(DCDefinition.Param.new("arg%d" % def.params.size()))
	return def.params[index]


func _remove_command(name: String) -> void:
	var def: DCDefinition = _commands.get(name)
	if def == null:
		return

	_commands.erase(name)

	for alias in def.aliases:
		_aliases.erase(alias)

	def.clear_aliases()

	for owner_id in _owners:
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
