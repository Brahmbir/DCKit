# t_vector3i.gd
# Built-in Vector3i constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
#   Vector3i()            → Vector3i.ZERO
#   Vector3i(name)        → named constant  e.g. Vector3i(UP)
#   Vector3i(x, y, z)     → int components — any DCResult origin
extends "../type_engine.gd"


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Vector3i",
			"aliases": ["vec3i"],
			"description": "A 3D vector with [b]x[/b], [b]y[/b], and [b]z[/b] int components.",
			"constants": {
				"ZERO": Vector3i.ZERO,
				"ONE": Vector3i.ONE,
				"LEFT": Vector3i.LEFT,
				"RIGHT": Vector3i.RIGHT,
				"UP": Vector3i.UP,
				"DOWN": Vector3i.DOWN,
				"FORWARD": Vector3i.FORWARD,
				"BACK": Vector3i.BACK,
			},
			"signatures": [
				signature(
					"Zero vector — Vector3i(0, 0, 0)",
					[],
					func():
						return Vector3i.ZERO,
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
							TYPE_VECTOR3I,
							"Vector3i",
							"value",
							"Existing Vector3i or integer-valued Vector3",
							[TYPE_VECTOR3I, TYPE_VECTOR3],
						)
					],
					func(v):
						return v,
				),
				signature(
					"XYZ components",
					[
						part_int("x", "Right (+), left (−)"),
						part_int("y", "Up (+), down (−)"),
						part_int("z", "Back (+), forward (−)"),
					],
					func(x, y, z):
						return Vector3i(x, y, z),
				),
			],
		},
	)


static func extract_vector3i(val: DCResult) -> Variant:
	var r := val.value
	if r is Vector3i:
		return r
	if r is Vector3:
		return Vector3i(r)
	return null


static func part_hint_vector3i(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Vector3i>", p_desc)
		.accepts([TYPE_VECTOR3I, TYPE_VECTOR3])
	)
