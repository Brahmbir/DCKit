# t_rect2.gd
# Built-in Rect2 constructor definition.
# Accessed via ConstructorRegistry; no class_name.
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
#   All forms accept any origin (CONSTRUCTOR or COMMAND).
extends "../type_engine.gd"

const DCVector2 = preload("./t_vector2.gd")


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Rect2",
			"description": "A 2D axis-aligned rectangle defined by a [b]position[/b] and [b]size[/b] Vector2.\n[color=gray]Negative size is valid — call [b].abs()[/b] to normalise.[/color]",
			"signatures": [
				signature(
					"Zero rectangle — Rect2(Vector2.ZERO, Vector2.ZERO)",
					[],
					func():
						return Rect2(),
				),
				signature(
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
				),
				signature(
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
				),
				signature(
					"Flat floats — position (x, y) + size (w, h)",
					[
						part_float("x", "Position X — left edge."),
						part_float("y", "Position Y — top edge."),
						part_float("w", "Width  (size X)."),
						part_float("h", "Height (size Y)."),
					],
					func(x, y, w, h):
						return Rect2(x, y, w, h),
				),
			],
		},
	)


static func extract_rect2(val: DCResult) -> Variant:
	var r := val.value
	if r is Rect2:
		return r
	if r is Rect2i:
		return Rect2(r) # widening — always lossless
	return null


static func part_hint_rect2(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Rect2>", p_desc)
		.accepts([TYPE_RECT2, TYPE_RECT2I])
	)
