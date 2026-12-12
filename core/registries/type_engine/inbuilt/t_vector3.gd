# t_vector3.gd
# Built-in Vector3 type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
# Vector3() → Vector3.ZERO
# Vector3(name) → named constant e.g. Vector3(UP)
# Vector3(x, y, z) → float components — any DCResult origin
extends "../type_engine.gd"


static func create() -> DCType:
	return (
		DCType
		.new("Vector3", "A 3D vector with [b]x[/b], [b]y[/b], and [b]z[/b] float components.", [
			"vec3"
		])
		.returns(TYPE_VECTOR3)
		.canonical(
			func(v):
				return [v.x, v.y, v.z],
		)
		.constant("ZERO", Vector3.ZERO)
		.constant("ONE", Vector3.ONE)
		.constant("INF", Vector3.INF)
		.constant("LEFT", Vector3.LEFT)
		.constant("RIGHT", Vector3.RIGHT)
		.constant("UP", Vector3.UP)
		.constant("DOWN", Vector3.DOWN)
		.constant("FORWARD", Vector3.FORWARD)
		.constant("BACK", Vector3.BACK)
		.constant("MODEL_LEFT", Vector3.MODEL_LEFT)
		.constant("MODEL_RIGHT", Vector3.MODEL_RIGHT)
		.constant("MODEL_TOP", Vector3.MODEL_TOP)
		.constant("MODEL_BOTTOM", Vector3.MODEL_BOTTOM)
		.constant("MODEL_FRONT", Vector3.MODEL_FRONT)
		.constant("MODEL_REAR", Vector3.MODEL_REAR)
		.signature(
			"Zero vector — Vector3(0, 0, 0)",
			[],
			func():
				return Vector3.ZERO,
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
					TYPE_VECTOR3,
					"Vector3",
					"value",
					"Existing Vector3 or Vector3i",
					[TYPE_VECTOR3, TYPE_VECTOR3I],
				)
			],
			func(v):
				return v,
		)
		.signature(
			"XYZ components",
			[
				part_float("x", "Right (+), left (−)"),
				part_float("y", "Up (+), down (−)"),
				part_float("z", "Back (+), forward (−)"),
			],
			func(x, y, z):
				return Vector3(x, y, z),
		)
	)
