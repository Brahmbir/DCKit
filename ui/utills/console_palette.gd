extends RefCounted

const WARN_HUE := 70.0
const ALIAS_HUE := 300.0

static var _roles := { }


static func col(role: String) -> Color:
	return _roles.get(role, Color.MAGENTA) # magenta = missing role, loud on purpose


## Rebuilds the roles and makes them current for col().
static func build(t: DCConsoleConfig.ThemeConfig) -> Dictionary:
	_roles = {
		# neutrals; L values measured from simple_console_default.tres
		"tooltip": _n(t, 0.08),
		"panel": _n(t, 0.15, t.opacity),
		"popup": _n(t, 0.185),
		"surface": _n(t, 0.22),
		"input": _n(t, 0.255),
		"border": _n(t, 0.37),
		"select": _n(t, 0.41),
		"hover": _n(t, 0.51),
		"dim": _n(t, 0.68),
		"grabber": _n(t, 0.68),
		"text": _n(t, 0.86),
		"grabber_hot": _n(t, 0.91),
		"title": _n(t, 0.95),
		"caret": _n(t, 0.90, 0.69),
		"selection": _n(t, 0.60, 0.45),
		"track": Color(0, 0, 0, 0.14) if t.dark else Color(1, 1, 1, 0.14),
		# semantic
		"accent": _c(t, 0.64, 0.18, t.accent_hue),
		"accent_soft": _c(t, 0.80, 0.09, t.accent_hue),
		"accent_bg": _c(t, 0.24, 0.05, t.accent_hue),
		"success": _c(t, 0.88, 0.18, t.success_hue),
		"warn": _c(t, 0.77, 0.16, WARN_HUE),
		"alias": _c(t, 0.75, 0.12, ALIAS_HUE),
	}
	return _roles


# Light mode mirrors neutral lightness around 0.5.
static func _n(t: DCConsoleConfig.ThemeConfig, l: float, a := 1.0) -> Color:
	return _DCKitNS.UI.Oklch.to_color(l if t.dark else 1.0 - l, t.tint, t.hue, a)


static func _c(t: DCConsoleConfig.ThemeConfig, l: float, chroma: float, hue: float) -> Color:
	return _DCKitNS.UI.Oklch.to_color(l if t.dark else l - 0.25, chroma, hue)
