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
# Built-in type definitions live in ./inbuilt/.
# Each file exposes static func create() -> DCType, or create_all() -> Array[DCType] when one table
# builds several (vectors, rects, packed arrays).
# Add a new built-in by:
#   1. Creating ./inbuilt/<type_name>.gd
#   2. Adding a preload constant below
#   3. Calling _add_builtin(<Const>.create()) inside _seed_builtins()
#
extends "../registry_base.gd"

# Built-in type files
const _Engine = preload("./type_engine.gd")
const Keywords := _DCKitNS.Keywords
const _TypeStr = preload("./inbuilt/t_string.gd")
const _TypeInt = preload("./inbuilt/t_int.gd")
const _TypeFloat = preload("./inbuilt/t_float.gd")
const _TypeBool = preload("./inbuilt/t_bool.gd")

const _TypeVector = preload("./inbuilt/t_vector.gd")
const _TypeColour = preload("./inbuilt/t_colour.gd")
const _TypeRect = preload("./inbuilt/t_rect.gd")
const _TypeAABB = preload("./inbuilt/t_aabb.gd")
const _TypeQuaternion = preload("./inbuilt/t_quaternion.gd")
const _TypePlane = preload("./inbuilt/t_plane.gd")
const _TypeBasis = preload("./inbuilt/t_basis.gd")
const _TypeTransform2D = preload("./inbuilt/t_transform2d.gd")
const _TypeTransform3D = preload("./inbuilt/t_transform3d.gd")
const _TypeProjection = preload("./inbuilt/t_projection.gd")

const _TypeStringName = preload("./inbuilt/t_string_name.gd")
const _TypeNodePath = preload("./inbuilt/t_node_path.gd")
const _TypePacked = preload("./inbuilt/t_packed.gd")
const _TypeRID = preload("./inbuilt/t_rid.gd")
const _TypeArray = preload("./inbuilt/t_array.gd")
const _TypeDictionary = preload("./inbuilt/t_dictionary.gd")
const _TypeKeyValue = preload("./inbuilt/t_key_value.gd")
const _TypeTypedArray = preload("./inbuilt/t_typed_array.gd")
const _TypeTypedDictionary = preload("./inbuilt/t_typed_dictionary.gd")
const _TypeObject = preload("./inbuilt/t_object.gd")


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


#region Writing values back as source
# Types that can write a value back, by the Variant type they return.
var _writers := { } # int → Array[DCType]


## `value` as source text a command line can read back (Vector2(1, 0), Color(1, 0, 0, 1) ...),
## or "" when it has no written form (null, a Callable, a RID...). Numbers are always numeric.
func format(value: Variant) -> String:
	var text = _write(value, 0)
	return text if text != null else ""


# → String, or null when the value cannot be written.
func _write(v: Variant, depth: int) -> Variant:
	if depth > 24:
		return null
	if v is DCType.Call:
		return _write_call(v.type_name, v.parts, depth)
	match typeof(v):
		TYPE_BOOL:
			return Keywords.TRUE if v else Keywords.FALSE
		TYPE_INT:
			return str(v)
		TYPE_FLOAT:
			return _number(v)
		TYPE_STRING:
			return _text(v)
		TYPE_NIL:
			return null
	var def: DCType = null
	for candidate: DCType in _writers.get(typeof(v), []):
		if not candidate.canonical_when.is_valid() or candidate.canonical_when.call(v):
			def = candidate
			break
	if def == null:
		return null
	var parts = def.canonical_fn.call(v)
	return _write_call(def.name, parts, depth) if parts is Array else null


func _write_call(type_name: String, parts: Array, depth: int) -> Variant:
	var texts: PackedStringArray = []
	for p in parts:
		var t = _write(p, depth + 1)
		if t == null:
			return null
		texts.append(t)
	return "%s(%s)" % [type_name, ", ".join(texts)]


# The shortest text that reads back as the same number. Vector and Color parts are 32-bit floats
# held in a 64-bit value, so 0.1 must not become 0.10000000149012.
static func _number(f: float) -> String:
	var word := Keywords.float_word(f)
	if not word.is_empty():
		return word
	var text := str(f)
	if Vector2(f, 0.0).x == f: # a value 32 bits can hold exactly
		for decimals in 10:
			var short := String.num(f, decimals)
			if Vector2(short.to_float(), 0.0).x == f:
				text = short
				break
	if not text.contains(".") and not text.contains("e"):
		text += ".0" # keep it a float
	return text


# Bare when a bare word reads back unchanged, otherwise quoted.
static func _text(s: String) -> String:
	if s.is_valid_ascii_identifier() and not Keywords.ALL.has(s.to_lower()):
		return s
	return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"
#endregion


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
	_add_builtin(_TypeStr.create())
	_add_builtin(_TypeInt.create())
	_add_builtin(_TypeFloat.create())
	_add_builtin(_TypeBool.create())

	for def in _TypeVector.create_all():
		_add_builtin(def)
	_add_builtin(_TypeColour.create())
	for def in _TypeRect.create_all():
		_add_builtin(def)
	_add_builtin(_TypeAABB.create())
	_add_builtin(_TypeQuaternion.create())
	_add_builtin(_TypePlane.create())
	_add_builtin(_TypeBasis.create())
	_add_builtin(_TypeTransform2D.create())
	_add_builtin(_TypeTransform3D.create())
	_add_builtin(_TypeProjection.create())

	_add_builtin(_TypeStringName.create())
	_add_builtin(_TypeNodePath.create())
	for def in _TypePacked.create_all():
		_add_builtin(def)
	_add_builtin(_TypeRID.create())
	_add_builtin(_TypeArray.create())
	_add_builtin(_TypeDictionary.create())
	_add_builtin(_TypeKeyValue.create())
	_add_builtin(_TypeTypedArray.create())
	_add_builtin(_TypeTypedDictionary.create())
	_add_builtin(_TypeObject.create())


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
	if _writers.has(def.return_type):
		_writers[def.return_type].erase(def)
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
	_Engine.finalize(def, get_definition)
	if not def.handler.is_valid():
		def.handler = _Engine.make_handler(def, get_definition)
	def.seal()
	if def.canonical_fn.is_valid():
		if not _writers.has(def.return_type):
			_writers[def.return_type] = []
		_writers[def.return_type].append(def)
	return true
