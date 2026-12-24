@tool
extends VBoxContainer
## View of one command: what it does, how to call it, and each argument.
## The argument under the cursor is marked with a bar and brighter text; everything
## else stays readable. Colours come from the DCKit theme roles. Descriptions are RAW
## BBCode, so each one gets its own label and a missing tag cannot bleed into the next.

const Sig = _DCKitNS.UI.Signature
const THEME_TYPE := &"DCKit"

# Spacing, in em (scaled by mobile_layout).
const GAP_SECTIONS := 0.9 # between description, usage and arguments
const GAP_ARGS := 0.5 # between arguments
const GAP_ARG_LINES := 0.15 # inside one argument
const GAP_FOCUS_LINES := 0.1 # between lines of the focus detail
const PAD_X := 0.6 # argument padding, left and right
const PAD_Y := 0.35 # argument padding, top and bottom
# The bar on the left edge of an argument. Reserved even when inactive, so nothing shifts.
const BAR_WIDTH := 3
const CORNER_RADIUS := 3
const BANNER_BG_ALPHA := 0.1
const FOCUS_USED_ALPHA := 0.5

var _stamp := []
var _info: Sig.CommandInfo = null
var _rows: Array[Row] = []
var _usage: RichTextLabel = null
var _focus: Sig.SpecInfo = null
var _focus_label := ""
var _active := -1


class Row:
	var info: Sig.ParamInfo
	var panel: PanelContainer
	var head: RichTextLabel
	var desc: RichTextLabel # null without a description
	var spec: RichTextLabel # null without rules, choices or fields


func show_command(info: Sig.CommandInfo) -> void:
	_info = info
	_rebuild()


## Marks the argument at `index` (-1 for none). Returns its panel so the host can scroll to it.
func set_active(index: int) -> Control:
	if index != _active:
		_active = index
		_style()
	for r in _rows:
		if r.info.index == index:
			return r.panel
	return null


func set_focus(spec: Sig.SpecInfo, label: String) -> void:
	_focus = spec
	_focus_label = label
	_style()


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", _em(GAP_SECTIONS))
	if _info != null:
		_rebuild()


# Every theme value the view bakes into its children.
func _theme_stamp() -> Array:
	var out := [_em(10.0)]
	for role in [
		"text",
		"text_dim",
		"text_muted",
		"text_strong",
		"primary",
		"primary_soft",
		"primary_bg",
		"success",
		"warning",
		"special",
		"border",
	]:
		out.append(_c(role))
	return out


func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_THEME_CHANGED and _info != null
		and is_node_ready() and _theme_stamp() != _stamp
	):
		_rebuild.call_deferred()


func _rebuild() -> void:
	_stamp = _theme_stamp()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_rows.clear()
	_usage = null
	if _info == null:
		return

	if _info.deprecated:
		add_child(_banner(_info.deprecated_message))
	if _info.description != "":
		add_child(_text(_info.description, "text"))

	var notes := PackedStringArray()
	if not _info.aliases.is_empty():
		var names := PackedStringArray()
		for a in _info.aliases:
			names.append("[color=%s]%s[/color]" % [_hex("special"), _esc(a)])
		notes.append("[color=%s]also known as[/color]  %s" % [_hex("text_muted"), ", ".join(names)])
	if _info.log_mode_name != "NORMAL":
		notes.append(
			"[color=%s]logs as %s[/color]"
			% [_hex("text_muted"), _info.log_mode_name.to_lower().replace("_", " ")],
		)
	if not notes.is_empty():
		add_child(_text("\n".join(notes), "text"))

	if _info.params.is_empty():
		add_child(_text("[i]Takes no arguments.[/i]", "text_muted"))
		return

	_usage = _text("", "text")
	add_child(_usage)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", _em(GAP_ARGS))
	add_child(list)
	for p in _info.params:
		var row := _row(p)
		_rows.append(row)
		list.add_child(row.panel)
	_style()


func _row(p: Sig.ParamInfo) -> Row:
	var r := Row.new()
	r.info = p
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", _em(GAP_ARG_LINES))
	r.head = _text("", "text")
	box.add_child(r.head)
	if p.description != "":
		r.desc = _text("", "text_dim")
		box.add_child(r.desc)
	if p.spec != null and p.spec.has_content():
		r.spec = _text("", "text_muted")
		box.add_child(r.spec)

	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, _em(PAD_X))
	for side in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, _em(PAD_Y))
	pad.add_child(box)

	r.panel = PanelContainer.new()
	r.panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.panel.add_child(pad)
	return r


