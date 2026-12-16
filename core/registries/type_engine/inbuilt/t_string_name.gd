# t_string_name.gd
# Built-in StringName type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   StringName()       → &""
#   StringName(value)  → any value, converted through its string form
extends "../type_authoring.gd"

const _Str = preload("./t_string.gd")


static func create() -> DCType:
	return (
		DCType
		.new("StringName", "An interned, fast-to-compare [b]string name[/b] (the [code]&\"name\"[/code] form).", [
			"sname"
		])
		.returns(TYPE_STRING_NAME)
		.canonical(
			func(v):
				return [String(v)],
		)
		.signature(
			"Empty StringName",
			[],
			func():
				return &"",
		)
		.signature(
			"Convert to StringName",
			[
				part_custom(
					"value",
					"<any>",
					"Any value — converted to its string form first.",
					_Str.extract,
					"any value",
					[TYPE_STRING, TYPE_STRING_NAME, TYPE_INT, TYPE_FLOAT, TYPE_BOOL],
				),
			],
			func(v):
				return StringName(v),
		)
	)
