# t_bool.gd
# Bool primitive — resolution logic and type definition.
# Accessed via preload; no class_name.
#
# One rule, Literal.to_bool: zero, "" and "false" are false; every other number or text is true.
extends "../type_authoring.gd"

const Keywords := _DCKitNS.Keywords


# null means the value cannot be interpreted as a boolean.
static func extract(val: DCResult) -> Variant:
	return _DCKitNS.Literal.to_bool(val.value)


# Part hint factory
# Returns a  DCType.Part configured for a boolean slot.
static func part_hint(p_name: String, p_desc: String = "") -> DCType.Part:
	return (
		DCType
		.Part
		.new(p_name, "<bool>", p_desc)
		.completions(
			func():
				return Keywords.BOOLS,
		)
		.accepts([TYPE_BOOL, TYPE_INT, TYPE_STRING])
	)

# Constructor type definition


static func create() -> DCType:
	return (
		DCType
		.new("Bool", "Converts a value to a [b]boolean[/b].\n[color=gray]Bool()  →  false[/color]\nFalse: [b]false[/b], [b]0[/b] and empty text. Everything else is [b]true[/b].")
		.returns(TYPE_BOOL)
		.signature(
			"Zero value — false",
			[],
			func():
				return false,
		)
		.signature(
			"Coerce to boolean",
			[
				part_custom(
					"value",
					"<bool>",
					"[b]false[/b], [b]0[/b] and empty text are false; anything else is true",
					extract,
					"a boolean",
					[TYPE_BOOL, TYPE_INT, TYPE_STRING],
					func():
						return Keywords.BOOLS,
				),
			],
			func(b):
				return b,
		)
	)
