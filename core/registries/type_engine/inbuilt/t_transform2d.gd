# t_transform2d.gd
# Built-in Transform2D constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
# Transform2D() → Transform2D.IDENTITY
# Transform2D(name) → named constant
# Transform2D(rotation, position) → float (radians) + Vector2
# Transform2D(rotation, scale, skew, position) → full decomposed form
# Transform2D(x, y, origin) → three Vector2 columns
#
# Disambiguation — two-part form
# Both parts of Transform2D(rotation, position) are unambiguous.
extends "../type_engine.gd"

const DCVector2 = preload("./t_vector2.gd")


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Transform2D",
			"description": "A 2D transformation matrix with rotation, scale, skew, and translation.\n[color=gray]Stores three Vector2 columns: [b]x[/b] (right), [b]y[/b] (down), [b]origin[/b] (position).[/color]",
			"constants": {
				"IDENTITY": Transform2D.IDENTITY,
				"FLIP_X": Transform2D.FLIP_X,
				"FLIP_Y": Transform2D.FLIP_Y,
			},
			"signatures": [
				signature(
					"Identity — no transformation",
					[],
					func():
						return Transform2D.IDENTITY,
				),
				signature(
					"Named constant",
					[part_const()],
					func(v):
						return v,
				),
				signature(
					"Existing Transform2D",
					[
						part_of(
							TYPE_TRANSFORM2D,
							"Transform2D",
							"value",
							"Existing Transform2D",
							[TYPE_TRANSFORM2D],
						),
					],
					func(v):
						return v,
				),
				signature(
					"Rotation + position",
					[
						part_float(
							"rotation",
							"Rotation in [b]radians[/b] — counter-clockwise positive. Use [b]deg_to_rad(degrees)[/b] to convert.",
						),
						part_of(
							TYPE_VECTOR2,
							"Vector2",
							"position",
							"Translation in world space.",
							[TYPE_VECTOR2, TYPE_VECTOR2I],
						),
					],
					func(rotation, position):
						return Transform2D(rotation, position),
				),
				signature(
					"Rotation, scale, skew, position",
					[
						part_float(
							"rotation",
							"Rotation in [b]radians[/b] — counter-clockwise positive. Use [b]deg_to_rad(degrees)[/b] to convert.",
						),
						part_of(
							TYPE_VECTOR2,
							"Vector2",
							"scale",
							"Non-uniform scale — [b]Vector2(1, 1)[/b] is no scale.",
							[TYPE_VECTOR2, TYPE_VECTOR2I],
						),
						part_float("skew", "Shear angle in [b]radians[/b] applied after rotation."),
						part_of(
							TYPE_VECTOR2,
							"Vector2",
							"position",
							"Translation in world space.",
							[TYPE_VECTOR2, TYPE_VECTOR2I],
						),
					],
					func(rotation, scale, skew, position):
						return Transform2D(rotation, scale, skew, position),
				),
				signature(
					"Three column vectors",
					[
						part_of(
							TYPE_VECTOR2,
							"Vector2",
							"x",
							"Right-axis column.",
							[TYPE_VECTOR2, TYPE_VECTOR2I],
						),
						part_of(
							TYPE_VECTOR2,
							"Vector2",
							"y",
							"Down-axis column.",
							[TYPE_VECTOR2, TYPE_VECTOR2I],
						),
						part_of(
							TYPE_VECTOR2,
							"Vector2",
							"origin",
							"Translation column.",
							[TYPE_VECTOR2, TYPE_VECTOR2I],
						),
					],
					func(x, y, origin):
						return Transform2D(x, y, origin),
				),
			],
		},
	)


static func extract_transform2d(val: DCResult) -> Variant:
	if val.value is Transform2D:
		return val.value
	return null


static func part_hint_transform2d(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Transform2D>", p_desc)
		.accepts([TYPE_TRANSFORM2D])
	)
