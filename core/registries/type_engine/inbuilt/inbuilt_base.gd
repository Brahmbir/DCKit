# inbuilt_base.gd
extends RefCounted


static func val_label(result: DCResult) -> String:
	if result.value == null:
		return _DCKitNS.Keywords.NULL
	var value_str := var_to_str(result.value)

	if result.is_literal():
		return "%s (literal)" % value_str

	return value_str


# Part hint helpers
# Named-constant slot — suggestor returns const_names, validator rejects unknowns.
# Case-insensitive. Skips variable references ($...).
static func const_part(const_names: Array) -> DCType.Part:
	return (
		DCType
		.Part
		.new("name", "<const>", "One of: " + ", ".join(const_names))
		.validate(DCType.Part.enum_validator(const_names))
		.completions(
			func() -> Array:
				return const_names,
		)
		.accepts([TYPE_STRING])
	)
