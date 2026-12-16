extends RefCounted

# [theme type, stylebox item, role]: sets StyleBoxFlat.bg_color
const STYLES := [
	["Black_PanelContainer", "panel", "panel"],
	["ErrorList_PanelContainer", "panel", "surface"],
	["TooltipPanel", "panel", "tooltip"],
	["PopupMenu", "panel", "panel"],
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
# [theme type, colour item, role]
const COLORS := [
	["TextEdit", "caret_color", "caret"],
	["TextEdit", "selection_color", "selection"],
	["TextEdit", "font_color", "text"],
	["TextEdit", "font_placeholder_color", "muted"],
	["Label", "font_color", "text"],
	["RichTextLabel", "default_color", "text"],
	["Button", "font_hover_color", "accent_hover"],
	["Button", "font_pressed_color", "accent_pressed"],
	["Button", "font_hover_pressed_color", "accent_pressed"],
]


static func apply(theme: Theme, roles: Dictionary) -> void:
	for e in STYLES:
		var sb := theme.get_stylebox(e[1], e[0]) as StyleBoxFlat
		if sb:
			sb.bg_color = roles[e[2]]
	for e in COLORS:
		theme.set_color(e[1], e[0], roles[e[2]])
