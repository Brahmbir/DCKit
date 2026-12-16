extends "../type_authoring.gd"


static func create() -> DCType:
	var def := math_type(
		"Quaternion",
		TYPE_QUATERNION,
		(
			"A unit quaternion representing a 3D rotation.\n"
			+ "[color=gray]Components must form a unit quaternion: [b]x² + y² + z² + w² = 1[/b].[/color]"
		),
		func(v):
			return [v.x, v.y, v.z, v.w],
		{ "IDENTITY": Quaternion.IDENTITY },
	)
	zero_form(def, "Identity — no rotation")
	constant_form(def)
	same_form(
		def,
		"Existing Quaternion or Basis",
		part_of(TYPE_QUATERNION, "value", "Existing quaternion or basis.", [], "Quaternion | Basis"),
	)
	def.signature(
		"Axis + angle (radians)",
		[
			part_of(
				TYPE_VECTOR3,
				"axis",
				"Normalised rotation axis — e.g. [b]Vector3(UP)[/b] or [b]Vector3(0,1,0)[/b].",
			),
			part_float(
				"angle",
				"Rotation angle in [b]radians[/b]. Use [b]deg_to_rad(degrees)[/b] to convert from degrees.",
			),
		],
		func(axis, angle):
			if axis.is_normalized():
				return Quaternion(axis, angle)
			return DCResult.fail(
				"Quaternion part 'axis': vector %s is not normalised — use a unit vector such as Vector3(UP)."
				% var_to_str(axis)
			),
	)
	def.signature(
		"From Basis",
		[
			part_of(
				TYPE_BASIS,
				"basis",
				"A rotation matrix to convert into quaternion form.",
				[TYPE_BASIS],
			)
		],
		func(b):
			return Quaternion(b),
	)
	return def.signature(
		"Components (x, y, z, w)",
		[
			part_float("x", "X imaginary component."),
			part_float("y", "Y imaginary component."),
			part_float("z", "Z imaginary component."),
			part_float("w", "Scalar (real) component."),
		],
		func(x, y, z, w):
			return _unit_quaternion(x, y, z, w),
	)


# A non-unit quaternion is constructable but almost certainly a mistake: warn, do not fail.
static func _unit_quaternion(x: float, y: float, z: float, w: float) -> Quaternion:
	var length_sq: float = x * x + y * y + z * z + w * w
	if abs(length_sq - 1.0) > 1e-3:
		_DCKitNS.warn(
			"Quaternion._unit_quaternion()",
			"components (%s, %s, %s, %s) do not form a unit quaternion (length² = %.6f). The resulting rotation will be incorrect."
			% [x, y, z, w, length_sq],
		)
	return Quaternion(x, y, z, w)
