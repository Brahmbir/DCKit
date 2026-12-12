# t_rid.gd
# Built-in RID type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   RID()      → an empty (invalid) RID
#   RID(rid)   → a copy of an existing RID, e.g. one returned by a command
#
# Godot has no way to build a RID from a number, so real RIDs come from commands or variables.
extends "../type_engine.gd"


static func create() -> DCType:
	return (
		DCType
		.new("RID", "A [b]resource ID[/b] handle used by Godot's servers. Cannot be written as a number; take it from a command's return value.")
		.returns(TYPE_RID)
		.canonical(
			func(v):
				return [] if not v.is_valid() else null,
		)
		.signature(
			"Empty RID",
			[],
			func():
				return RID(),
		)
		.signature(
			"Copy of a RID",
			[part_of(TYPE_RID, "RID", "rid", "An existing RID.", [TYPE_RID])],
			func(r):
				return r,
		)
	)
