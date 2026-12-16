extends "../type_authoring.gd"


static func create() -> DCType:
	var def := math_type(
		"Basis",
		TYPE_BASIS,
		(
			"A 3×3 rotation and scale matrix.\n"
			+ "[color=gray]Stores three column vectors: [b]x[/b] (right), [b]y[/b] (up), [b]z[/b] (back).[/color]"
		),
		func(v):
			return [v.x, v.y, v.z],
		{
			"IDENTITY": Basis.IDENTITY,
			"FLIP_X": Basis.FLIP_X,
			"FLIP_Y": Basis.FLIP_Y,
			"FLIP_Z": Basis.FLIP_Z,
		},
	)
	zero_form(def, "Identity — no rotation or scale")
	constant_form(def)
	same_form(
		def,
		"Existing Basis or Quaternion",
		part_of(TYPE_BASIS, "value", "Existing basis or quaternion", [], "Basis | Quaternion"),
	)
	def.signature(
		"Axis + angle (radians)",
		[
			part_of(TYPE_VECTOR3, "axis", "Normalised rotation axis — e.g. [b]Vector3.UP[/b]."),
			part_float(
				"angle",
				"Rotation angle in [b]radians[/b]. Use [b]deg_to_rad(degrees)[/b] to convert.",
			),
		],
		func(axis, angle):
			if axis.is_normalized():
				return Basis(axis, angle)
			return DCResult.fail(
				"Basis part 'axis': vector %s is not normalised — use a unit vector (e.g. Vector3.UP)."
				% var_to_str(axis)
			),
	)
	def.signature(
		"Three column vectors",
		[
			part_of(TYPE_VECTOR3, "x", "X column — local right direction."),
			part_of(TYPE_VECTOR3, "y", "Y column — local up direction."),
			part_of(TYPE_VECTOR3, "z", "Z column — local back direction."),
		],
		func(x, y, z):
			return Basis(x, y, z),
	)
	return def.signature(
		"From Quaternion",
		[
			part_of(
				TYPE_QUATERNION,
				"quaternion",
				"A unit quaternion representing the desired rotation.",
				[TYPE_QUATERNION, TYPE_BASIS],
			),
		],
		func(q):
			return Basis(q),
	)
