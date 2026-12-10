# t_int.gd
# Int primitive — resolution logic and constructor type definition.
# Accessed via preload; no class_name.
#
# extract() behaviour by origin
#
#   LITERAL  "3"      → 3
#   LITERAL  "3.9"    → 3
#   LITERAL  "-2.7"   → -2
#   LITERAL  "abc"    → null
#
#   CTOR / CMD float  → truncated toward zero
#
#   LITERAL  "1e30"   → null  (outside the 64-bit range: fails instead of wrapping/clamping)
#   LITERAL  "nan"    → null  (also "inf", "-inf")
#
# Usage in other type files
#
#   const DCInt = preload("./t_int.gd")
#
#   var i = DCInt.extract(parts[0])
#   if i == null:
#       return DevConsoleResult.fail("part 'n': expected an integer, got %s." % ...)
extends "../type_engine.gd"


static func create() -> _DCKitNS.Registries.ConstructorDef:
	return define(
		{
			"name": "Int",
			"description": "Converts a value to an [b]integer[/b].\n[color=gray]Int() → 0[/color]\n[color=gray]Floating-point values are truncated toward zero.[/color]",
			"signatures": [
				signature(
					"Zero value",
					[],
					func():
						return 0,
				),
				signature(
					"Coerce to integer",
					[
						part_custom(
							"value",
							"<int>",
							"Any integer, float, or numeric string.",
							DCInt.extract,
							"an integer",
							[TYPE_INT, TYPE_FLOAT, TYPE_STRING],
							DCInt.validator(),
							null,
							func(val):
								return _DCKitNS.Registries.Spec.range_error(val),
						),
					],
					func(i):
						return i,
				),
			],
		},
	)


static func extract(val: DCResult) -> Variant:
	return DCInt.extract(val)


static func part_hint(p_name: String, p_desc := "") -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return DCInt.part_hint(p_name, p_desc)
