## PRIVATE (stripped in release): excluded from builds where the console is disabled
extends "../../public_classes/helper_class/spec_base.gd"

const Keywords := _DCKitNS.Keywords


## Runtime check of a resolved value against a spec. Returns "" when fine, else the first problem.
## Order: enum, then structure (size, items / fields).
static func check(value: Variant, spec: Dictionary) -> String:
	if spec.is_empty():
		return ""
	var v = _typed(value, spec)
	var wrong := _type_error(v, spec)
	if not wrong.is_empty():
		return wrong
	var as_list = as_array(v) # packed arrays are checked like Arrays
	if as_list != null:
		v = as_list
	if spec.has("enum") and not _in_enum(v, spec["enum"]):
		return "expected one of: %s." % ", ".join(PackedStringArray(spec["enum"].keys()))
	if spec.has("items") and not v is Array:
		return "expected an array."
	if spec.has("fields") and not v is Dictionary:
		return "expected a dictionary."
	var err := ""
	if v is Array:
		err = _check_array(v, spec)
	elif v is Dictionary:
		err = _check_dictionary(v, spec)
	else:
		err = _check_scalar(v, spec)
	return err


# What the declared type refuses. By now a parseable number or bool word has been converted, so
# text that is left is not that type. Text is fine where the type is text, and where the value is
# one of the spec's own enum or a list / dictionary (those say what they expected themselves).
# null passes for String like it does in the analyzer; a whole number widens to float.
const _TEXT_TYPES := [TYPE_NIL, TYPE_OBJECT, TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH]


static func _type_error(v: Variant, spec: Dictionary) -> String:
	var t: int = spec.get("type", TYPE_NIL)
	if t == TYPE_NIL or t == TYPE_OBJECT:
		return ""
	var got := typeof(v)
	if v is String:
		if _TEXT_TYPES.has(t) or spec.has("enum") or spec.has("items") or spec.has("fields"):
			return ""
		if t == TYPE_BOOL:
			return "expected true/false."
		if t == TYPE_INT:
			var s: String = v.strip_edges()
			if _DCKitNS.Literal._is_integer(s) and _DCKitNS.Literal.read_int(s) == null:
				return "integer out of range."
		var is_float: bool = (
			t == TYPE_INT and not v.strip_edges().is_valid_int()
			and _DCKitNS.Literal.read_float(v) != null
		)
		return "expected %s, got %s." % [type_string(t), "float" if is_float else "text"]
	if (
		got == t or (t == TYPE_FLOAT and got == TYPE_INT)
		or (t == TYPE_INT and v is float and v == floorf(v))
	):
		return ""
	if (
		(t == TYPE_STRING and (got == TYPE_NIL or got == TYPE_STRING_NAME))
		or (t in [TYPE_STRING, TYPE_STRING_NAME] and got == TYPE_NODE_PATH)
		or (t == TYPE_ARRAY and as_array(v) != null) or (PACKED_ITEMS.has(t) and v is Array) # the handler builds the packed array from a literal list
	):
		return ""
	return "expected %s, got %s." % [
		type_string(t),
		"null" if got == TYPE_NIL else type_string(got),
	]


## A bare literal String read as the spec's type (int, float, bool); anything else comes back unchanged.
static func coerce(v: Variant, spec: Dictionary) -> Variant:
	return _typed(v, spec)


## Whether `v` is one of the `enum` labels or values: a name (any case) or a value.
static func accepts(v: Variant, enum_map: Dictionary) -> bool:
	return _in_enum(v, enum_map)


static func _check_array(v: Array, spec: Dictionary) -> String:
	var n := v.size()
	if spec.has("min") and n < spec["min"]:
		return "needs at least %d item(s) (got %d)." % [spec["min"], n]
	if spec.has("max") and n > spec["max"]:
		return "takes at most %d item(s) (got %d)." % [spec["max"], n]
	var item: Dictionary = spec.get("items", { })
	for i in n:
		var err := check(v[i], item)
		if not err.is_empty():
			return "item %d: %s" % [i, err]
	return ""


static func _check_dictionary(v: Dictionary, spec: Dictionary) -> String:
	var fields: Dictionary = spec.get("fields", { })
	if spec.has("min") and v.size() < spec["min"]:
		return "needs at least %d key(s) (got %d)." % [spec["min"], v.size()]
	if spec.has("max") and v.size() > spec["max"]:
		return "takes at most %d key(s) (got %d)." % [spec["max"], v.size()]
	for key in v:
		var field = field_of(fields, str(key))
		if field == null:
			if not fields.is_empty():
				return "unknown key '%s'." % key
			continue
		var err := check(v[key], field)
		if not err.is_empty():
			return "key '%s': %s" % [key, err]
	return ""


static func _check_scalar(v: Variant, spec: Dictionary) -> String:
	var t: int = spec.get("type", TYPE_NIL)
	if v is String and (t == TYPE_INT or t == TYPE_FLOAT or t == TYPE_BOOL):
		return "" # unparseable as its type: _coerce reports that
	var n = v.length() if v is String else (v if (v is int or v is float) else null)
	if n == null:
		return ""
	var unit := " character(s)" if v is String else ""
	if v is float and is_nan(v) and (spec.has("min") or spec.has("max")):
		return "must be a number."
	if spec.has("min") and n < spec["min"]:
		return "must be at least %s%s." % [spec["min"], unit]
	if spec.has("max") and n > spec["max"]:
		return "must be at most %s%s." % [spec["max"], unit]
	return ""


# A bare literal is a String until its type says otherwise.
static func _typed(v: Variant, spec: Dictionary) -> Variant:
	if spec.get("type", TYPE_NIL) == TYPE_BOOL:
		var truth: Variant = _DCKitNS.Literal.to_bool(v)
		return v if truth == null else truth
	if v is String:
		var t: int = spec.get("type", TYPE_NIL)
		if t == TYPE_COLOR:
			var color: Variant = _DCKitNS.Literal.read_color(v)
			if color != null:
				return color
		if t in [TYPE_INT, TYPE_FLOAT]:
			var read: Variant = _DCKitNS.Literal.read(v, t)
			if read != null:
				return read
	return v


static func _in_enum(v: Variant, enum_map: Dictionary) -> bool:
	if v is String or v is int or v is float or v is bool:
		if find_key(enum_map, str(v)) != null:
			return true
	return enum_map.values().has(v)
