extends RefCounted
## Colour roles of the console, built from a DCConsoleConfig.
##
## Every role is readable with get_theme_color(role, "DCKit") and can be replaced by
## DCConsoleConfig.overrides ({ role: Color }).
##
## Layers (only backdrop is translucent; each one above is opaque and lighter):
##   backdrop, surface, field, overlay, border
## Text:
##   text_strong, text, text_dim, text_muted
## Primary:
##   primary, primary_hover, primary_active, primary_soft (accent text),
##   primary_bg (active row), select (list hover/selected), selection (text selection)
## Status:
##   success, warning, danger, info, special (variables / aliases)
## Button fills:
##   success_fill, success_fill_hover, success_fill_active,
##   danger_fill, danger_fill_hover, danger_fill_active
## Widgets:
##   caret, grabber, grabber_hot, track

const Oklch := _DCKitNS.UI.Oklch
const TYPE := &"DCKit"
const SPECIAL_HUE := 300.0
const CONTRAST := [0.8, 1.0, 1.25]
const BORDER_STEP := [0.6, 1.0, 1.5]
const TINT_HUE := [0.0, 250.0, 60.0]
const TINT_CHROMA := [0.0, 0.012, 0.012]
const BASE_L := 0.15

# Only backdrop is translucent; each layer above is opaque and one step lighter.
const ELEVATION := { "backdrop": 0.15, "surface": 0.21, "field": 0.26, "overlay": 0.30 }


static func build(t: DCConsoleConfig) -> Dictionary:
	var hue: float = Oklch.from_color(t.primary).z
	var r := {
		# layers
		"backdrop": _n(t, ELEVATION.backdrop, t.opacity / 100.0), # console background
		"surface": _n(t, ELEVATION.surface), # info panel, error list, header
		"field": _n(t, ELEVATION.field), # input, rows inside surfaces
		"overlay": _n(t, ELEVATION.overlay), # popups, autosuggest, tooltip
		"border": _n(t, 0.37, 1.0, BORDER_STEP[t.borders]),
		# text
		"text_strong": _n(t, 0.95),
		"text": _n(t, 0.86),
		"text_dim": _n(t, 0.68),
		"text_muted": _n(t, 0.52),
		# primary family
		"primary": t.primary,
		"primary_hover": Oklch.adjust(t.primary, 0.06),
		"primary_active": Oklch.adjust(t.primary, -0.08),
		"primary_soft": Oklch.to_color(_m(t, 0.80), 0.09, hue), # accent text
		"primary_bg": Oklch.to_color(_m(t, 0.24), 0.05, hue), # active row background
		"select": Oklch.to_color(_m(t, 0.38), 0.07, hue), # list hover / selected
		"selection": Color(t.primary, 0.35), # text selection
		# status
		# success, warning, danger, danger_hover, danger_active, info, special
		"success": t.success,
		"warning": t.warning,
		"danger": t.danger,
		"danger_hover": Oklch.adjust(t.danger, 0.06),
		"danger_active": Oklch.adjust(t.danger, -0.08),
		"info": t.info,
		"special": Oklch.to_color(_m(t, 0.75), 0.12, SPECIAL_HUE), # variables / aliases
		# solid button fills derived from status
		"success_fill": _fill(t.success, 0.45),
		"success_fill_hover": _fill(t.success, 0.57),
		"success_fill_active": _fill(t.success, 0.70),
		"danger_fill": _fill(t.danger, 0.22),
		"danger_fill_hover": _fill(t.danger, 0.33),
		"danger_fill_active": _fill(t.danger, 0.42),
		# widgets
		"caret": _n(t, 0.90, 0.69),
		"grabber": _n(t, 0.68),
		"grabber_hot": _n(t, 0.91),
		"track": Color(0, 0, 0, 0.14) if _dark(t) else Color(1, 1, 1, 0.14),
	}
	for k in t.overrides:
		if r.has(k) and t.overrides[k] is Color:
			r[k] = t.overrides[k]
	return r


static func _dark(t: DCConsoleConfig) -> bool:
	match t.mode:
		DCConsoleConfig.Mode.DARK:
			return true
		DCConsoleConfig.Mode.LIGHT:
			return false
	return not DisplayServer.is_dark_mode_supported() or DisplayServer.is_dark_mode()


static func _m(t: DCConsoleConfig, l: float) -> float:
	return l if _dark(t) else 1.0 - l


static func _n(t: DCConsoleConfig, l: float, a := 1.0, step := 1.0) -> Color:
	l = clampf(BASE_L + (l - BASE_L) * CONTRAST[t.contrast] * step, 0.0, 1.0)
	return Oklch.to_color(_m(t, l), TINT_CHROMA[t.neutral], TINT_HUE[t.neutral], a)


static func _fill(c: Color, l: float) -> Color:
	var v := Oklch.from_color(c)
	return Oklch.to_color(l, v.y, v.z)
