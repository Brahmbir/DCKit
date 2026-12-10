# t_plane.gd
# Built-in Plane constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
#   Plane()                          → Plane(0, 1, 0, 0)  — XZ plane (Y-up normal)
#   Plane(name)                      → named constant  e.g. Plane(PLANE_XY)
#   Plane(plane)                     → existing Plane (pass-through)
#   Plane(a, b, c, d)                → four floats: normal components (a, b, c)
#                                      + distance from origin (d)
#   Plane(normal, d)                 → Vector3 normal + float distance
#   Plane(normal, point)             → Vector3 normal + Vector3 point on the plane
#   Plane(v1, v2, v3)                → three Vector3 points (counter-clockwise)
#
# Normal convention
#
#   Godot's Plane stores a normalised normal and a scalar d such that
#   any point P on the plane satisfies  normal · P = d.
#   When the user supplies a non-unit normal in the (a,b,c,d) or (normal,d)
#   forms, Godot normalises it automatically; we surface that in the description.
#
# DCResult origin rules
#
#   Named-constant form: LITERAL only.
#   All numeric / vector forms accept any origin.
extends "../type_engine.gd"

const DCVector3 = preload("./t_vector3.gd")


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Plane",
			"description": "An infinite plane defined by a [b]normal[/b] and a distance [b]d[/b].\n[color=gray]Points on the plane satisfy: [b]normal · P = d[/b]. Normal is automatically normalised.[/color]",
			"constants": {
				"PLANE_XY": Plane(Vector3(0, 0, 1), 0),
				"PLANE_XZ": Plane(Vector3(0, 1, 0), 0),
				"PLANE_YZ": Plane(Vector3(1, 0, 0), 0),
			},
			"signatures": [
				signature(
					"XZ plane — normal (0, 1, 0), d = 0",
					[],
					func():
						return Plane(Vector3(0, 1, 0), 0.0),
				),
				signature(
					"Named constant",
					[part_const()],
					func(v):
						return v,
				),
				signature(
					"Existing Plane",
					[part_of(TYPE_PLANE, "Plane", "value", "Existing Plane value.", [TYPE_PLANE])],
					func(v):
						return v,
				),
				signature(
					"Normal + distance",
					[
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"normal",
							"Plane normal direction — need not be unit length (auto-normalised).",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
						part_float(
							"d",
							"Signed distance from the origin along the normal. Positive = plane is shifted in the normal direction.",
						),
					],
					func(n, d):
						return Plane(n, d),
				),
				signature(
					"Normal + point on plane",
					[
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"normal",
							"Plane normal direction — need not be unit length (auto-normalised).",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"point",
							"Any point known to lie on the plane.",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
					],
					func(n, p):
						return Plane(n, p),
				),
				signature(
					"Three points (counter-clockwise)",
					[
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"v1",
							"First point on the plane.",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"v2",
							"Second point — counter-clockwise from v1.",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"v3",
							"Third point — counter-clockwise from v1.",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
					],
					func(a, b, c):
						return Plane(a, b, c),
				),
				signature(
					"Components — a, b, c (normal) + d (distance)",
					[
						part_float("a", "Normal X component."),
						part_float("b", "Normal Y component."),
						part_float("c", "Normal Z component."),
						part_float(
							"d",
							"Distance from origin. Normal (a, b, c) is auto-normalised.",
						),
					],
					func(a, b, c, d):
						return Plane(a, b, c, d),
				),
			],
		},
	)


static func extract_plane(val: DCResult) -> Variant:
	if val.value is Plane:
		return val.value
	return null


static func part_hint_plane(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Plane>", p_desc)
		.accepts([TYPE_PLANE])
	)
