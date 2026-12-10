# t_projection.gd
# Built-in Projection constructor definition.
# Accessed via ConstructorRegistry; no class_name.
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


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Projection",
			"description": "A 4×4 projection matrix — used for camera perspective and orthogonal projections.\n[color=gray]Stores four column vectors: [b]x[/b], [b]y[/b], [b]z[/b], [b]w[/b].[/color]",
			"constants": { "IDENTITY": Projection.IDENTITY, "ZERO": Projection.ZERO },
			"signatures": [
				signature(
					"Identity matrix",
					[],
					func():
						return Projection.IDENTITY,
				),
				signature(
					"Named constant",
					[part_const()],
					func(v):
						return v,
				),
				signature(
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
				),
				signature(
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
				),
				signature(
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
				),
			],
		},
	)


static func extract_projection(val: DCResult) -> Variant:
	var r := val.value
	if r is Projection:
		return r
	if r is Transform3D:
		return Projection(r as Transform3D)
	return null


static func part_hint_projection(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Projection>", p_desc)
		.accepts([TYPE_PROJECTION, TYPE_TRANSFORM3D])
	)
