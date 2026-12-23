# variable_store.gd
# Flat key-value store. Values keep their real type.
# A value can also be "live": a Callable (set from code) or a Deferred [No read-only variables, atleast for now]
# expression (set by var.setd). Live values are not resolved here — the
# executor resolves them on read, because resolving may need to await.
# Accessed via preload; no class_name.
extends RefCounted

const _Convert = preload("./registries/type_engine/type_convert.gd")

var _vars: Dictionary = { }

var keys_version := 0 # bumps only when a key is added or removed
var _sorted: Array = []
var _sorted_version := -1


#region Read
## Exactly what is stored: a plain value, a Callable, or a Deferred.
## Internal (the executor resolves it). Only meaningful after has():
## null can mean "absent" or "stored null".
func get_stored(key: String) -> Variant:
	return _vars.get(key)


func has(key: String) -> bool:
	return _vars.has(key)


## Copy of everything stored, unresolved.
func get_all() -> Dictionary:
	return _vars.duplicate()


## Type name for the suggestion list, inferred from the stored value.
## Empty when it can't be known: live (Callable), deferred or null values.
func type_label(key: String) -> String:
	var v = _vars.get(key)
	if v == null or v is Callable or v is Deferred:
		return ""
	if v is Object:
		return v.get_class() if is_instance_valid(v) else "Object"
	return type_string(typeof(v))


## Filter stage for a parameter of `type` (TYPE_*, -1 = untyped), used only for suggestions:
## 0 = stored type fits (same family, see type_convert.gd), 1 = live/deferred/null (could return
## anything), -1 = a known, different type.
func type_stage(key: String, type: int) -> int:
	var v = _vars.get(key)
	if v == null or v is Callable or v is Deferred:
		return 1
	if type < 0 or type == TYPE_NIL or type == TYPE_STRING:
		return 0
	return 0 if typeof(v) in _Convert.accepted_types(type) else -1


func get_keys() -> Array:
	if _sorted_version != keys_version:
		_sorted = _vars.keys()
		_sorted.sort()
		_sorted_version = keys_version
	return _sorted.duplicate()
#endregion


#region Write
## Any type. A Callable is stored as a live value.
func set_value(key: String, value: Variant) -> Dictionary:
	if not is_valid_key(key):
		return _fail("Invalid variable name '%s'." % key)
	var existed := _vars.has(key)
	_vars[key] = value
	if not existed:
		keys_version += 1
	return { ok = true, existed = existed }


## Stores an unresolved expression (var.setd).
func set_deferred_var(key: String, node) -> Dictionary:
	return set_value(key, Deferred.new(node))


func delete(key: String) -> bool:
	if not _vars.has(key):
		return false
	_vars.erase(key)
	keys_version += 1
	return true
#endregion


#region Internals
func is_valid_key(key: String) -> bool:
	return key.is_valid_unicode_identifier()


func _fail(msg: String) -> Dictionary:
	return { ok = false, message = msg }
#endregion


## Unresolved expression stored by var.setd. The executor resolves it
## in the reader's context every time the variable is read.
class Deferred extends RefCounted:
	var node = null # unresolved parser node


	func _init(p_node = null) -> void:
		node = p_node
