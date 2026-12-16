extends "../type_authoring.gd"


static func create() -> DCType:
	var def := math_type(
		"Transform3D",
		TYPE_TRANSFORM3D,
		(
			"A 3D transformation matrix with rotation, scale, and translation.\n"
			+ "[color=gray]Stores a [b]Basis[/b] (3×3) and a [b]Vector3 origin[/b].[/color]"
		),
		func(v):
			return [v.basis.x, v.basis.y, v.basis.z, v.origin],
		{
			"IDENTITY": Transform3D.IDENTITY,
			"FLIP_X": Transform3D.FLIP_X,
			"FLIP_Y": Transform3D.FLIP_Y,
			"FLIP_Z": Transform3D.FLIP_Z,
		},
	)
	var position_desc := "Translation in world space."
	zero_form(def, "Identity — no transformation")
	constant_form(def)
	same_form(
		def,
		"Existing Transform3D or Projection",
		part_of(
			TYPE_TRANSFORM3D,
			"value",
			"Existing transform or projection",
			[],
			"Transform3D | Projection",
		),
	)
	def.signature(
		"Basis + origin",
		[
			part_of(
				TYPE_BASIS,
				"basis",
				"Rotation and scale matrix — e.g. from [b]Basis(axis, angle)[/b].",
				[TYPE_BASIS],
			),
			part_of(TYPE_VECTOR3, "origin", position_desc),
		],
		func(basis, origin_v):
			return Transform3D(basis, origin_v),
	)
	def.signature(
		"Three column vectors + origin",
		[
			part_of(TYPE_VECTOR3, "x", "X column — local right direction."),
			part_of(TYPE_VECTOR3, "y", "Y column — local up direction."),
			part_of(TYPE_VECTOR3, "z", "Z column — local back direction."),
			part_of(TYPE_VECTOR3, "origin", position_desc),
		],
		func(x, y, z, origin_v):
			return Transform3D(x, y, z, origin_v),
	)
	return def.signature(
		"From Projection",
		[
			part_of(
				TYPE_PROJECTION,
				"projection",
				"A Projection matrix to extract the affine 3D transform from.",
				[TYPE_PROJECTION, TYPE_TRANSFORM3D],
			),
		],
		func(p):
			return Transform3D(p),
	)
