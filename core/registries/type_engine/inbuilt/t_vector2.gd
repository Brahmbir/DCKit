# t_vector2.gd
# Built-in Vector2 constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
#   Vector2()            → Vector2.ZERO
#   Vector2(name)        → named constant  e.g. Vector2(UP)
#   Vector2(x, y)        → float components — any DCResult origin
extends "../type_engine.gd"


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Vector2",
			"aliases": ["vec2"],
			"description": "A 2D vector with [b]x[/b] and [b]y[/b] float components.",
			"constants": {
				"ZERO": Vector2.ZERO,
				"ONE": Vector2.ONE,
				"INF": Vector2.INF,
				"LEFT": Vector2.LEFT,
				"RIGHT": Vector2.RIGHT,
				"UP": Vector2.UP,
				"DOWN": Vector2.DOWN,
			},
			"signatures": [
				signature(
					"Zero vector — Vector2(0, 0)",
					[],
					func():
						return Vector2.ZERO,
				),
				signature(
					"Named constant",
					[part_const()],
					func(v):
						return v,
				),
				signature(
					"Convert Vector2/Vector2i",
					[
						part_of(
							TYPE_VECTOR2,
							"Vector2",
							"value",
							"Existing Vector2 or Vector2i",
							[TYPE_VECTOR2, TYPE_VECTOR2I],
						)
					],
					func(v):
						return v,
				),
				signature(
					"XY components",
					[
						part_float("x", "Horizontal axis — right (+), left (−)"),
						part_float("y", "Vertical axis — down (+), up (−)"),
					],
					func(x, y):
						return Vector2(x, y),
				),
			],
		},
	)


static func extract_vector2(val: DCResult) -> Variant:
	var r := val.value
	if r is Vector2:
		return r
	if r is Vector2i:
		return Vector2(r)
	return null


static func part_hint_vector2(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Vector2>", p_desc)
		.accepts([TYPE_VECTOR2, TYPE_VECTOR2I])
	)
