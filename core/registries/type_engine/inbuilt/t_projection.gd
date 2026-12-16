extends "../type_authoring.gd"


static func create() -> DCType:
	var def := math_type(
		"Projection",
		TYPE_PROJECTION,
		(
			"A 4×4 projection matrix — used for camera perspective and orthogonal projections.\n"
			+ "[color=gray]Stores four column vectors: [b]x[/b], [b]y[/b], [b]z[/b], [b]w[/b].[/color]"
		),
		func(v):
			return [v.x, v.y, v.z, v.w],
		{ "IDENTITY": Projection.IDENTITY, "ZERO": Projection.ZERO },
	)
	zero_form(def, "Identity matrix")
	constant_form(def)
	same_form(
		def,
		"Existing Projection or Transform3D",
		part_of(
			TYPE_PROJECTION,
			"value",
			"Existing projection or transform",
			[],
			"Projection | Transform3D",
		),
	)
	def.signature(
		"From Transform3D",
		[
			part_of(
				TYPE_TRANSFORM3D,
				"transform",
				"A Transform3D to convert into a Projection matrix.",
				[TYPE_TRANSFORM3D, TYPE_PROJECTION],
			),
		],
		func(t):
			return Projection(t),
	)
	return def.signature(
		"Four column vectors",
		[
			part_of(TYPE_VECTOR4, "x", "First column — maps X basis."),
			part_of(TYPE_VECTOR4, "y", "Second column — maps Y basis."),
			part_of(TYPE_VECTOR4, "z", "Third column — maps Z basis."),
			part_of(TYPE_VECTOR4, "w", "Fourth column — maps translation / projection."),
		],
		func(x, y, z, w):
			return Projection(x, y, z, w),
	)
