extends "../type_authoring.gd"


static func create() -> DCType:
	var def := math_type(
		"Transform2D",
		TYPE_TRANSFORM2D,
		(
			"A 2D transformation matrix with rotation, scale, skew, and translation.\n"
			+ "[color=gray]Stores three Vector2 columns: [b]x[/b] (right), [b]y[/b] (down), [b]origin[/b] (position).[/color]"
		),
		func(v):
			return [v.x, v.y, v.origin],
		{
			"IDENTITY": Transform2D.IDENTITY,
			"FLIP_X": Transform2D.FLIP_X,
			"FLIP_Y": Transform2D.FLIP_Y,
		},
	)
	var rotation_desc := "Rotation in [b]radians[/b] — counter-clockwise positive. Use [b]deg_to_rad(degrees)[/b] to convert."
	var position_desc := "Translation in world space."
	zero_form(def, "Identity — no transformation")
	constant_form(def)
	same_form(
		def,
		"Existing Transform2D",
		part_of(TYPE_TRANSFORM2D, "value", "Existing Transform2D", [TYPE_TRANSFORM2D]),
	)
	def.signature(
		"Rotation + position",
		[part_float("rotation", rotation_desc), part_of(TYPE_VECTOR2, "position", position_desc)],
		func(rotation, position):
			return Transform2D(rotation, position),
	)
	def.signature(
		"Rotation, scale, skew, position",
		[
			part_float("rotation", rotation_desc),
			part_of(TYPE_VECTOR2, "scale", "Non-uniform scale — [b]Vector2(1, 1)[/b] is no scale."),
			part_float("skew", "Shear angle in [b]radians[/b] applied after rotation."),
			part_of(TYPE_VECTOR2, "position", position_desc),
		],
		func(rotation, scale, skew, position):
			return Transform2D(rotation, scale, skew, position),
	)
	return def.signature(
		"Three column vectors",
		[
			part_of(TYPE_VECTOR2, "x", "Right-axis column."),
			part_of(TYPE_VECTOR2, "y", "Down-axis column."),
			part_of(TYPE_VECTOR2, "origin", "Translation column."),
		],
		func(x, y, origin):
			return Transform2D(x, y, origin),
	)
