# t_vector3i.gd
# Built-in Vector3i type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Vector3i()            → Vector3i.ZERO
#   Vector3i(name)        → named constant  e.g. Vector3i(UP)
#   Vector3i(x, y, z)     → int components — any DCResult origin
extends "../type_engine.gd"


static func create() -> DCType:
	return (
		DCType
		.new("Vector3i", "A 3D vector with [b]x[/b], [b]y[/b], and [b]z[/b] int components.", [
			"vec3i"
		])
		.returns(TYPE_VECTOR3I)
		.canonical(
			func(v):
				return [v.x, v.y, v.z],
		)
		.constant("ZERO", Vector3i.ZERO)
		.constant("ONE", Vector3i.ONE)
		.constant("LEFT", Vector3i.LEFT)
		.constant("RIGHT", Vector3i.RIGHT)
		.constant("UP", Vector3i.UP)
		.constant("DOWN", Vector3i.DOWN)
		.constant("FORWARD", Vector3i.FORWARD)
		.constant("BACK", Vector3i.BACK)
		.signature(
			"Zero vector — Vector3i(0, 0, 0)",
			[],
			func():
				return Vector3i.ZERO,
		)
		.signature(
			"Named constant",
			[part_const()],
			func(v):
				return v,
		)
		.signature(
			"Convert Vector3/Vector3i",
			[
				part_of(
					TYPE_VECTOR3I,
					"Vector3i",
					"value",
					"Existing Vector3i or integer-valued Vector3",
					[TYPE_VECTOR3I, TYPE_VECTOR3],
				)
			],
			func(v):
				return v,
		)
		.signature(
			"XYZ components",
			[
				part_int("x", "Right (+), left (−)"),
				part_int("y", "Up (+), down (−)"),
				part_int("z", "Back (+), forward (−)"),
			],
			func(x, y, z):
				return Vector3i(x, y, z),
		)
	)
