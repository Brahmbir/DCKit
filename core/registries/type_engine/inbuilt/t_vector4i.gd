# t_vector4i.gd
# Built-in Vector4 type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Vector4i()            → Vector4i.ZERO
#   Vector4i(x, y, z, w)  → float components — any DCResult origin
#
# Note: Vector4i has no named constants beyond ZERO and ONE in Godot,
# so there is no named-constant form.
extends "../type_engine.gd"


static func create() -> DCType:
	#"INF":  Vector4i.INF
	return (
		DCType
		.new("Vector4i", "A 4D vector with [b]x[/b], [b]y[/b], [b]z[/b], and [b]w[/b] int components.", [
			"vec4i"
		])
		.returns(TYPE_VECTOR4I)
		.canonical(
			func(v):
				return [v.x, v.y, v.z, v.w],
		)
		.constant("ZERO", Vector4i.ZERO)
		.constant("ONE", Vector4i.ONE)
		.signature(
			"Zero vector — Vector4i(0, 0, 0, 0)",
			[],
			func():
				return Vector4i.ZERO,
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
					TYPE_VECTOR4I,
					"Vector4i",
					"value",
					"Existing Vector4i or integer-valued Vector4",
					[TYPE_VECTOR4I, TYPE_VECTOR4],
				)
			],
			func(v):
				return v,
		)
		.signature(
			"XYZW components",
			[
				part_int("x", "X component"),
				part_int("y", "Y component"),
				part_int("z", "Z component"),
				part_int("w", "W component"),
			],
			func(x, y, z, w):
				return Vector4i(x, y, z, w),
		)
	)
