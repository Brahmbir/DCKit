extends RefCounted

const Oklch := preload("./oklch.gd")
const AutoColor := DCConsoleConfig.AutoColor
const BG_L := 0.15
const ALIAS_HUE := 300.0
# Indexed by enum value: Level LOW/NORMAL/HIGH, Saturation MUTED/NORMAL/VIBRANT, Temperature NEUTRAL/COOL/WARM
const CONTRAST := [0.8, 1.0, 1.25]
const BORDER_STEP := [0.6, 1.0, 1.5]
const SATURATION := [0.55, 1.0, 1.3]
const TEMP_HUE := [0.0, 250.0, 60.0]
const TEMP_CHROMA := [0.0, 0.012, 0.012]

static var _roles := { }


static func col(role: String) -> Color:
	return _roles.get(role, Color.MAGENTA) # magenta = missing role, loud on purpose


static func build(t: DCConsoleConfig) -> Dictionary:
	var ac := _tone(t, t.accent_color)
	var hue: float = Oklch.from_color(ac).z
	var sat: float = SATURATION[t.saturation]
	var surf := t.surface_opacity / 100.0
	var sel := t.selection
	_roles = {
		# neutrals; base L measured from simple_console_default.tres
		"tooltip": _n(t, 0.08, surf),
		"panel": _n(t, 0.15, t.panel_opacity / 100.0),
		"popup": _n(t, 0.185, surf),
		"surface": _n(t, 0.22, surf),
		"input": _n(t, 0.255, surf),
		"border": _n(t, 0.37, 1.0, BORDER_STEP[t.border_visibility]),
		"hover": _n(t, 0.51),
		"grabber": _n(t, 0.68),
		"grabber_hot": _n(t, 0.91),
		"track": Color(0, 0, 0, 0.14) if _dark(t) else Color(1, 1, 1, 0.14),
		"caret": _n(t, 0.90, 0.69),
		# selection + text
		"select": AutoColor.pick(sel, _n(t, 0.41)),
		"selection": Color(sel.color, 0.45) if sel and sel.custom else _n(t, 0.60, 0.45),
		"title": AutoColor.pick(t.text_primary, _n(t, 0.95)),
		"text": AutoColor.pick(t.text_primary, _n(t, 0.86)),
		"dim": AutoColor.pick(t.text_secondary, _n(t, 0.68)),
		"muted": AutoColor.pick(t.text_muted, _n(t, 0.52)),
		# accent family
		"accent": ac,
		"accent_hover": AutoColor.pick(t.accent_hover, Oklch.adjust(ac, 0.06)),
		"accent_pressed": AutoColor.pick(t.accent_pressed, Oklch.adjust(ac, -0.08)),
		"accent_bg": AutoColor.pick(
			t.accent_background,
			Oklch.to_color(_m(t, 0.24), 0.05 * sat, hue),
		),
		"accent_soft": Oklch.to_color(_m(t, 0.80), 0.09 * sat, hue),
		# semantic
		"success": _tone(t, t.success_color),
		"warn": _tone(t, t.warning_color),
		"error": _tone(t, t.error_color),
		"info": _tone(t, t.info_color),
		"debug": _tone(t, t.debug_color),
		"alias": Oklch.to_color(_m(t, 0.75), 0.12 * sat, ALIAS_HUE),
	}
	return _roles


static func _dark(t: DCConsoleConfig) -> bool:
	match t.theme_mode:
		DCConsoleConfig.ThemeMode.DARK:
			return true
		DCConsoleConfig.ThemeMode.LIGHT:
			return false
	return not DisplayServer.is_dark_mode_supported() or DisplayServer.is_dark_mode()


# Light mode mirrors lightness around 0.5.
static func _m(t: DCConsoleConfig, l: float) -> float:
	return l if _dark(t) else 1.0 - l


# Neutral: contrast stretches lightness away from the panel; temperature tints it.
static func _n(t: DCConsoleConfig, l: float, a := 1.0, step := 1.0) -> Color:
	l = clampf(BG_L + (l - BG_L) * CONTRAST[t.contrast] * step, 0.0, 1.0)
	var i := t.background_temperature
	return Oklch.to_color(_m(t, l), TEMP_CHROMA[i], TEMP_HUE[i], a)


# Chosen colours stay exact at Normal; Muted/Vibrant only scale chroma.
static func _tone(t: DCConsoleConfig, c: Color) -> Color:
	var s: float = SATURATION[t.saturation]
	if is_equal_approx(s, 1.0):
		return c
	var v := Oklch.from_color(c)
	return Oklch.to_color(v.x, v.y * s, v.z, c.a)
