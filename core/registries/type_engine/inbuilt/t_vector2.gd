# t_vector2.gd
# Built-in Vector2 type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Vector2()            → Vector2.ZERO
#   Vector2(name)        → named constant  e.g. Vector2(UP)
#   Vector2(x, y)        → float components — any DCResult origin
extends "../type_engine.gd"


static func create() -> DCType:
	return (
		DCType
		.new("Vector2", "A 2D vector with [b]x[/b] and [b]y[/b] float components.", ["vec2"])
		.returns(TYPE_VECTOR2)
		.canonical(
			func(v):
				return [v.x, v.y],
		)
		.constant("ZERO", Vector2.ZERO)
		.constant("ONE", Vector2.ONE)
		.constant("INF", Vector2.INF)
		.constant("LEFT", Vector2.LEFT)
		.constant("RIGHT", Vector2.RIGHT)
		.constant("UP", Vector2.UP)
		.constant("DOWN", Vector2.DOWN)
		.signature(
			"Zero vector — Vector2(0, 0)",
			[],
			func():
				return Vector2.ZERO,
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
					TYPE_VECTOR2,
					"Vector2",
					"value",
					"Existing Vector2 or Vector2i",
					[TYPE_VECTOR2, TYPE_VECTOR2I],
				)
			],
			func(v):
				return v,
		)
		.signature(
			"XY components",
			[
				part_float("x", "Horizontal axis — right (+), left (−)"),
				part_float("y", "Vertical axis — down (+), up (−)"),
			],
			func(x, y):
				return Vector2(x, y),
		)
	)
