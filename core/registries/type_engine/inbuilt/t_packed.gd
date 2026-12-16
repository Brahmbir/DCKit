# Built-in Packed*Array type definitions (all ten share one shape, so they live in one file).
# Accessed via TypeRegistry; no class_name.
#
# Supported forms, for every type:
#   PackedInt32Array()            → empty array
#   PackedInt32Array(a, b, c...)  → one element per argument (any number)
#
# Element parts: Byte / Int32 / Int64 take integers (range-checked), Float32 / Float64 take numbers,
# String takes anything (string form), Vector2 / Vector3 / Vector4 / Color take nested values:
#   PackedVector2Array(Vector2(1, 2), Vector2(up))
extends "../type_authoring.gd"

const _Str = preload("./t_string.gd")


# Every packed-array definition, in registration order.
static func create_all() -> Array:
	return [
		_numeric(
			"PackedByteArray",
			TYPE_PACKED_BYTE_ARRAY,
			"byte",
			0,
			255,
			func(a: Array):
				return PackedByteArray(a),
		),
		_numeric(
			"PackedInt32Array",
			TYPE_PACKED_INT32_ARRAY,
			"int",
			-2147483648,
			2147483647,
			func(a: Array):
				return PackedInt32Array(a),
		),
		_numeric(
			"PackedInt64Array",
			TYPE_PACKED_INT64_ARRAY,
			"int",
			-9223372036854775808,
			9223372036854775807,
			func(a: Array):
				return PackedInt64Array(a),
		),
		_numeric(
			"PackedFloat32Array",
			TYPE_PACKED_FLOAT32_ARRAY,
			"float",
			0.0,
			0.0,
			func(a: Array):
				return PackedFloat32Array(a),
		),
		_numeric(
			"PackedFloat64Array",
			TYPE_PACKED_FLOAT64_ARRAY,
			"float",
			0.0,
			0.0,
			func(a: Array):
				return PackedFloat64Array(a),
		),
		_strings(),
		_of(
			"PackedVector2Array",
			TYPE_PACKED_VECTOR2_ARRAY,
			TYPE_VECTOR2,
			"Vector2",
			func(a: Array):
				return PackedVector2Array(a),
		),
		_of(
			"PackedVector3Array",
			TYPE_PACKED_VECTOR3_ARRAY,
			TYPE_VECTOR3,
			"Vector3",
			func(a: Array):
				return PackedVector3Array(a),
		),
		_of(
			"PackedVector4Array",
			TYPE_PACKED_VECTOR4_ARRAY,
			TYPE_VECTOR4,
			"Vector4",
			func(a: Array):
				return PackedVector4Array(a),
		),
		_of(
			"PackedColorArray",
			TYPE_PACKED_COLOR_ARRAY,
			TYPE_COLOR,
			"Color",
			func(a: Array):
				return PackedColorArray(a),
		),
	]


static func _base(p_name: String, p_returns: int, p_what: String, p_empty: Callable) -> DCType:
	return (
		DCType
		.new(p_name, "A packed array of %s." % p_what)
		.returns(p_returns)
		.canonical(
			func(v):
				return Array(v),
		)
		.signature("Empty array", [], p_empty)
	)


# kind "byte"/"int" → integer elements with an inclusive range; "float" → number elements.
static func _numeric(
	p_name: String,
	p_returns: int,
	p_kind: String,
	p_min: int,
	p_max: int,
	p_ctor: Variant,
) -> DCType:
	var is_int := p_kind != "float"
	var part := (
		part_int("value", "Integer element.")
		if is_int
		else part_float("value", "Number element.")
	)
	return (
		_base(
			p_name,
			p_returns,
			"integers" if is_int else "floats",
			func():
				return p_ctor.call([]),
		).variadic_signature(
			"Elements",
			[part],
			func(values: Array):
				if is_int:
					for v in values:
						if v < p_min or v > p_max:
							return DCResult.fail(
								"%s elements must be between %d and %d (got %d)."
								% [p_name, p_min, p_max, v]
							)
				return p_ctor.call(values),
		)
	)


static func _strings() -> DCType:
	return (
		_base(
			"PackedStringArray",
			TYPE_PACKED_STRING_ARRAY,
			"strings",
			func():
				return PackedStringArray(),
		).variadic_signature(
			"Elements",
			[
				part_custom(
					"value",
					"<any>",
					"Any value — converted to its string form.",
					_Str.extract,
					"any value",
					[TYPE_STRING, TYPE_INT, TYPE_FLOAT, TYPE_BOOL],
				),
			],
			func(values: Array):
				return PackedStringArray(values),
		)
	)


static func _of(
	p_name: String,
	p_returns: int,
	p_elem: int,
	p_elem_name: String,
	p_ctor: Variant,
) -> DCType:
	return (
		_base(
			p_name,
			p_returns,
			p_elem_name + " values",
			func():
				return p_ctor.call([]),
		).variadic_signature(
			"Elements",
			[
				part_of(
					p_elem,
					p_elem_name.to_lower(),
					"A %s element." % p_elem_name,
					null,
					p_elem_name,
				)
			],
			func(values: Array):
				return p_ctor.call(values),
		)
	)
