# t_key_value.gd
# Built-in KeyValue type: a Dictionary with exactly one entry, the building block of Dictionary(...).
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   KeyValue(key, value)  → { key: value }   — both are any value (see Array for how text is read)
extends "./t_array.gd"


static func create() -> DCType:
	return (
		DCType
		.new("KeyValue", "One [b]key → value[/b] entry, returned as a one-entry Dictionary. Combine entries with [b]Dictionary(...)[/b].\n[color=gray]KeyValue(hp, 10)  →  { \"hp\": 10 }[/color]", [
			"kv"
		])
		.returns(TYPE_DICTIONARY)
		.signature(
			"Key and value",
			[any_part("key", "Any value, usually a name."), any_part("value", "Any value.")],
			func(k, v):
				return { k: v },
		)
	)
