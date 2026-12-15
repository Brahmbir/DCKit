# t_bool.gd
# Bool primitive — resolution logic and type definition.
# Accessed via preload; no class_name.
#
# extract() behaviour by origin
#
#   LITERAL  "true"  "yes"  "1"  "on"  (case-insensitive) → true
#   LITERAL  "false" "no"   "0"  "off" (case-insensitive) → false
#   LITERAL  anything else                            → null
#   nested / cmd  bool                                  → returned directly
#   nested / cmd  int     0                             → false
#   nested / cmd  int     nonzero                       → true
#   nested / cmd  String                                → same rules as LITERAL
#   nested / cmd  anything else                         → null
#
# Accepted literal strings
#
#   truthy  — "true"  "True"  "TRUE"  "yes"  "1"
#   falsy   — "false" "False" "FALSE" "no"   "0"
#
#   "yes" and "no" are included because they appear naturally in console usage.
#   Anything outside this set is null — no silent coercion from arbitrary strings.
#
# Usage in other type files
#
#   const DCBool = preload("./t_bool.gd")
#
#   var b = DCBool.extract(parts[0])
#   if b == null:
#       return DCResult.fail("part 'flag': expected true/false, got %s." % ...)
extends "../type_engine.gd"

const Keywords := _DCKitNS.Keywords
const _TRUTHY := [Keywords.TRUE, "yes", "1", "on"]
const _FALSY := [Keywords.FALSE, "no", "0", "off"]


# Core extraction
# Returns true, false, or null.
# null means the value cannot be interpreted as a boolean.
static func extract(val: DCResult) -> Variant:
	var r := val.value
	if r == null:
		return null
	if r is bool:
		return r
	if r is int:
		return r != 0
	if r is String:
		return _parse_string(r as String)
	return null


# Part hint factory
# Returns a  DCType.Part configured for a boolean slot.
static func part_hint(p_name: String, p_desc: String = "") -> DCType.Part:
	return (
		DCType
		.Part
		.new(p_name, "<bool>", p_desc)
		.validate(_bool_validator())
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
		.new("Bool", "Converts a value to a [b]boolean[/b].\n[color=gray]Bool()  →  false[/color]\nAccepted: [b]true[/b] / [b]false[/b], [b]yes[/b] / [b]no[/b], [b]1[/b] / [b]0[/b]")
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
					"[b]true[/b] / [b]yes[/b] / [b]1[/b]  or  [b]false[/b] / [b]no[/b] / [b]0[/b]",
					extract,
					"a boolean (true/false, yes/no, 1/0)",
					[TYPE_BOOL, TYPE_INT, TYPE_STRING],
					_bool_validator(),
					func():
						return ["true", "false", "yes", "no", "1", "0", "on", "off"],
				),
			],
			func(b):
				return b,
		)
	)


static func _parse_string(s: String) -> Variant:
	var lower := s.strip_edges().to_lower()
	if lower in _TRUTHY:
		return true
	if lower in _FALSY:
		return false
	return null


static func _bool_validator() -> Callable:
	return func(value: String) -> String:
		if value.is_empty() or value.begins_with("$"):
			return ""
		if _parse_string(value) != null:
			return ""
		return "'%s' is not a boolean. Use true/false, yes/no, or 1/0." % value
