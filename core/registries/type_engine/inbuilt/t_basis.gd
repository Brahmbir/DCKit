# t_basis.gd
# Built-in Basis constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
# Basis() → Basis.IDENTITY
# Basis(name) → named constant
# Basis(Vector3, Vector3, Vector3) → three column vectors (x, y, z)
# Basis(Vector3, float) → axis + angle (radians)
# Basis(Quaternion) → from a quaternion
#
# Note: Godot's Basis(x, y, z) constructor uses column vectors.
extends "../type_engine.gd"

const DCVector3 = preload("./t_vector3.gd")
const DCQuaternion = preload("./t_quaternion.gd")


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Basis",
			"description": "A 3×3 rotation and scale matrix.\n[color=gray]Stores three column vectors: [b]x[/b] (right), [b]y[/b] (up), [b]z[/b] (back).[/color]",
			"constants": {
				"IDENTITY": Basis.IDENTITY,
				"FLIP_X": Basis.FLIP_X,
				"FLIP_Y": Basis.FLIP_Y,
				"FLIP_Z": Basis.FLIP_Z,
			},
			"signatures": [
				signature(
					"Identity — no rotation or scale",
					[],
					func():
						return Basis.IDENTITY,
				),
				signature(
					"Named constant",
					[part_const()],
					func(v):
						return v,
				),
				signature(
					"Existing Basis or Quaternion",
					[
						part_of(
							TYPE_BASIS,
							"Basis | Quaternion",
							"value",
							"Existing basis or quaternion",
							[],
						),
					],
					func(v):
						return v,
				),
				signature(
					"Axis + angle (radians)",
					[
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"axis",
							"Normalised rotation axis — e.g. [b]Vector3.UP[/b].",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
						part_float(
							"angle",
							"Rotation angle in [b]radians[/b]. Use [b]deg_to_rad(degrees)[/b] to convert.",
						),
					],
					func(axis, angle):
						return (
							DCResult.fail(
								"Basis part 'axis': vector %s is not normalised — use a unit vector (e.g. Vector3.UP)."
								% var_to_str(axis)
							)
							if not axis.is_normalized()
							else Basis(axis, angle)
						),
				),
				signature(
					"Three column vectors",
					[
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"x",
							"X column — local right direction.",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"y",
							"Y column — local up direction.",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"z",
							"Z column — local back direction.",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
					],
					func(x, y, z):
						return Basis(x, y, z),
				),
				signature(
					"From Quaternion",
					[
						part_of(
							TYPE_QUATERNION,
							"Quaternion",
							"quaternion",
							"A unit quaternion representing the desired rotation.",
							[TYPE_QUATERNION, TYPE_BASIS],
						),
					],
					func(q):
						return Basis(q),
				),
			],
		},
	)


static func extract_basis(val: DCResult) -> Variant:
	var r := val.value
	if r is Basis:
		return r
	if r is Quaternion:
		return Basis(r as Quaternion)
	return null


static func part_hint_basis(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Basis>", p_desc)
		.accepts([TYPE_BASIS])
	)
