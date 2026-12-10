# t_vector3.gd
# Built-in Vector3 constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
# Vector3() → Vector3.ZERO
# Vector3(name) → named constant e.g. Vector3(UP)
# Vector3(x, y, z) → float components — any DCResult origin
extends "../type_engine.gd"


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Vector3",
			"aliases": ["vec3"],
			"description": "A 3D vector with [b]x[/b], [b]y[/b], and [b]z[/b] float components.",
			"constants": {
				"ZERO": Vector3.ZERO,
				"ONE": Vector3.ONE,
				"INF": Vector3.INF,
				"LEFT": Vector3.LEFT,
				"RIGHT": Vector3.RIGHT,
				"UP": Vector3.UP,
				"DOWN": Vector3.DOWN,
				"FORWARD": Vector3.FORWARD,
				"BACK": Vector3.BACK,
				"MODEL_LEFT": Vector3.MODEL_LEFT,
				"MODEL_RIGHT": Vector3.MODEL_RIGHT,
				"MODEL_TOP": Vector3.MODEL_TOP,
				"MODEL_BOTTOM": Vector3.MODEL_BOTTOM,
				"MODEL_FRONT": Vector3.MODEL_FRONT,
				"MODEL_REAR": Vector3.MODEL_REAR,
			},
			"signatures": [
				signature(
					"Zero vector — Vector3(0, 0, 0)",
					[],
					func():
						return Vector3.ZERO,
				),
				signature(
					"Named constant",
					[part_const()],
					func(v):
						return v,
				),
				signature(
					"Convert Vector3/Vector3i",
					[
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"value",
							"Existing Vector3 or Vector3i",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						)
					],
					func(v):
						return v,
				),
				signature(
					"XYZ components",
					[
						part_float("x", "Right (+), left (−)"),
						part_float("y", "Up (+), down (−)"),
						part_float("z", "Back (+), forward (−)"),
					],
					func(x, y, z):
						return Vector3(x, y, z),
				),
			],
		},
	)


static func extract_vector3(val: DCResult) -> Variant:
	var r := val.value
	if r is Vector3:
		return r
	if r is Vector3i:
		return Vector3(r)
	return null


static func part_hint_vector3(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Vector3>", p_desc)
		.accepts([TYPE_VECTOR3, TYPE_VECTOR3I])
	)
