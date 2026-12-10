# t_float.gd
# Float primitive — resolution logic and constructor type definition.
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
#   CTOR / CMD  float              → returned directly
#   CTOR / CMD  int                → cast to float
#   CTOR / CMD  String             → parsed, same as LITERAL
#   CTOR / CMD  anything else      → null
#
# Usage in other type files
#
#   const DCFloat = preload("./t_float.gd")
#
#   var f = DCFloat.extract(parts[0])
#   if f == null:
#       return DevConsoleResult.fail("part 'x': expected a number, got %s." % ...)
extends "../type_engine.gd"


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Float",
			"description": "Converts a value to a [b]float[/b].\n[color=gray]Float()  →  0.0[/color]",
			"constants": _DCKitNS.Registries.Spec.FLOAT_CONSTS,
			"signatures": [
				signature(
					"Zero value",
					[],
					func():
						return 0.0,
				),
				signature(
					"Named constant",
					[part_const()],
					func(v):
						return v,
				),
				signature(
					"Coerce to float",
					[
						part_custom(
							"value",
							"<float>",
							"Any numeric or string value to convert.",
							DCFloat.extract,
							"a number",
							[TYPE_FLOAT, TYPE_INT, TYPE_STRING],
							_DCKitNS.Registries.ConstructorDef.PartHint.float_validator(),
						),
					],
					func(f):
						return f,
				),
			],
		},
	)


static func extract(val: DCResult) -> Variant:
	return DCFloat.extract(val)


static func part_hint(p_name: String, p_desc := "") -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return DCFloat.part_hint(p_name, p_desc)
