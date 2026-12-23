# t_typed_dictionary.gd
# Built-in TypedDictionary type: a Dictionary whose keys and values each have one type.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   TypedDictionary(key_type, value_type)               → empty, e.g. TypedDictionary(String, int)
#   TypedDictionary(key_type, value_type, d1, d2 ...)   → the first two arguments name the types; the
#                                                         rest are dictionaries (see KeyValue), merged in
#                                                         order, later keys win
#
# Entries are checked against the types: a value of another type is an error, except that an int may
# become a float, an integral float an int, and String / StringName / NodePath convert between each other.
# Use Str(...) to keep a number as text.
extends "./t_array.gd"


static func create() -> DCType:
	return (
		DCType
		.new("TypedDictionary", "A Dictionary whose [b]keys and values have fixed types[/b]. The [b]first two[/b] arguments name the key and value types, the rest are dictionaries.\n[color=gray]TypedDictionary(String, int, KeyValue(hp, 10))[/color]", [
			"tdict"
		])
		.returns(TYPE_DICTIONARY)
		.canonical(
			func(v):
				var parts: Array = [
					_name(v.get_typed_key_builtin()),
					_name(v.get_typed_value_builtin()),
				]
				for k in v:
					parts.append(DCType.Call.of("KeyValue", [safe(k), safe(v[k])]))
				return parts,
			func(v):
				return v.is_typed_key() or v.is_typed_value(),
		)
		.signature(
			"Empty typed dictionary",
			[
				type_part("key_type", "The type of every key."),
				type_part("value_type", "The type of every value."),
			],
			func(k, v):
				return Dictionary({ }, k, &"", null, v, &"", null),
		)
		.variadic_signature(
			"Types and entries",
			[
				type_part("key_type", "The type of every key."),
				type_part("value_type", "The type of every value."),
				part_custom(
					"dictionary",
					"<Dictionary>",
					"A Dictionary (for example from KeyValue(...)).",
					func(val: DCResult) -> Variant:
						return val.value if val.success and val.value is Dictionary else null,
					"a Dictionary",
					[TYPE_DICTIONARY],
				),
			],
			func(values: Array):
				var kt: int = values[0]
				var vt: int = values[1]
				var out := Dictionary({ }, kt, &"", null, vt, &"", null)
				for i in range(2, values.size()):
					for key in values[i]:
						var fk := fit([false, _read_key(key, kt), "", true], kt)
						var fv := fit([false, values[i][key], "", true], vt)
						if not fk[0]:
							return DCResult.fail(
								"TypedDictionary: key '%s' must be %s, got %s."
								% [key, _name(kt), type_string(typeof(key))]
							)
						if not fv[0]:
							return DCResult.fail(
								"TypedDictionary: value of '%s' must be %s, got %s."
								% [key, _name(vt), type_string(typeof(values[i][key]))]
							)
						out[fk[1]] = fv[1]
				return out,
		)
	)


# A dictionary literal writes its keys as text, so read one as the key type when it can be.
static func _read_key(key: Variant, type: int) -> Variant:
	if not key is String or type == TYPE_NIL:
		return key
	var read: Variant = _DCKitNS.Literal.read(key, type)
	return key if read == null else read


static func _name(t: int) -> String:
	return "Variant" if t == TYPE_NIL else type_string(t)
