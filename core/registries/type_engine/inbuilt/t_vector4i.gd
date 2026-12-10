# t_vector4i.gd
# Built-in Vector4 constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
#   Vector4i()            → Vector4i.ZERO
#   Vector4i(x, y, z, w)  → float components — any DCResult origin
#
# Note: Vector4i has no named constants beyond ZERO and ONE in Godot,
# so there is no named-constant form.
extends "../type_engine.gd"


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Vector4i",
			"aliases": ["vec4i"],
			"description": "A 4D vector with [b]x[/b], [b]y[/b], [b]z[/b], and [b]w[/b] int components.",
			"constants": {
				"ZERO": Vector4i.ZERO,
				"ONE": Vector4i.ONE,
				#"INF":  Vector4i.INF,
			},
			"signatures": [
				signature(
					"Zero vector — Vector4i(0, 0, 0, 0)",
					[],
					func():
						return Vector4i.ZERO,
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
							TYPE_VECTOR4I,
							"Vector4i",
							"value",
							"Existing Vector4i or integer-valued Vector4",
							[TYPE_VECTOR4I, TYPE_VECTOR4],
						)
					],
					func(v):
						return v,
				),
				signature(
					"XYZW components",
					[
						part_int("x", "X component"),
						part_int("y", "Y component"),
						part_int("z", "Z component"),
						part_int("w", "W component"),
					],
					func(x, y, z, w):
						return Vector4i(x, y, z, w),
				),
			],
		},
	)


static func extract_vector4i(val: DCResult) -> Variant:
	var r := val.value
	if r is Vector4i:
		return r
	if r is Vector4:
		return Vector4i(r)
	return null


static func part_hint_vector4i(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Vector4i>", p_desc)
		.accepts([TYPE_VECTOR4I, TYPE_VECTOR4])
	)
