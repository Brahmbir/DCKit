# t_colour.gd
# Built-in Color constructor definition.
# Accessed via ConstructorRegistry; no class_name.
#
# Supported forms:
# Color() → opaque black
# Color(name) → CSS named color (e.g. "red")
# Color("#ff4400") → HTML hex (#RGB, #RGBA, #RRGGBB, #RRGGBBAA)
# Color(r, g, b) → float RGB (0.0–1.0)
# Color(r, g, b, a) → float RGBA (0.0–1.0)
# Color(r8, g8, b8) → 8-bit RGB (0–255)
# Color(r8, g8, b8, a8) → 8-bit RGBA (0–255)
#
# Auto-detection: If all values are whole numbers and any > 1.0 → treated as 8-bit.
extends "../type_engine.gd"

const NAMED_COLORS := {
	"black": Color.BLACK,
	"white": Color.WHITE,
	"red": Color.RED,
	"green": Color.GREEN,
	"blue": Color.BLUE,
	"yellow": Color.YELLOW,
	"cyan": Color.CYAN,
	"magenta": Color.MAGENTA,
	"gray": Color.GRAY,
	"orange": Color.ORANGE,
	"purple": Color.PURPLE,
	"pink": Color.PINK,
	"lime": Color.LIME,
	"teal": Color.TEAL,
	"brown": Color.BROWN,
	"olive": Color(0.5, 0.5, 0.0),
	"navy": Color(0.0, 0.0, 0.5),
	"maroon": Color(0.5, 0.0, 0.0),
	"silver": Color(0.75, 0.75, 0.75),
	"gold": Color(1.0, 0.84, 0.0),
	"transparent": Color.TRANSPARENT,
}


static func create() -> _DCKitNS.Registries.ConstructorDef:
	var rgb := func(r, g, b):
		return _from_channels([r, g, b])
	var rgba := func(r, g, b, a):
		return _from_channels([r, g, b, a])
	var chan := [
		part_float("r", "Red channel — 0.0–1.0 (float) or 0–255 (integer). Auto-detected."),
		part_float("g", "Green channel — 0.0–1.0 (float) or 0–255 (integer). Auto-detected."),
		part_float("b", "Blue channel — 0.0–1.0 (float) or 0–255 (integer). Auto-detected."),
		part_float("a", "Alpha channel — 0.0–1.0 (float) or 0–255 (integer). Auto-detected."),
	]
	return define(
		{
			"name": "Color",
			"description": "An RGBA color. Supports named colors, hex codes, float (0.0–1.0), and 8-bit (0–255) components.\n[color=gray]Auto-detection: values > 1.0 → treated as 8-bit.[/color]",
			"signatures": [
				signature(
					"Opaque black — Color(0, 0, 0, 1)",
					[],
					func():
						return Color.BLACK,
				),
				signature(
					"Named color or HTML hex",
					[
						part_custom(
							"name",
							"<string>",
							"CSS color name (e.g. [b]red[/b]) or HTML hex (e.g. [b]\"#ff4400\"[/b], [b]\"#f40\"[/b])",
							_extract_name,
							"a color name, HTML hex string, or existing Color",
							[TYPE_STRING, TYPE_COLOR],
						),
					],
					func(c):
						return c,
				),
				signature("RGB — float 0.0–1.0", chan.slice(0, 3), rgb),
				signature("RGBA — float 0.0–1.0", chan, rgba),
				signature("RGB — 8-bit 0–255", chan.slice(0, 3), rgb),
				signature("RGBA — 8-bit 0–255", chan, rgba),
			],
		},
	)


## An existing Color, an HTML hex string, or a CSS color name.
static func _extract_name(val: DCResult) -> Variant:
	if val.value is Color:
		return val.value
	if val.value is not String:
		return null
	var s: String = (val.value as String).strip_edges()
	if Color.html_is_valid(s):
		return Color.html(s)
	return NAMED_COLORS.get(s.to_lower())


## Three or four channels. All whole numbers with one above 1 → 8-bit; otherwise 0.0–1.0.
static func _from_channels(values: Array) -> Variant:
	var labels := ["r", "g", "b", "a"]
	var all_whole: bool = values.all(
		func(v: float) -> bool:
			return is_equal_approx(v, floorf(v)),
	)
	var any_gt1: bool = values.any(
		func(v: float) -> bool:
			return v > 1.0,
	)
	var eight_bit := all_whole and any_gt1
	for i in values.size():
		if eight_bit and (values[i] < 0.0 or values[i] > 255.0):
			return DCResult.fail(
				"Color part '%s': 8-bit value %s is out of range (0–255)." % [labels[i], values[i]]
			)
		if not eight_bit and (values[i] < 0.0 or values[i] > 1.0):
			return DCResult.fail(
				"Color part '%s': float value %s is out of range (0.0–1.0).\n"
				% [labels[i], values[i]]
				+ "Tip: Use integers 0–255 for 8-bit mode, e.g. Color(255, 128, 0)."
			)
	var scale := 255.0 if eight_bit else 1.0
	var a: float = values[3] / scale if values.size() == 4 else 1.0
	return Color(values[0] / scale, values[1] / scale, values[2] / scale, a)


static func extract_color(val: DCResult) -> Variant:
	var r := val.value
	if r is Color:
		return r
	if r is String:
		var s := (r as String).strip_edges()
		if Color.html_is_valid(s):
			return Color.html(s)
	return null


static func part_hint_color(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<Color>", p_desc)
		.accepts([TYPE_COLOR, TYPE_STRING])
	)
