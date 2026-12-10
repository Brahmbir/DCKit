# t_vector4.gd
# Built-in Vector4 constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
#   Vector4()            → Vector4.ZERO
#   Vector4(x, y, z, w)  → float components — any DCResult origin
#
# Note: Vector4 has no named constants beyond ZERO and ONE in Godot,
# so there is no named-constant form.
extends "../type_engine.gd"


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Vector4",
			"aliases": ["vec4"],
			"description": "A 4D vector with [b]x[/b], [b]y[/b], [b]z[/b], and [b]w[/b] float components.",
			"constants": { "ZERO": Vector4.ZERO, "ONE": Vector4.ONE, "INF": Vector4.INF },
			"signatures": [
				signature(
					"Zero vector — Vector4(0, 0, 0, 0)",
					[],
					func():
						return Vector4.ZERO,
				),
				signature(
					"Named constant",
					[part_const()],
					func(v):
						return v,
				),
				signature(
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
				),
				signature(
					"XYZW components",
					[
						part_float("x", "X component"),
						part_float("y", "Y component"),
						part_float("z", "Z component"),
						part_float("w", "W component"),
					],
					func(x, y, z, w):
						return Vector4(x, y, z, w),
				),
			],
		},
	)


static func extract_vector4(val: DCResult) -> Variant:
	var r := val.value
	if r is Vector4:
		return r
	if r is Vector4i:
		return Vector4(r)
	return null


static func part_hint_vector4(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Vector4>", p_desc)
		.accepts([TYPE_VECTOR4, TYPE_VECTOR4I])
	)
