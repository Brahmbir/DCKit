@tool
extends VBoxContainer
## Static view of a DC type: what it is, then every way to write it.
## It never reacts to the cursor, so it reads the same whether or not you are typing.
## All colours come from the DCKit theme roles; descriptions are RAW BBCode, so each
## one gets its own label and an unbalanced tag cannot bleed into the next row.

const Sig = _DCKitNS.UI.Signature
const THEME_TYPE := &"DCKit"

# Spacing, in em (scaled by mobile_layout).
const GAP_SECTIONS := 0.9 # between description, aliases, signatures
const GAP_SIGNATURE := 0.35 # usage, description, parts inside one signature
const GAP_PART_COLUMNS := 0.9 # part name to part text
const GAP_PART_ROWS := 0.3 # between parts
# Divider between signatures.
const RULE_HEIGHT := 1
const RULE_ALPHA := 0.6

var _stamp := []
var _info: Sig.TypeInfo = null


func show_type(info: Sig.TypeInfo) -> void:
	_info = info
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


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", _em(GAP_SECTIONS))
	if _info != null:
		_rebuild()


func _rebuild() -> void:
	_stamp = _theme_stamp()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if _info == null:
		return

	if _info.description != "":
		add_child(_text(_info.description, "text"))
	if not _info.aliases.is_empty():
		add_child(_aliases(_info.aliases))

	if _info.signatures.is_empty():
		add_child(_text("[i]Nothing to type here yet.[/i]", "text_muted"))
		return

	for i in _info.signatures.size():
		if i > 0 or get_child_count() > 0:
			add_child(_rule())
		add_child(_signature(_info.signatures[i]))


func _signature(sig: Sig.TypeSignatureInfo) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", _em(GAP_SIGNATURE))

	var open := sig.usage.find("(")
	var head := sig.usage.substr(0, open) if open > 0 else sig.usage
	var tail := sig.usage.substr(open) if open > 0 else ""
	box.add_child(
		_text(
			"[code][b][color=%s]%s[/color][/b][color=%s]%s[/color][/code]"
			% [_hex("text_strong"), _esc(head), _hex("primary_soft"), _esc(tail)],
			"text",
		),
	)

	if sig.description != "":
		box.add_child(_text(sig.description, "text_dim"))

	if not sig.parts.is_empty():
		box.add_child(_parts(sig.parts))
	return box


# Two columns: the part name, then what it is. Wraps cleanly on narrow widths.
func _parts(parts: Array[Sig.PartInfo]) -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", _em(GAP_PART_COLUMNS))
	grid.add_theme_constant_override("v_separation", _em(GAP_PART_ROWS))

	for p in parts:
		var name_lbl := _text("[code]%s[/code]" % _esc(p.name), "primary_soft")
		name_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		grid.add_child(name_lbl)

		var line := ""
		if p.type_hint != "":
			line = "[color=%s]%s[/color]" % [_hex("text_muted"), _esc(p.type_hint)]
		if p.description != "":
			line += ("  " if line != "" else "") + p.description
		if p.accepted_types != "" and p.accepted_types != p.type_hint:
			line += "\n[color=%s]accepts %s[/color]" % [_hex("text_muted"), _esc(p.accepted_types)]
		grid.add_child(_text(line, "text_dim"))
	return grid


func _aliases(aliases: PackedStringArray) -> Control:
	var names: PackedStringArray = []
	for a in aliases:
		names.append("[color=%s]%s[/color]" % [_hex("special"), _esc(a)])
	return _text(
		"[color=%s]also known as[/color]  %s" % [_hex("text_muted"), ", ".join(names)],
		"text",
	)

# --- helpers -------------------------------------------------------------------------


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


# A hairline, not a card: signatures read as one flowing page.
func _rule() -> Control:
	var r := ColorRect.new()
	r.custom_minimum_size.y = RULE_HEIGHT
	r.color = Color(_c("border"), RULE_ALPHA)
	return r


func _c(role: String) -> Color:
	return get_theme_color(role, THEME_TYPE)


func _hex(role: String) -> String:
	return _c(role).to_html(false)


func _esc(s: String) -> String:
	return s.replace("[", "[lb]")


func _em(n: float) -> int:
	return _DCKitNS.UI.mobile_layout.get_scales().em_space(n)
