# t_aabb.gd
# Built-in AABB constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
# AABB() → zero AABB
# AABB(Vector3, Vector3) → position + size
# AABB(x, y, z, w, h, d) → six floats (position + size)
extends "../type_engine.gd"

const DCVector3 = preload("./t_vector3.gd")


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "AABB",
			"description": "An axis-aligned bounding box defined by a [b]position[/b] and [b]size[/b].\n[color=gray]Negative size is allowed. Use [b].abs()[/b] to normalize.[/color]",
			"signatures": [
				signature(
					"Zero AABB — AABB(Vector3.ZERO, Vector3.ZERO)",
					[],
					func():
						return AABB(),
				),
				signature(
					"Position + size (Vector3)",
					[
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"position",
							"Origin corner of the box.",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
						part_of(
							TYPE_VECTOR3,
							"Vector3",
							"size",
							"Extent of the box.",
							[TYPE_VECTOR3, TYPE_VECTOR3I],
						),
					],
					func(position, size):
						return AABB(position, size),
				),
				signature(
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
				),
			],
		},
	)


static func extract_aabb(val: DCResult) -> Variant:
	if val.value is AABB:
		return val.value
	return null


static func part_hint_aabb(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<AABB>", p_desc)
		.accepts([TYPE_AABB])
	)
