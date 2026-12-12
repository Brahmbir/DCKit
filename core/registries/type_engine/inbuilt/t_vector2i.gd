# t_vector2i.gd
# Built-in Vector2i type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Vector2i()            → Vector2i.ZERO
#   Vector2i(name)        → named constant  e.g. Vector2i(UP)
#   Vector2i(x, y)        → int components — any DCResult origin
extends "../type_engine.gd"


static func create() -> DCType:
	#"INF":   Vector2i.INF
	return (
		DCType
		.new("Vector2i", "A 2D vector with [b]x[/b] and [b]y[/b] int components.", ["vec2i"])
		.returns(TYPE_VECTOR2I)
		.canonical(
			func(v):
				return [v.x, v.y],
		)
		.constant("ZERO", Vector2i.ZERO)
		.constant("ONE", Vector2i.ONE)
		.constant("LEFT", Vector2i.LEFT)
		.constant("RIGHT", Vector2i.RIGHT)
		.constant("UP", Vector2i.UP)
		.constant("DOWN", Vector2i.DOWN)
		.signature(
			"Zero vector — Vector2i(0, 0)",
			[],
			func():
				return Vector2i.ZERO,
		)
		.signature(
			"Named constant",
			[part_const()],
			func(v):
				return v,
		)
		.signature(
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
		)
		.signature(
			"XY components",
			[
				part_int("x", "Horizontal axis — right (+), left (−)"),
				part_int("y", "Vertical axis — down (+), up (−)"),
			],
			func(x, y):
				return Vector2i(x, y),
		)
	)
