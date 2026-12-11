# type_registry.gd
#
# Single authority for all types — built-in Godot types and any
# custom types the game registers.
#
# Rules:
#   • Append-only. No unregister. No replace.
#   • Built-in types are seeded at _init() and permanently sealed.
#   • Custom registration: first-write-wins. Duplicates are silently rejected.
#
# The executor calls resolve(name, parts) → value.
# The analyzer and autocomplete call get_def(name) → DCType and knows(name).
#
# Built-in type definitions live in ./inbuilt/.
# Each file exposes a single static func create() -> DCType.
# Add a new built-in by:
#   1. Creating ./inbuilt/<type_name>.gd
#   2. Adding a preload constant below
#   3. Calling _add_builtin(<Const>.create()) inside _seed_builtins()
#
extends RefCounted

# Built-in type files
const _Engine = preload("./type_engine.gd")
const _TypeStr = preload("./inbuilt/t_string.gd")
const _TypeInt = preload("./inbuilt/t_int.gd")
const _TypeFloat = preload("./inbuilt/t_float.gd")
const _TypeBool = preload("./inbuilt/t_bool.gd")

const _TypeVector2 = preload("./inbuilt/t_vector2.gd")
const _TypeVector2i = preload("./inbuilt/t_vector2i.gd")
const _TypeVector3 = preload("./inbuilt/t_vector3.gd")
const _TypeVector3i = preload("./inbuilt/t_vector3i.gd")
const _TypeVector4 = preload("./inbuilt/t_vector4.gd")
const _TypeVector4i = preload("./inbuilt/t_vector4i.gd")
const _TypeColour = preload("./inbuilt/t_colour.gd")
const _TypeRect2 = preload("./inbuilt/t_rect2.gd")
const _TypeRect2i = preload("./inbuilt/t_rect2i.gd")
const _TypeAABB = preload("./inbuilt/t_aabb.gd")
const _TypeQuaternion = preload("./inbuilt/t_quaternion.gd")
const _TypePlane = preload("./inbuilt/t_plane.gd")
const _TypeBasis = preload("./inbuilt/t_basis.gd")
const _TypeTransform2D = preload("./inbuilt/t_transform2d.gd")
const _TypeTransform3D = preload("./inbuilt/t_transform3d.gd")
const _TypeProjection = preload("./inbuilt/t_projection.gd")

# State
var _defs: Dictionary = { } # lowercase type name → DCType
var _aliases: Dictionary = { } # lowercase alias → lowercase type name


func _init() -> void:
	_seed_builtins()


#  PUBLIC WRITE  —  game code registers custom types here
# Registers a custom type.
# Returns true on success, false (with push_warning) on any rejection.
# Rejection reasons:
#   • name collides with a built-in type
#   • name was already registered by a previous custom call
#   • definition fails DCType.validate() or an alias is invalid
func register(def: DCType) -> bool:
	if def.is_sealed():
		push_warning("TypeRegistry: '%s' is already registered." % def.name)
		return false
	def.is_builtin = false
	return _store(def)


## Removes a custom type and its aliases. Built-ins cannot be removed.
func unregister(name: String) -> bool:
	var key := name.to_lower()
	if not _defs.has(key):
		push_warning("TypeRegistry: no type named '%s' (aliases cannot be unregistered)." % name)
		return false
	if _defs[key].is_builtin:
		push_warning("TypeRegistry: '%s' is built in and cannot be removed." % name)
		return false
	for alias in _aliases.keys():
		if _aliases[alias] == key:
			_aliases.erase(alias)
	_defs[key].unseal()
	_defs.erase(key)
	return true


func get_names() -> PackedStringArray:
	return PackedStringArray(
		get_all().map(
			func(d):
				return d.name,
		)
	)


func knows(name: String) -> bool:
	return _canonical(name) != ""


func get_def(name: String) -> DCType:
	var key := _canonical(name)
	return _defs[key] if key != "" else null


func get_all() -> Array:
	var out := _defs.values()
	out.sort_custom(
		func(a, b):
			return a.name < b.name,
	)
	return out


# Executor entry point
# Called after all parts are already resolved depth-first.
# Returns a Godot Variant on success, or a DCResult.fail() on error.
func resolve(name: String, parts: Array):
	var def := get_def(name)
	if def == null:
		return DCResult.fail("Unknown type '%s'." % name)
	return def.handler.call(parts)


# BUILT-IN SEEDING
func _seed_builtins() -> void:
	_add_builtin(_TypeStr.create())
	_add_builtin(_TypeInt.create())
	_add_builtin(_TypeFloat.create())
	_add_builtin(_TypeBool.create())

	_add_builtin(_TypeVector2.create())
	_add_builtin(_TypeVector2i.create())
	_add_builtin(_TypeVector3.create())
	_add_builtin(_TypeVector3i.create())
	_add_builtin(_TypeVector4.create())
	_add_builtin(_TypeVector4i.create())
	_add_builtin(_TypeColour.create())
	_add_builtin(_TypeRect2.create())
	_add_builtin(_TypeRect2i.create())
	_add_builtin(_TypeAABB.create())
	_add_builtin(_TypeQuaternion.create())
	_add_builtin(_TypePlane.create())
	_add_builtin(_TypeBasis.create())
	_add_builtin(_TypeTransform2D.create())
	_add_builtin(_TypeTransform3D.create())
	_add_builtin(_TypeProjection.create())


func _add_builtin(def: DCType) -> void:
	def.is_builtin = true
	_store(def)


# Type name first, then alias. Returns the lowercase type key, "" when unknown.
func _canonical(name: String) -> String:
	var key := name.to_lower()
	if _defs.has(key):
		return key
	return _aliases.get(key, "")


# Describes whatever already owns this key, "" when it is free.
func _owner_of(key: String) -> String:
	if _defs.has(key):
		var d: DCType = _defs[key]
		return "%s type '%s'" % ["built-in" if d.is_builtin else "custom", d.name]
	if _aliases.has(key):
		return "alias '%s' of '%s'" % [key, _defs[_aliases[key]].name]
	return ""


func _alias_error(alias: String) -> String:
	if alias.is_empty():
		return "alias is empty."
	if "." in alias:
		return "alias cannot contain a dot (the parser rejects dotted type names)."
	if not alias.is_valid_identifier():
		return "alias must match [A-Za-z_][A-Za-z0-9_]*."
	return ""


func _store(def: DCType) -> bool:
	var problem := def.validate()
	if problem != "":
		push_warning("TypeRegistry: type '%s' not registered — %s" % [def.name, problem])
		return false
	var key := def.name.to_lower()
	var taken := _owner_of(key)
	if taken != "":
		push_warning(
			"TypeRegistry: type '%s' clashes with %s (names are case-insensitive) — ignored."
			% [def.name, taken]
		)
		return false
	# Everything is checked before anything is stored: one bad alias rejects the whole type.
	var seen := { }
	for a in def.aliases:
		var akey := a.to_lower()
		var err := _alias_error(a)
		if err == "" and akey == key:
			err = "is just the type name in another case."
		elif err == "" and seen.has(akey):
			err = "is listed twice."
		elif err == "":
			var owner := _owner_of(akey)
			if owner != "":
				err = "clashes with %s." % owner
		if err != "":
			push_warning(
				"TypeRegistry: type '%s' not registered — alias '%s' %s" % [def.name, a, err]
			)
			return false
		seen[akey] = true

	_defs[key] = def
	for akey in seen:
		_aliases[akey] = key
	_Engine.finalize(def, get_def)
	if not def.handler.is_valid():
		def.handler = _Engine.make_handler(def, get_def)
	def.seal()
	return true
