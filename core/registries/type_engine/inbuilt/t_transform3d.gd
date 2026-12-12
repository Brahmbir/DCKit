# t_transform3d.gd
# Built-in Transform3D type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
# Transform3D() → Transform3D.IDENTITY
# Transform3D(name) → named constant
# Transform3D(basis, origin) → Basis + Vector3
# Transform3D(x, y, z, origin) → four Vector3 columns
# Transform3D(projection) → from Projection matrix
#
# Note: One-argument form properly supports existing Transform3D values
# and Projection matrices.
extends "../type_engine.gd"

const DCVector3 = preload("./t_vector3.gd")
const DCBasis = preload("./t_basis.gd")
const DCProjection = preload("./t_projection.gd")


static func create() -> DCType:
	return (
		DCType
		.new("Transform3D", "A 3D transformation matrix with rotation, scale, and translation.\n[color=gray]Stores a [b]Basis[/b] (3×3) and a [b]Vector3 origin[/b].[/color]")
		.returns(TYPE_TRANSFORM3D)
		.canonical(
			func(v):
				return [v.basis.x, v.basis.y, v.basis.z, v.origin],
		)
		.constant("IDENTITY", Transform3D.IDENTITY)
		.constant("FLIP_X", Transform3D.FLIP_X)
		.constant("FLIP_Y", Transform3D.FLIP_Y)
		.constant("FLIP_Z", Transform3D.FLIP_Z)
		.signature(
			"Identity — no transformation",
			[],
			func():
				return Transform3D.IDENTITY,
		)
		.signature(
			"Named constant",
			[part_const()],
			func(v):
				return v,
		)
		.signature(
			"Existing Transform3D or Projection",
			[
				part_of(
					TYPE_TRANSFORM3D,
					"Transform3D | Projection",
					"value",
					"Existing transform or projection",
					[],
				),
			],
			func(v):
				return v,
		)
		.signature(
			"Basis + origin",
			[
				part_of(
					TYPE_BASIS,
					"Basis",
					"basis",
					"Rotation and scale matrix — e.g. from [b]Basis(axis, angle)[/b].",
					[TYPE_BASIS],
				),
				part_of(
					TYPE_VECTOR3,
					"Vector3",
					"origin",
					"Translation in world space.",
					[TYPE_VECTOR3, TYPE_VECTOR3I],
				),
			],
			func(basis, origin):
				return Transform3D(basis, origin),
		)
		.signature(
			"Three column vectors + origin",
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
				part_of(
					TYPE_VECTOR3,
					"Vector3",
					"origin",
					"Translation in world space.",
					[TYPE_VECTOR3, TYPE_VECTOR3I],
				),
			],
			func(x, y, z, origin):
				return Transform3D(x, y, z, origin),
		)
		.signature(
			"From Projection",
			[
				part_of(
					TYPE_PROJECTION,
					"Projection",
					"projection",
					"A Projection matrix to extract the affine 3D transform from.",
					[TYPE_PROJECTION, TYPE_TRANSFORM3D],
				),
			],
			func(p):
				return Transform3D(p),
		)
	)
