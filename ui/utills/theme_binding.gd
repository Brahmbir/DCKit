extends RefCounted

const TYPE := &"DCKit"
# new variation -> existing type whose stylebox it copies
const VARIATIONS := {
	"Header_PanelContainer": "ErrorList_PanelContainer",
	"Surface_PanelContainer": "ErrorList_PanelContainer",
	"Field_PanelContainer": "ErrorList_PanelContainer",
	"Overlay_PanelContainer": "Black_PanelContainer",
}
# [theme type, stylebox item, role] -> bg_color
const FILLS := [
	["Black_PanelContainer", "panel", "backdrop"],
	["Header_PanelContainer", "panel", "surface"],
	["Surface_PanelContainer", "panel", "surface"],
	["Field_PanelContainer", "panel", "field"],
	["Overlay_PanelContainer", "panel", "overlay"],
	["PopupMenu", "panel", "overlay"],
	["TooltipPanel", "panel", "overlay"],
	["PopupMenu", "hover", "select"],
	["Window", "embedded_border", "border"],
	["ItemList", "hovered", "select"],
	["ItemList", "hovered_selected", "select"],
	["ItemList", "hovered_selected_focus", "select"],
	["ItemList", "selected", "select"],
	["ItemList", "selected_focus", "select"],
	["HScrollBar", "grabber", "grabber"],
	["HScrollBar", "grabber_highlight", "grabber_hot"],
	["HScrollBar", "grabber_pressed", "grabber_hot"],
	["HScrollBar", "scroll", "track"],
	["VScrollBar", "grabber", "grabber"],
	["VScrollBar", "grabber_highlight", "grabber_hot"],
	["VScrollBar", "grabber_pressed", "grabber_hot"],
	["VScrollBar", "scroll", "track"],
]
# [theme type, stylebox item, bottom_only] -> border_color = border
const BORDERS := [
	["Header_PanelContainer", "panel", true],
	["Surface_PanelContainer", "panel", false],
	["Field_PanelContainer", "panel", false],
	["Overlay_PanelContainer", "panel", false],
	["PopupMenu", "panel", false],
	["TooltipPanel", "panel", false],
]
# [theme type, colour item, role]
const COLORS := [
	["TextEdit", "caret_color", "caret"],
	["TextEdit", "selection_color", "selection"],
	["TextEdit", "font_color", "text"],
	["TextEdit", "font_placeholder_color", "text_muted"],
	["Label", "font_color", "text"],
	["RichTextLabel", "default_color", "text"],
	["Button", "font_hover_color", "primary_hover"],
	["Button", "font_pressed_color", "primary_active"],
	["Button", "font_hover_pressed_color", "primary_active"],
	["Button", "icon_normal_color", "text_dim"],
	["Button", "icon_hover_color", "primary_hover"],
	["Button", "icon_pressed_color", "primary_active"],
	["Button", "icon_hover_pressed_color", "primary_active"],
	["Button", "icon_focus_color", "text"],
	["Header_Label", "font_color", "text_strong"],
	["Prompt_Label", "font_color", "primary"],

	["Close_Button", "font_color", "danger"],
	["Close_Button", "font_hover_color", "danger_hover"],
	["Close_Button", "font_pressed_color", "danger_active"],
	["Close_Button", "font_hover_pressed_color", "danger_active"],
	["Close_Button", "icon_normal_color", "danger"],
	["Close_Button", "icon_hover_color", "danger_hover"],
	["Close_Button", "icon_pressed_color", "danger_active"],
	["Close_Button", "icon_hover_pressed_color", "danger_active"],
	["Close_Button", "icon_focus_color", "danger_hover"],
]


static func apply(theme: Theme, roles: Dictionary) -> void:
	for v in VARIATIONS:
		if not theme.has_stylebox("panel", v):
			theme.set_type_variation(v, "PanelContainer")
			theme.set_stylebox("panel", v, theme.get_stylebox("panel", VARIATIONS[v]).duplicate())
	var own := { }
	for e in FILLS:
		var sb := _own(theme, own, e[0], e[1])
		if sb:
			sb.bg_color = roles[e[2]]
	for e in BORDERS:
		var sb := _own(theme, own, e[0], e[1])
		if sb:
			if e[2]:
				sb.border_width_bottom = maxi(sb.border_width_bottom, 1)
			else:
				sb.set_border_width_all(maxi(sb.border_width_left, 1))
			sb.border_color = roles.border
	for e in COLORS:
		theme.set_color(e[1], e[0], roles[e[2]])
	for k in roles: # every role reachable by components
		theme.set_color(k, TYPE, roles[k])


# Only StyleBoxFlat resources can receive role-based fill and border colors.
# One private copy per (type, item): roles can never leak into a shared sub-resource or default_theme.
static func _own(theme: Theme, own: Dictionary, type: String, item: String) -> StyleBoxFlat:
	var key := type + "/" + item
	if own.has(key):
		return own[key]
	var sb := theme.get_stylebox(item, type) as StyleBoxFlat
	if sb == null:
		return null
	sb = sb.duplicate()
	theme.set_stylebox(item, type, sb)
	own[key] = sb
	return sb
