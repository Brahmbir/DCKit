# type_writer.gd — writes a value back as source text a command line can read ("Vector2(1, 0)").
# Types with a canonical_fn are indexed here by the Variant type they return; the registry feeds it.
extends RefCounted

const Keywords := preload("../../../public_classes/helper_class/keywords.gd")

var _by_type := { } # int → Array[DCType]


func add(def: DCType) -> void:
	if not def.canonical_fn.is_valid():
		return
	if not _by_type.has(def.return_type):
		_by_type[def.return_type] = []
	_by_type[def.return_type].append(def)


func remove(def: DCType) -> void:
	if _by_type.has(def.return_type):
		_by_type[def.return_type].erase(def)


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
	for candidate: DCType in _by_type.get(typeof(v), []):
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
	if s.is_valid_unicode_identifier() and not Keywords.ALL.has(s.to_lower()):
		return s
	return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"
