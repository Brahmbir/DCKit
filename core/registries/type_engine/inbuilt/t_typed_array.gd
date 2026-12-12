# t_typed_array.gd
# Built-in TypedArray type: an Array that only holds one type.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   TypedArray(type)                 → empty typed array, e.g. TypedArray(int)
#   TypedArray(type, a, b, c ...)    → the first argument names the type, the rest are the elements
#
# The type is a name such as int, float, bool, String, Vector2, PackedInt32Array or Variant (any).
# Elements are read as that type: TypedArray(String, 1, 2) holds "1" and "2"; TypedArray(int, 1, 2)
# holds 1 and 2. An element of another type is an error.
extends "./t_array.gd"


static func create() -> DCType:
	return (
		DCType
		.new("TypedArray", "An Array that holds [b]only one type[/b]. The [b]first[/b] argument names the type, the rest are the elements.\n[color=gray]TypedArray(int, 1, 2, 3)[/color]", [
			"tarray"
		])
		.returns(TYPE_ARRAY)
		.canonical(
			func(v):
				var t: int = v.get_typed_builtin()
				return [type_string(t)] + Array(v),
			func(v):
				return v.is_typed(),
		)
		.signature(
			"Empty typed array",
			[type_part("type", "The type of every element.")],
			func(t):
				return Array([], t, &"", null),
		)
		.variadic_signature(
			"Type and elements",
			[
				type_part("type", "The type of every element."),
				raw_part("value", "An element, read as the array's type."),
			],
			func(values: Array):
				var t: int = values[0]
				var out := Array([], t, &"", null)
				for i in range(1, values.size()):
					var f := fit(values[i], t)
					if not f[0]:
						return DCResult.fail(
							"TypedArray: element %d must be %s, got %s."
							% [
								i,
								type_string(t) if t != TYPE_NIL else "Variant",
								describe(values[i]),
							],
						)
					out.append(f[1])
				return out,
		)
	)
