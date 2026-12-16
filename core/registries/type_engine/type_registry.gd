# Single authority for all types — built-in Godot types and any
# custom types the game registers.
#
# Rules:
#   • Built-in types are seeded at _init() and permanently sealed.
#   • Custom registration: first-write-wins. A duplicate name or alias is rejected with a warning.
#   • Custom types (and their aliases) can be unregistered; built-ins cannot.
#
# The executor calls resolve(name, parts) → value.
# The analyzer and autocomplete call get_definition(name) → DCType and has(name).
#
# Built-in definitions are listed in ./builtin_types.gd (add a new one there).
# Writing values back as source text lives in ./type_writer.gd.
#
extends "../registry_base.gd"

const _Finalizer = preload("./type_finalizer.gd")
const _Runtime = preload("./type_runtime.gd")
const _Writer = preload("./type_writer.gd")
const _Builtins = preload("./builtin_types.gd")

var _writer := _Writer.new()


func _init() -> void:
	_seed_builtins()


## Registers a custom type. Returns true on success, false (with a warning) on any rejection:
##   - the definition is null, or fails DCType.validate()
##   - the name collides with a built-in or an earlier custom type
##	 - (DCType.validate() fails, an alias is malformed or listed twice) and as a warning when the name or an alias
##   - an alias is invalid or taken (one bad alias rejects the whole type)
func register(def: DCType, owner: String = "") -> bool:
	if def == null:
		_DCKitNS.error("TypeRegistry.register()", "definition is null")
		return false
	if def.is_sealed():
		_DCKitNS.warn("TypeRegistry.register('%s')" % def.name, "already registered")
		return false
	def.is_builtin = false
	return _admit(def, owner)


## Removes a custom type and its aliases. Built-ins cannot be removed.
func unregister(name: String) -> bool:
	var key := _key(name)
	if not _defs.has(key):
		_DCKitNS.warn(
			"TypeRegistry.unregister('%s')" % name,
			"no such type (aliases cannot be unregistered)",
		)
		return false
	if _defs[key].is_builtin:
		_DCKitNS.warn("TypeRegistry.unregister('%s')" % name, "built in, cannot be removed")
		return false
	_remove(key)
	return true


## `value` as source text a command line can read back (Vector2(1, 0), Color(1, 0, 0, 1) ...),
## or "" when it has no written form (null, a Callable, a RID...). Numbers are always numeric.
func format(value: Variant) -> String:
	return _writer.format(value)


## Resolves names and aliases, case-insensitively; null when unknown.
func get_definition(name: String) -> DCType:
	return super(name)


## Executor entry point, called once every part is resolved. Returns the built value, or a DCResult.fail().
func resolve(name: String, parts: Array):
	var def := get_definition(name)
	if def == null:
		return DCResult.fail("Unknown type '%s'." % name)
	return _checked(def, def.handler.call(parts))


# A type must produce what returns() promised. Godot rejects a mistyped call to a typed lambda silently
# and hands back null, so a null (or a value of another type) from a type that is not an Object is a
# failure, never a quiet "Success".
static func _checked(def: DCType, result: Variant) -> Variant:
	if result is DCResult or def.return_type <= TYPE_NIL:
		return result
	if result == null:
		if def.return_type == TYPE_OBJECT:
			return result # e.g. Object(id) of an instance that no longer exists
		return DCResult.fail(
			"%s built nothing; it declares %s." % [def.name, type_string(def.return_type)]
		)
	if typeof(result) == def.return_type:
		return result
	if def.return_type == TYPE_FLOAT and result is int:
		return float(result)
	return DCResult.fail(
		"%s built a %s; it declares %s."
		% [def.name, type_string(typeof(result)), type_string(def.return_type)]
	)


# BUILT-IN SEEDING
func _seed_builtins() -> void:
	for def in _Builtins.all():
		_add_builtin(def)


func _add_builtin(def: DCType) -> void:
	def.is_builtin = true
	_admit(def)


func _key(name: String) -> String:
	return name.to_lower()


func _name_error(name: String, is_alias: bool) -> String:
	if not is_alias:
		return "" # DCType.validate() rules on type names
	if name.is_empty():
		return "alias is empty."
	if "." in name:
		return "alias cannot contain a dot (the parser rejects dotted type names)."
	if not name.is_valid_ascii_identifier():
		return "alias must match [A-Za-z_][A-Za-z0-9_]*."
	return ""


func _describe(def) -> String:
	return "%s type '%s'" % ["built-in" if def.is_builtin else "custom", def.name]


func _removed(def) -> void:
	_writer.remove(def)
	def.unseal()


# Everything is checked before anything is stored: one bad alias rejects the whole type.
func _admit(def: DCType, owner: String = "") -> bool:
	var where := "TypeRegistry.register('%s')" % def.name
	var problem := def.validate()
	if not problem.is_empty():
		_DCKitNS.error(where, problem)
		return false
	if _reject_new(where, def.name):
		return false
	var key := _key(def.name)
	var seen := { }
	for a in def.aliases:
		if seen.has(_key(a)):
			_DCKitNS.error(where, "alias '%s' is listed twice." % a)
			return false
		if _reject_alias(where, key, a):
			return false
		seen[_key(a)] = true

	_insert(def, owner)
	for akey in seen:
		_link_alias(key, akey)
	_Finalizer.finalize(def, get_definition)
	if not def.handler.is_valid():
		def.handler = _Runtime.make_handler(def, get_definition)
	def.seal()
	_writer.add(def)
	return true
