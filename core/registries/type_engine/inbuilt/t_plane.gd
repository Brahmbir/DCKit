extends "../type_authoring.gd"


static func create() -> DCType:
	var def := math_type(
		"Plane",
		TYPE_PLANE,
		(
			"An infinite plane defined by a [b]normal[/b] and a distance [b]d[/b].\n"
			+ "[color=gray]Points on the plane satisfy: [b]normal · P = d[/b]. Normal is automatically normalised.[/color]"
		),
		func(v):
			return [v.normal.x, v.normal.y, v.normal.z, v.d],
		{
			"PLANE_XY": Plane(Vector3(0, 0, 1), 0),
			"PLANE_XZ": Plane(Vector3(0, 1, 0), 0),
			"PLANE_YZ": Plane(Vector3(1, 0, 0), 0),
		},
	)
	var normal_desc := "Plane normal direction — need not be unit length (auto-normalised)."
	def.signature(
		"XZ plane — normal (0, 1, 0), d = 0",
		[],
		func():
			return Plane(Vector3(0, 1, 0), 0.0),
	)
	constant_form(def)
	same_form(
		def,
		"Existing Plane",
		part_of(TYPE_PLANE, "value", "Existing Plane value.", [TYPE_PLANE]),
	)
	def.signature(
		"Normal + distance",
		[
			part_of(TYPE_VECTOR3, "normal", normal_desc),
			part_float(
				"d",
				"Signed distance from the origin along the normal. Positive = plane is shifted in the normal direction.",
			),
		],
		func(n, d):
			return Plane(n, d),
	)
	def.signature(
		"Normal + point on plane",
		[
			part_of(TYPE_VECTOR3, "normal", normal_desc),
			part_of(TYPE_VECTOR3, "point", "Any point known to lie on the plane."),
		],
		func(n, p):
			return Plane(n, p),
	)
	def.signature(
		"Three points (counter-clockwise)",
		[
			part_of(TYPE_VECTOR3, "v1", "First point on the plane."),
			part_of(TYPE_VECTOR3, "v2", "Second point — counter-clockwise from v1."),
			part_of(TYPE_VECTOR3, "v3", "Third point — counter-clockwise from v1."),
		],
		func(a, b, c):
			return Plane(a, b, c),
	)
	return def.signature(
		"Components — a, b, c (normal) + d (distance)",
		[
			part_float("a", "Normal X component."),
			part_float("b", "Normal Y component."),
			part_float("c", "Normal Z component."),
			part_float("d", "Distance from origin. Normal (a, b, c) is auto-normalised."),
		],
		func(a, b, c, d):
			return Plane(a, b, c, d),
	)
