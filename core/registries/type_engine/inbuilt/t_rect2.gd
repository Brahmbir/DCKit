# t_rect2.gd
# Built-in Rect2 type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Rect2()                 → zero rectangle — position and size both (0, 0)
#   Rect2(Rect2i)           → from a Rect2i (widening — always lossless)
#   Rect2(Vector2, Vector2) → position Vector2 + size Vector2
#   Rect2(x, y, w, h)       → four floats: position (x, y) + size (w, h)
#
# Rect2i pass-through
#
#   Rect2(some_rect2i) accepts a Rect2i from any origin and widens it to a
#   Rect2. This mirrors the float/int sibling pattern used by Vector2/Vector2i
#   throughout the codebase — widening is always lossless so no check needed.
#
# No named constants
#
#   Godot 4 does not expose named constants on Rect2 (no ZERO, ONE, etc.),
#   so there is no named-constant form and no LITERAL-only restriction.
#
# DCResult origin rules
#
#   All forms accept any origin (nested type or command).
extends "../type_engine.gd"

const DCVector2 = preload("./t_vector2.gd")


static func create() -> DCType:
	return (
		DCType
		.new("Rect2", "A 2D axis-aligned rectangle defined by a [b]position[/b] and [b]size[/b] Vector2.\n[color=gray]Negative size is valid — call [b].abs()[/b] to normalise.[/color]")
		.returns(TYPE_RECT2)
		.canonical(
			func(v):
				return [v.position.x, v.position.y, v.size.x, v.size.y],
		)
		.signature(
			"Zero rectangle — Rect2(Vector2.ZERO, Vector2.ZERO)",
			[],
			func():
				return Rect2(),
		)
		.signature(
			"From Rect2i",
			[
				part_of(
					TYPE_RECT2,
					"Rect2",
					"from",
					"A Rect2 or Rect2i to use directly.",
					[TYPE_RECT2, TYPE_RECT2I],
				)
			],
			func(v):
				return v,
		)
		.signature(
			"Position + size as Vector2",
			[
				part_of(
					TYPE_VECTOR2,
					"Vector2",
					"position",
					"Top-left corner of the rectangle.",
					[TYPE_VECTOR2],
				),
				part_of(
					TYPE_VECTOR2,
					"Vector2",
					"size",
					"Width and height of the rectangle.",
					[TYPE_VECTOR2],
				),
			],
			func(position, size):
				return Rect2(position, size),
		)
		.signature(
			"Flat floats — position (x, y) + size (w, h)",
			[
				part_float("x", "Position X — left edge."),
				part_float("y", "Position Y — top edge."),
				part_float("w", "Width  (size X)."),
				part_float("h", "Height (size Y)."),
			],
			func(x, y, w, h):
				return Rect2(x, y, w, h),
		)
	)
