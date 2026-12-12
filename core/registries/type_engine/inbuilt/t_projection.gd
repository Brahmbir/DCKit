# t_projection.gd
# Built-in Projection type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
# Projection() → Projection.IDENTITY
# Projection(name) → named constant
# Projection(Transform3D) → from a Transform3D
# Projection(Vector4, Vector4, Vector4, Vector4) → four column vectors
#
# Note: Static factory methods like create_perspective(), create_orthogonal(), etc.
# are not exposed as constructors. Use them directly in GDScript.
extends "../type_engine.gd"

const DCVector4 = preload("./t_vector4.gd")
const DCTransform3D = preload("./t_transform3d.gd")


static func create() -> DCType:
	return (
		DCType
		.new("Projection", "A 4×4 projection matrix — used for camera perspective and orthogonal projections.\n[color=gray]Stores four column vectors: [b]x[/b], [b]y[/b], [b]z[/b], [b]w[/b].[/color]")
		.returns(TYPE_PROJECTION)
		.canonical(
			func(v):
				return [v.x, v.y, v.z, v.w],
		)
		.constant("IDENTITY", Projection.IDENTITY)
		.constant("ZERO", Projection.ZERO)
		.signature(
			"Identity matrix",
			[],
			func():
				return Projection.IDENTITY,
		)
		.signature(
			"Named constant",
			[part_const()],
			func(v):
				return v,
		)
		.signature(
			"Existing Projection or Transform3D",
			[
				part_of(
					TYPE_PROJECTION,
					"Projection | Transform3D",
					"value",
					"Existing projection or transform",
					[],
				),
			],
			func(v):
				return v,
		)
		.signature(
			"From Transform3D",
			[
				part_of(
					TYPE_TRANSFORM3D,
					"Transform3D",
					"transform",
					"A Transform3D to convert into a Projection matrix.",
					[TYPE_TRANSFORM3D, TYPE_PROJECTION],
				),
			],
			func(t):
				return Projection(t),
		)
		.signature(
			"Four column vectors",
			[
				part_of(
					TYPE_VECTOR4,
					"Vector4",
					"x",
					"First column — maps X basis.",
					[TYPE_VECTOR4, TYPE_VECTOR4I],
				),
				part_of(
					TYPE_VECTOR4,
					"Vector4",
					"y",
					"Second column — maps Y basis.",
					[TYPE_VECTOR4, TYPE_VECTOR4I],
				),
				part_of(
					TYPE_VECTOR4,
					"Vector4",
					"z",
					"Third column — maps Z basis.",
					[TYPE_VECTOR4, TYPE_VECTOR4I],
				),
				part_of(
					TYPE_VECTOR4,
					"Vector4",
					"w",
					"Fourth column — maps translation / projection.",
					[TYPE_VECTOR4, TYPE_VECTOR4I],
				),
			],
			func(x, y, z, w):
				return Projection(x, y, z, w),
		)
	)
