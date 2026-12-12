# t_rect2i.gd
# Built-in Rect2i type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Rect2i()                 → zero rectangle — position and size both (0, 0)
#   Rect2i(Rect2)            → from a Rect2 (widening — always lossless)
#   Rect2i(Vector2, Vector2) → position Vector2i + size Vector2i
#   Rect2i(x, y, w, h)        → four integer: position (x, y) + size (w, h)
#
# DCResult origin rules
#
#   All forms accept any origin (nested type or command).
extends "../type_engine.gd"

const DCVector2i = preload("./t_vector2i.gd")


static func create() -> DCType:
	return (
		DCType
		.new("Rect2i", "A 2D axis-aligned rectangle defined by a [b]position[/b] and [b]size[/b] Vector2i.\n[color=gray]Negative size is valid — call [b].abs()[/b] to normalise.[/color]")
		.returns(TYPE_RECT2I)
		.canonical(
			func(v):
				return [v.position.x, v.position.y, v.size.x, v.size.y],
		)
		.signature(
			"Zero rectangle — Rect2i(Vector2i.ZERO, Vector2i.ZERO)",
			[],
			func():
				return Rect2i(),
		)
		.signature(
			"Convert Rect2/Rect2i",
			[
				part_of(
					TYPE_RECT2I,
					"Rect2i",
					"from",
					"Existing Rect2i or integer-valued Rect2.",
					[TYPE_RECT2, TYPE_RECT2I],
				)
			],
			func(v):
				return v,
		)
		.signature(
			"Position + size as Vector2i",
			[
				part_of(
					TYPE_VECTOR2I,
					"Vector2i",
					"position",
					"Top-left corner of the rectangle.",
					[TYPE_VECTOR2I, TYPE_VECTOR2],
				),
				part_of(
					TYPE_VECTOR2I,
					"Vector2i",
					"size",
					"Width and height of the rectangle.",
					[TYPE_VECTOR2I, TYPE_VECTOR2],
				),
			],
			func(position, size):
				return Rect2i(position, size),
		)
		.signature(
			"Flat integers — position (x, y) + size (w, h)",
			[
				part_int("x", "Position X — left edge."),
				part_int("y", "Position Y — top edge."),
				part_int("w", "Width  (size X)."),
				part_int("h", "Height (size Y)."),
			],
			func(x, y, w, h):
				return Rect2i(x, y, w, h),
		)
	)