# Restyles in place; the layout never changes when the cursor moves.
func _style() -> void:
	if _usage != null:
		var bits := PackedStringArray()
		for p in _info.params:
			var label := _esc(p.name) + ("…" if p.is_rest else "")
			var role := "primary_soft" if p.index == _active else "text_dim"
			bits.append("[color=%s]%s[/color]" % [_hex(role), label])
		var head := _esc(_info.title) + " " if _info.title != "" else ""
		_set_text(
			_usage,
			"[code][b][color=%s]%s[/color][/b]%s[/code]"
			% [_hex("text_strong"), head, " ".join(bits)],
		)

	for r in _rows:
		var active := r.info.index == _active
		var p := r.info
		var hint := p.spec.type if p.spec != null and p.spec.type != "" else ""
		var line := "[code][b][color=%s]%s[/color][/b][/code]%s%s" % [
			_hex("text_strong" if active else "text"),
			_esc(p.name) + ("…" if p.is_rest else ""),
			("  [color=%s]%s[/color]" % [_hex("text_muted"), _esc(hint)]) if hint != "" else "",
			("  [color=%s]suggests[/color]" % _hex("success")) if p.has_suggestions else "",
		]
		_set_text(r.head, line)
		if r.desc:
			var role := "text" if active else "text_dim"
			_set_text(r.desc, "[color=%s]%s[/color]" % [_hex(role), p.description])
		if r.spec:
			var t := _notes(p.spec)
			if active and _focus != null:
				t += _focus_detail()
			_set_text(r.spec, t.strip_edges())
		if not r.panel.has_meta(&"active") or r.panel.get_meta(&"active") != active:
			r.panel.set_meta(&"active", active)
			r.panel.add_theme_stylebox_override("panel", _bar(active))


func _set_text(label: RichTextLabel, text: String) -> void:
	if label.text != text:
		label.text = text


# Suggestions and fields of a spec, without the type (the heading already shows it).
func _notes(s: Sig.SpecInfo) -> String:
	var bits := PackedStringArray()
	if not s.suggestions.is_empty():
		bits.append(_esc(" | ".join(s.suggestions)))
	for f in s.fields:
		bits.append("%s: %s" % [_esc(f.name), _esc(f.spec.type)])
	return "  ·  ".join(bits)


# What the cursor is filling right now (an array item, a dictionary key or field).
func _focus_detail() -> String:
	var out := "\n[color=%s]%s[/color]" % [_hex("primary_soft"), _esc(_focus_label)]
	var kind := _focus.type
	if kind != "":
		out += "  [color=%s]%s[/color]" % [_hex("text_muted"), _esc(kind)]
	if _focus.desc != "":
		out += "\n" + _focus.desc
	for f in _focus.fields:
		var line := "%s  [color=%s]%s[/color]" % [
			_esc(f.name),
			_hex("text_muted"),
			_esc(f.spec.type),
		]
		if f.spec.desc != "":
			line += "  " + f.spec.desc
		var used := _focus.used.has(f.name)
		out += "\n[color=%s]%s[/color]" % [
			Color(_c("text_dim"), FOCUS_USED_ALPHA if used else 1.0).to_html(true),
			line,
		]
	return out


func _bar(active: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = _c("primary_bg") if active else Color(0, 0, 0, 0)
	s.border_color = _c("primary") if active else Color(0, 0, 0, 0)
	s.border_width_left = BAR_WIDTH
	s.set_corner_radius_all(CORNER_RADIUS)
	return s


func _banner(msg: String) -> Control:
	var warn := _c("warning")
	var s := StyleBoxFlat.new()
	s.bg_color = Color(warn, BANNER_BG_ALPHA)
	s.border_color = warn
	s.border_width_left = BAR_WIDTH
	s.set_corner_radius_all(CORNER_RADIUS)
	var text := "[b][color=%s]Deprecated[/color][/b]" % warn.to_html(false)
	if msg != "":
		text += "\n" + _esc(msg)
	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, _em(PAD_X))
	for side in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, _em(PAD_Y))
	pad.add_child(_text(text, "text"))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", s)
	panel.add_child(pad)
	return panel


func _text(bbcode: String, role: String) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("default_color", _c(role))
	l.text = bbcode
	return l


func _c(role: String) -> Color:
	return get_theme_color(role, THEME_TYPE)


func _hex(role: String) -> String:
	return _c(role).to_html(false)


func _esc(s: String) -> String:
	return s.replace("[", "[lb]")


func _em(n: float) -> int:
	return _DCKitNS.UI.mobile_layout.get_scales().em_space(n)
