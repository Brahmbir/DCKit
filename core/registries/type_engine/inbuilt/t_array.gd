# t_array.gd
# Built-in Array type definition (untyped), plus the shared "any value" part used by
# Array, Dictionary and KeyValue.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Array()               → []
#   Array(a, b, c ...)    → one element per argument, in order
#
# Element values (see any_extract):
#   typed text   1, 1.5, true, hello   → int, float, bool, String (inferred)
#   nested type  Vector2(1, 2), Str(42), [command]  → used as-is
# Quotes are stripped before the type sees the text, so Array("1") holds the int 1;
# write Array(Str(1)) to keep a string. Nested arrays stay nested (no flattening).
extends "../type_authoring.gd"

const Keywords := _DCKitNS.Keywords
const Spec = _DCKitNS.Registries.Spec


static func create() -> DCType:
	return (
		DCType
		.new("Array", "A list of [b]any values[/b], separated by commas.\n[color=gray]Array(1, 2.5, hello, Vector2(1, 2))[/color]")
		.returns(TYPE_ARRAY)
		.canonical(
			func(v):
				return v.map(safe),
			func(v):
				return not v.is_typed(),
		)
		.signature(
			"Empty array",
			[],
			func():
				return [],
		)
		.variadic_signature(
			"Elements",
			[any_part("value", "Any value; typed text is read as a number, bool or string.")],
			func(values: Array):
				return values,
		)
	)


# Literal text is read as int, then float, then bool, else it stays a String.
# Anything produced by a nested type or command is passed through untouched.
# Returns null for a failed command (the engine reports that as a bad part).
static func any_extract(val: DCResult) -> Variant:
	if not val.success:
		return null
	if not val.is_literal() or val._quoted or not val.value is String:
		return val.value
	var s: String = val.value.strip_edges()
	if s.is_valid_int():
		return s.to_int()
	if s.is_valid_float():
		return s.to_float()
	var truth: Variant = Keywords.bool_of(s.to_lower())
	return val.value if truth == null else truth


# Splits "1.5" / "true" / "hello" into its natural type, as any_extract does for literals.
static func infer(text: String) -> Variant:
	var s := text.strip_edges()
	if s.is_valid_int():
		return s.to_int()
	if s.is_valid_float():
		return s.to_float()
	var truth: Variant = Keywords.bool_of(s.to_lower())
	return text if truth == null else truth


# A type descriptor written as a name: int, float, String, Vector2, Variant ...
static func type_extract(val: DCResult) -> Variant:
	if not val.success:
		return null
	var t: int = Spec.type_from_text(str(val.value))
	return t if t >= 0 else null


static func type_part(p_name: String, p_desc: String) -> DCType.Part:
	return part_custom(
		p_name,
		"<type>",
		p_desc,
		type_extract,
		"a type name (int, float, String, Vector2, Variant ...)",
		[TYPE_STRING],
		Spec.type_names(),
	)


# An element of a typed collection, kept as [was_typed_text, value] so that build can read the text
# as the declared type (Array: TypedArray(String, 1) keeps "1"; TypedArray(int, 1) holds 1).
static func raw_extract(val: DCResult) -> Variant:
	if not val.success:
		return null
	return [val.is_literal() and val.value is String, val.value, val._text, val._quoted]


static func raw_part(p_name: String, p_desc: String) -> DCType.Part:
	return part_custom(
		p_name,
		"<any>",
		p_desc,
		raw_extract,
		"any value",
		range(TYPE_BOOL, TYPE_MAX),
	)


# Fits `item` ([was_typed_text, value]) to `type`. → [true, value] or [false, null].
# Text is read as the type; an int may become a float; an integral float may become an int;
# String, StringName and NodePath convert between each other.
static func fit(item: Array, type: int) -> Array:
	var v = item[1]
	if type == TYPE_NIL:
		return [true, infer(v) if item[0] and not item[3] else v]
	if type in [TYPE_STRING, TYPE_STRING_NAME] and item[2] != "":
		return [true, type_convert(item[2], type)]
	if typeof(v) == type:
		return [true, v]
	if item[0] and v is String:
		match type:
			TYPE_INT:
				if v.is_valid_int():
					return [true, v.to_int()]
			TYPE_FLOAT:
				if v.is_valid_float():
					return [true, v.to_float()]
			TYPE_BOOL:
				var truth: Variant = Keywords.bool_of(v.to_lower())
				if truth != null:
					return [true, truth]
	match type:
		TYPE_FLOAT:
			if v is int:
				return [true, float(v)]
		TYPE_INT:
			if v is float and v == floorf(v) and absf(v) < 9.0e15:
				return [true, int(v)]
		TYPE_STRING_NAME:
			if v is String:
				return [true, StringName(v)]
		TYPE_STRING:
			if v is StringName:
				return [true, String(v)]
		TYPE_NODE_PATH:
			if v is String or v is StringName:
				return [true, NodePath(v)]
	return [false, null]


static func describe(item: Array) -> String:
	return "'%s'" % item[1] if item[0] else type_string(typeof(item[1]))


# A value as an element of an untyped collection: text that would be read back as a number or bool
# is written as Str(...) so it stays text.
static func safe(v: Variant) -> Variant:
	if v is String and not infer(v) is String:
		return DCType.Call.of("Str", [v])
	return v


static func any_part(p_name: String, p_desc := "") -> DCType.Part:
	var p := part_custom(
		p_name,
		"<any>",
		p_desc,
		any_extract,
		"any value",
		range(TYPE_BOOL, TYPE_MAX),
	)
	p.nullable = true
	return p
