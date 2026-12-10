# t_quaternion.gd
# Built-in Quaternion constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
#   Quaternion()               → Quaternion.IDENTITY
#   Quaternion(name)           → named constant  e.g. Quaternion(IDENTITY)
#   Quaternion(quaternion)     → existing Quaternion (pass-through)
#   Quaternion(axis, angle)    → normalised Vector3 axis + float angle (radians)
#   Quaternion(basis)          → from a Basis matrix
#   Quaternion(x, y, z, w)    → four float components (raw)
#
# Component form (x, y, z, w)
#
#   Godot's component order is (x, y, z, w) — w is the scalar part.
#   The handler does NOT re-normalise; if you supply components that do not
#   form a unit quaternion the resulting rotation will be wrong. A warning
#   is issued when the length deviates from 1.0 by more than 1e-3.
#
# Axis-angle form
#
#   The axis must be a unit vector. The handler returns a clear error if it
#   is not normalised (same check as Basis).
#
# DCResult origin rules
#
#   Named-constant form: LITERAL only.
#   All other forms accept any origin (CONSTRUCTOR or COMMAND).
extends "../type_engine.gd"

const DCVector3 = preload("./t_vector3.gd")
const DCBasis = preload("./t_basis.gd")


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Quaternion",
			"description": "A unit quaternion representing a 3D rotation.\n[color=gray]Components must form a unit quaternion: [b]x² + y² + z² + w² = 1[/b].[/color]",
			"constants": { "IDENTITY": Quaternion.IDENTITY },
			"signatures": [
				signature(
					"Identity — no rotation",
					[],
					func():
						return Quaternion.IDENTITY,
				),
				signature(
					"Named constant",
					[part_const()],
					func(v):
						return v,
				),
				signature(
					"Existing Quaternion or Basis",
					[
						part_of(
							TYPE_QUATERNION,
							"Quaternion | Basis",
							"value",
							"Existing quaternion or basis.",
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
							"Normalised rotation axis — e.g. [b]Vector3(UP)[/b] or [b]Vector3(0,1,0)[/b].",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
						part_float(
							"angle",
							"Rotation angle in [b]radians[/b]. Use [b]deg_to_rad(degrees)[/b] to convert from degrees.",
						),
					],
					func(axis, angle):
						return (
							DCResult.fail(
								"Quaternion part 'axis': vector %s is not normalised — use a unit vector such as Vector3(UP)."
								% var_to_str(axis)
							)
							if not axis.is_normalized()
							else Quaternion(axis, angle)
						),
				),
				signature(
					"From Basis",
					[
						part_of(
							TYPE_BASIS,
							"Basis",
							"basis",
							"A rotation matrix to convert into quaternion form.",
							[TYPE_BASIS],
						),
					],
					func(b):
						return Quaternion(b),
				),
				signature(
					"Components (x, y, z, w)",
					[
						part_float("x", "X imaginary component."),
						part_float("y", "Y imaginary component."),
						part_float("z", "Z imaginary component."),
						part_float("w", "Scalar (real) component."),
					],
					func(x, y, z, w):
						return _unit_quaternion(x, y, z, w),
				),
			],
		},
	)


static func extract_quaternion(val: DCResult) -> Variant:
	var r := val.value
	if r is Quaternion:
		return r
	if r is Basis:
		return Quaternion(r as Basis)
	return null


static func part_hint_quaternion(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Quaternion>", p_desc)
		.accepts([TYPE_QUATERNION, TYPE_BASIS])
	)


# A non-unit quaternion is constructable but almost certainly a mistake: warn, do not fail.
static func _unit_quaternion(x: float, y: float, z: float, w: float) -> Quaternion:
	var length_sq: float = x * x + y * y + z * z + w * w
	if abs(length_sq - 1.0) > 1e-3:
		push_warning(
			"Quaternion: components (%s, %s, %s, %s) do not form a unit quaternion (length² = %.6f). The resulting rotation will be incorrect."
			% [x, y, z, w, length_sq]
		)
	return Quaternion(x, y, z, w)
