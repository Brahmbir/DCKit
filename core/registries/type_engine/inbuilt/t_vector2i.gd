# t_vector2i.gd
# Built-in Vector2i constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
#   Vector2i()            → Vector2i.ZERO
#   Vector2i(name)        → named constant  e.g. Vector2i(UP)
#   Vector2i(x, y)        → int components — any DCResult origin
extends "../type_engine.gd"


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Vector2i",
			"aliases": ["vec2i"],
			"description": "A 2D vector with [b]x[/b] and [b]y[/b] int components.",
			"constants": {
				"ZERO": Vector2i.ZERO,
				"ONE": Vector2i.ONE,
				#"INF":   Vector2i.INF,
				"LEFT": Vector2i.LEFT,
				"RIGHT": Vector2i.RIGHT,
				"UP": Vector2i.UP,
				"DOWN": Vector2i.DOWN,
			},
			"signatures": [
				signature(
					"Zero vector — Vector2i(0, 0)",
					[],
					func():
						return Vector2i.ZERO,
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
							TYPE_VECTOR2I,
							"Vector2i",
							"value",
							"Existing Vector2i or Vector2",
							[TYPE_VECTOR2I, TYPE_VECTOR2],
						)
					],
					func(v):
						return v,
				),
				signature(
					"XY components",
					[
						part_int("x", "Horizontal axis — right (+), left (−)"),
						part_int("y", "Vertical axis — down (+), up (−)"),
					],
					func(x, y):
						return Vector2i(x, y),
				),
			],
		},
	)


static func extract_vector2i(val: DCResult) -> Variant:
	var r := val.value
	if r is Vector2i:
		return r
	if r is Vector2:
		return Vector2i(r)
	return null


static func part_hint_vector2i(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Vector2i>", p_desc)
		.accepts([TYPE_VECTOR2I, TYPE_VECTOR2])
	)
