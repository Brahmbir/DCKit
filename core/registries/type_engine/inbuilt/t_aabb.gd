extends "../type_authoring.gd"


static func create() -> DCType:
	var def := math_type(
		"AABB",
		TYPE_AABB,
		(
			"An axis-aligned bounding box defined by a [b]position[/b] and [b]size[/b].\n"
			+ "[color=gray]Negative size is allowed. Use [b].abs()[/b] to normalize.[/color]"
		),
		func(v):
			return [v.position.x, v.position.y, v.position.z, v.size.x, v.size.y, v.size.z],
	)
	zero_form(def, "Zero AABB — AABB(Vector3.ZERO, Vector3.ZERO)")
	def.signature(
		"Position + size (Vector3)",
		[
			part_of(TYPE_VECTOR3, "position", "Origin corner of the box."),
			part_of(TYPE_VECTOR3, "size", "Extent of the box."),
		],
		func(position, size):
			return AABB(position, size),
	)
	return def.signature(
		"Six floats — position (x,y,z) + size (w,h,d)",
		[
			part_float("x", "Position X"),
			part_float("y", "Position Y"),
			part_float("z", "Position Z"),
			part_float("w", "Size X (width)"),
			part_float("h", "Size Y (height)"),
			part_float("d", "Size Z (depth)"),
		],
		func(x, y, z, w, h, d):
			return AABB(Vector3(x, y, z), Vector3(w, h, d)),
	)
