# t_dictionary.gd
# Built-in Dictionary type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   Dictionary()                  → {}
#   Dictionary(d1, d2, d3 ...)    → every argument must itself be a Dictionary; they are merged
#                                   in order, so a later key replaces an earlier one
#
# Entries are written with KeyValue:
#   Dictionary(KeyValue(hp, 10), KeyValue(name, Bob))
#   Dictionary(Dictionary(KeyValue(a, 1)), KeyValue(b, 2))   → { "a": 1, "b": 2 }
extends "./t_array.gd"


static func create() -> DCType:
	return (
		DCType
		.new("Dictionary", "A [b]key → value[/b] map. Build it from [b]KeyValue[/b] entries or other dictionaries, which are merged (later keys win).\n[color=gray]Dictionary(KeyValue(hp, 10), KeyValue(name, Bob))[/color]", [
			"dict"
		])
		.returns(TYPE_DICTIONARY)
		.canonical(
			func(v):
				return v.keys().map(
					func(k):
						return DCType.Call.of("KeyValue", [safe(k), safe(v[k])]),
				),
			func(v):
				return not v.is_typed_key() and not v.is_typed_value(),
		)
		.signature(
			"Empty dictionary",
			[],
			func():
				return { },
		)
		.variadic_signature(
			"Merge dictionaries",
			[
				part_custom(
					"dictionary",
					"<Dictionary>",
					"A Dictionary (for example from KeyValue(...) or another Dictionary(...)).",
					func(val: DCResult) -> Variant:
						return val.value if val.success and val.value is Dictionary else null,
					"a Dictionary",
					[TYPE_DICTIONARY],
				),
			],
			func(values: Array):
				var merged := { }
				for d: Dictionary in values:
					merged.merge(d, true)
				return merged,
		)
	)
