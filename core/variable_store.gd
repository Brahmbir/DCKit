# variable_store.gd
# Flat key-value store. Values keep their real type.
# A value can also be "live": a Callable (set from code) or a Deferred
# expression (set by var.setd). Live values are not resolved here — the
# executor resolves them on read, because resolving may need to await.
# Accessed via preload; no class_name.
extends RefCounted

var _vars: Dictionary = { }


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


func get_keys() -> Array:
	var k := _vars.keys()
	k.sort()
	return k
#endregion


#region Write
## Any type. A Callable is stored as a live value.
func set_value(key: String, value: Variant) -> Dictionary:
	if not is_valid_key(key):
		return _fail("Invalid variable name '%s'." % key)
	var existed := _vars.has(key)
	_vars[key] = value
	return { ok = true, existed = existed }


## Stores an unresolved expression (var.setd).
func set_deferred_var(key: String, node) -> Dictionary:
	return set_value(key, Deferred.new(node))


func delete(key: String) -> bool:
	if not _vars.has(key):
		return false
	_vars.erase(key)
	return true
#endregion


#region Internals
func is_valid_key(key: String) -> bool:
	if key.is_empty():
		return false
	var c0 := key.unicode_at(0)
	if not ((c0 >= 65 and c0 <= 90) or (c0 >= 97 and c0 <= 122) or c0 == 95):
		return false
	for i in key.length():
		var c := key.unicode_at(i)
		if not ((c >= 65 and c <= 90) or (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95):
			return false
	return true


func _fail(msg: String) -> Dictionary:
	return { ok = false, message = msg }
#endregion


## Unresolved expression stored by var.setd. The executor resolves it
## in the reader's context every time the variable is read.
class Deferred extends RefCounted:
	var node = null # unresolved parser node


	func _init(p_node = null) -> void:
		node = p_node
