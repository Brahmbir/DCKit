# t_object.gd
# Built-in Object type: looks an object up by its instance ID.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Object(id)  → the live object with that instance ID, or null when there is none
#                 (never existed, or already freed)
#
# There is no way to create an Object here; objects normally come from a command's return value.
extends "../type_authoring.gd"


static func create() -> DCType:
	return (
		DCType
		.new("Object", "An object found by its [b]instance ID[/b], or [b]null[/b] when it no longer exists.\n[color=gray]Object(26457818341)[/color]", [
			"obj"
		])
		.returns(TYPE_OBJECT)
		.canonical(
			func(v):
				return [v.get_instance_id()] if is_instance_valid(v) else null,
		)
		.signature(
			"Instance ID",
			[part_int("id", "Instance ID, as given by Object.get_instance_id().")],
			func(id):
				return instance_from_id(id) if is_instance_id_valid(id) else null,
		)
	)
