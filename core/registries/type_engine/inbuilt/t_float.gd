# t_float.gd
# Float primitive — resolution logic and type definition.
# Accessed via preload; no class_name.
#
# Two responsibilities
#
#   1. extract(val)  — static helper imported by other type files.
#                      Pulls a float out of any DCResult regardless of origin.
#                      Returns float or null — never crashes.
#
#   2. create()      — registers Float(...) as a console constructor type.
#                      Useful for explicit coercion: Float(3) → 3.0
#
# extract() behaviour by origin
#
#   LITERAL  "1.0"  "1"  "-3.14"  → parsed as float
#   LITERAL  "abc"                 → null
#   nested / cmd  float              → returned directly
#   nested / cmd  int                → cast to float
#   nested / cmd  String             → parsed, same as LITERAL
#   nested / cmd  anything else      → null
#
# Usage in other type files
#
#   const DCFloat = preload("./t_float.gd")
#
#   var f = DCFloat.extract(parts[0])
#   if f == null:
#       return DCResult.fail("part 'x': expected a number, got %s." % ...)
extends "../type_engine.gd"


static func create() -> DCType:
	return (
		DCType
		.new("Float", "Converts a value to a [b]float[/b].\n[color=gray]Float()  →  0.0[/color]")
		.returns(TYPE_FLOAT)
		.constants_from(_DCKitNS.Registries.Spec.FLOAT_CONSTS)
		.signature(
			"Zero value",
			[],
			func():
				return 0.0,
		)
		.signature(
			"Named constant",
			[part_const()],
			func(v):
				return v,
		)
		.signature(
			"Coerce to float",
			[
				part_custom(
					"value",
					"<float>",
					"Any numeric or string value to convert.",
					DCFloat.extract,
					"a number",
					[TYPE_FLOAT, TYPE_INT, TYPE_STRING],
					DCType.Part.float_validator(),
				),
			],
			func(f):
				return f,
		)
	)


static func extract(val: DCResult) -> Variant:
	return DCFloat.extract(val)


static func part_hint(p_name: String, p_desc := "") -> DCType.Part:
	return DCFloat.part_hint(p_name, p_desc)
