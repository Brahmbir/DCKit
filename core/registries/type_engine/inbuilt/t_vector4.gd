# t_vector4.gd
# Built-in Vector4 type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Vector4()            → Vector4.ZERO
#   Vector4(x, y, z, w)  → float components — any DCResult origin
#
# Note: Vector4 has no named constants beyond ZERO and ONE in Godot,
# so there is no named-constant form.
extends "../type_engine.gd"


static func create() -> DCType:
	return (
		DCType
		.new("Vector4", "A 4D vector with [b]x[/b], [b]y[/b], [b]z[/b], and [b]w[/b] float components.", [
			"vec4"
		])
		.returns(TYPE_VECTOR4)
		.canonical(
			func(v):
				return [v.x, v.y, v.z, v.w],
		)
		.constant("ZERO", Vector4.ZERO)
		.constant("ONE", Vector4.ONE)
		.constant("INF", Vector4.INF)
		.signature(
			"Zero vector — Vector4(0, 0, 0, 0)",
			[],
			func():
				return Vector4.ZERO,
		)
		.signature(
			"Named constant",
			[part_const()],
			func(v):
				return v,
		)
		.signature(
			"Convert Vector4/Vector4i",
			[
				part_of(
					TYPE_VECTOR4,
					"Vector4",
					"value",
					"Existing Vector4 or Vector4i",
					[TYPE_VECTOR4, TYPE_VECTOR4I],
				)
			],
			func(v):
				return v,
		)
		.signature(
			"XYZW components",
			[
				part_float("x", "X component"),
				part_float("y", "Y component"),
				part_float("z", "Z component"),
				part_float("w", "W component"),
			],
			func(x, y, z, w):
				return Vector4(x, y, z, w),
		)
	)
