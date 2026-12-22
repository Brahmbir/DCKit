# t_bool.gd
# Bool primitive — resolution logic and type definition.
# Accessed via preload; no class_name.
#
# One rule, Literal.to_bool; unknown text is refused.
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
		.new("Bool", "Converts a value to a [b]boolean[/b].\n[color=gray]Bool()  →  false[/color]\nTrue: [b]true[/b], [b]yes[/b], [b]on[/b], nonzero. False: [b]false[/b], [b]no[/b], [b]off[/b], [b]0[/b], empty text.")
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
					"[b]true[/b] / [b]yes[/b] / [b]on[/b]  or  [b]false[/b] / [b]no[/b] / [b]off[/b], or a number",
					extract,
					"a boolean (true/false, yes/no, on/off, a number)",
					[TYPE_BOOL, TYPE_INT, TYPE_STRING],
					func():
						return Keywords.BOOLS,
				),
			],
			func(b):
				return b,
		)
	)
