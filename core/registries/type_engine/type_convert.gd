# type_convert.gd — value conversion Godot does on its own, shared by the finalizer and the runtime.
extends RefCounted

# Types Godot converts between on its own (type_convert); a part of one type accepts the family.
const FAMILIES := [
	[TYPE_INT, TYPE_FLOAT, TYPE_BOOL],
	[TYPE_VECTOR2, TYPE_VECTOR2I],
	[TYPE_VECTOR3, TYPE_VECTOR3I],
	[TYPE_VECTOR4, TYPE_VECTOR4I],
	[TYPE_RECT2, TYPE_RECT2I],
]


## `target` first, then the other types Godot converts to it on its own (see FAMILIES).
static func accepted_types(target: int) -> Array:
	for family in FAMILIES:
		if target in family:
			var out: Array = [target]
			for t in family:
				if t != target:
					out.append(t)
			return out
	return [target]


## Converts `value` to `target` when Godot can do it without guessing, else null.
static func coerce(value: Variant, target: int) -> Variant:
	var t := typeof(value)
	if t == target:
		return value
	if t in accepted_types(target):
		return type_convert(value, target)
	return _convert(value, target)


## Conversions between related composite types that Godot offers as constructors.
static func _convert(value: Variant, target: int) -> Variant:
	match [target, typeof(value)]:
		[TYPE_QUATERNION, TYPE_BASIS]:
			return Quaternion(value as Basis)
		[TYPE_BASIS, TYPE_QUATERNION]:
			return Basis(value as Quaternion)
		[TYPE_TRANSFORM3D, TYPE_PROJECTION]:
			return Transform3D(value as Projection)
		[TYPE_PROJECTION, TYPE_TRANSFORM3D]:
			return Projection(value as Transform3D)
	return null


## The Variant type a part of kind "of" converts to; -1 when the named type is unknown.
static func target_of(part: DCType.Part, resolver: Callable) -> int:
	if part.target_type >= 0:
		return part.target_type
	if not resolver.is_valid():
		return -1
	var named = resolver.call(part.type_name)
	return named.return_type if named != null else -1
