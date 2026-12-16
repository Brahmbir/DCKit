@tool
extends "./collapsible_info_base.gd"

const Sig = _DCKitNS.UI.Signature


func _c(role: String) -> Color:
	return get_theme_color(role, "DCKit")


var TITLE_COLOR: Color:
	get:
		return _c("text_strong")
var TEXT_COLOR: Color:
	get:
		return _c("text")
var DIM_COLOR: Color:
	get:
		return _c("text_dim")
var ACCENT_COLOR: Color:
	get:
		return _c("primary_soft")
var ACTIVE_BG: Color:
	get:
		return _c("primary_bg")
var ACTIVE_BORDER: Color:
	get:
		return _c("primary")
var HINT_COLOR: Color:
	get:
		return _c("success")
var DIM_BG: Color:
	get:
		return _c("field")
var PANEL_BORDER: Color:
	get:
		return _c("border")
var WARN_COLOR: Color:
	get:
		return _c("warning")
var ALIAS_COLOR: Color:
	get:
		return _c("special")

var _param_rows: Array[ParamRow] = []
var _sig_blocks: Array[SigBlock] = []
var _count_label: RichTextLabel = null
var _scroll_tween: Tween = null
var _focus: Sig.SpecInfo = null
var _focus_label := ""

#func _notification(what: int) -> void: # TODO when i refact the component
#if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
#_rebuild_text()


func set_focus(spec: Sig.SpecInfo, label: String) -> void:
	_focus = spec
	_focus_label = label
	if info == null:
		return
	match info.type:
		"command":
			for row in _param_rows:
				_style_param_row(row, row.info.index == active_index)
		"constructor":
			if active_index >= 0:
				_apply_constructor_active(active_index)


func _create_editor_view() -> Control:
	# Same reset _create_view does, so the row handles match this view.
	_param_rows.clear()
	_sig_blocks.clear()
	_count_label = null
	_focus = null

	return _build_command(_sample_command())


func _sample_command() -> Sig.CommandInfo:
	var info := Sig.CommandInfo.new()
	info.description = "Sample command used for the editor preview."
	info.aliases = PackedStringArray(["sample", "demo"])

	var names := ["target", "amount", "options"]
	var descs := ["Who the command applies to.", "How much to apply.", ""]
	for i in names.size():
		var p := Sig.ParamInfo.new()
		p.index = i
		p.name = names[i]
		p.description = descs[i]
		p.has_suggestions = i == 0
		p.is_rest = i == names.size() - 1
		info.params.append(p)
	return info


func _create_view(info: Sig.SignatureInfo) -> Control:
	_param_rows.clear()
	_sig_blocks.clear()
	_count_label = null
	_focus = null
	match info.type:
		"command":
			return _build_command(info as Sig.CommandInfo)
		"constructor":
			return _build_constructor(info as Sig.TypeInfo)
		_:
			_DCKitNS.warn("InfoPanelComponent._create_view()", "no view for type '%s'" % info.type)
			return null


func _apply_active(index: int) -> void:
	match info.type:
		"command":
			_apply_command_active(index)
		"constructor":
			_apply_constructor_active(index)


func _build_command(info: Sig.CommandInfo) -> Control:
	var root := _vbox(1)

	if info.deprecated:
		root.add_child(_make_deprecated_banner(info.deprecated_message))
	if info.description != "":
		root.add_child(_boxed(_rich(info.description, TEXT_COLOR), 0, 0, 0, .4))
	if not info.aliases.is_empty():
		root.add_child(_make_aliases_row(info.aliases))
	if info.log_mode_name != "NORMAL":
		root.add_child(_make_log_mode_row(info.log_mode_name))

	if info.params.is_empty():
		root.add_child(_make_empty_state("No arguments"))
		return root

	var rows := _vbox(.55)
	root.add_child(rows)
	for p in info.params:
		var row := _make_param_row(p)
		_param_rows.append(row)
		rows.add_child(row.panel)
	return root


func _apply_command_active(index: int) -> void:
	var target: Control = null
	for row in _param_rows:
		var active := row.info.index == index
		_style_param_row(row, active)
		if active:
			target = row.panel
	_smooth_scroll_to(target)


func _make_param_row(p: Sig.ParamInfo) -> ParamRow:
	var row := ParamRow.new()
	row.info = p

	var root := _vbox(.2)
	row.line = _make_oneliner()
	root.add_child(row.line)
	if p.description != "":
		row.desc = _make_rich_label()
		root.add_child(_boxed(row.desc, 2, 0, 0, 0))
	if p.spec != null and p.spec.has_content():
		row.spec = _make_rich_label()
		root.add_child(_boxed(row.spec, 2, 0, 0, 0))

	row.panel = PanelContainer.new()
	row.panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.panel.add_child(_boxed(root, 0.5, .6, 1.0, .6))
	_style_param_row(row, false)
	return row


func _style_param_row(row: ParamRow, active: bool) -> void:
	var p := row.info
	var badge := ACCENT_COLOR if active else DIM_COLOR
	var name_col := TITLE_COLOR if active else TEXT_COLOR
	var arrow := "▶ " if active else "   "
	var sug := ("  [color=%s]◈[/color]" % HINT_COLOR.to_html(false)) if p.has_suggestions else ""
	var rest := ("[color=%s]…[/color]" % DIM_COLOR.to_html(false)) if p.is_rest else ""

	# [lb]/[rb] are literal brackets; a bare "[1]" would be parsed as a tag.
	row.line.text = "[color=%s]%s[b][lb]%d%s[rb][/b][/color]  [color=%s]%s[/color]%s" % [
		badge.to_html(false),
		arrow,
		p.index + 1,
		rest,
		name_col.to_html(false),
		p.name,
		sug,
	]
	if row.desc:
		row.desc.text = "[color=%s]%s[/color]" % [
			(TEXT_COLOR if active else DIM_COLOR).to_html(false),
			p.description,
		]

	if row.spec:
		var t := _spec_text(p.spec)
		if active and _focus != null:
			t += _focus_text()
		row.spec.text = "[color=%s]%s[/color]" % [DIM_COLOR.to_html(false), t]

	var style: StyleBox = _flat(ACTIVE_BG, ACTIVE_BORDER, 6) if active else StyleBoxEmpty.new()
	row.panel.add_theme_stylebox_override("panel", style)


# The line(s) for what the cursor is filling; a dictionary's fields go one per line, with their desc.
func _focus_text() -> String:
	var out := "\n▸ %s: %s" % [_focus_label, _spec_text(_focus, true)]
	if _focus.desc != "":
		out += "\n   " + _focus.desc.replace("[", "[lb]")
	for f in _focus.fields:
		var line := "%s%s: %s" % [
			f.name.replace("[", "[lb]"),
			"*" if f.required else "",
			f.spec.type,
		]
		if f.spec.desc != "":
			line += " — " + f.spec.desc.replace("[", "[lb]")
		if _focus.used.has(f.name):
			line = "[color=%s]✓ %s[/color]" % [DIM_COLOR.darkened(0.3).to_html(false), line]
		else:
			line = "[color=%s]•[/color] %s" % [ACCENT_COLOR.to_html(false), line]
		out += "\n   " + line
	return out


func _spec_text(s: Sig.SpecInfo, listing := false) -> String:
	var bits := PackedStringArray()
	if s.type != "":
		var inner := ("[lb]%s[rb]" % s.item.type) if s.item != null and s.item.type != "" else ""
		bits.append(s.type + inner)
	if s.rules != "":
		bits.append(s.rules)
	if not s.choices.is_empty():
		bits.append(" | ".join(s.choices).replace("[", "[lb]"))
	if not listing:
		for f in s.fields:
			bits.append(
				"%s%s: %s" % [f.name.replace("[", "[lb]"), "*" if f.required else "", f.spec.type]
			)
	return "  ·  ".join(bits)


func _build_constructor(info: Sig.TypeInfo) -> Control:
	var root := _vbox(.6)

	if info.description != "":
		root.add_child(_boxed(_rich(info.description, TEXT_COLOR), 0, 0, 0, .4))
	if not info.aliases.is_empty():
		root.add_child(_make_aliases_row(info.aliases))
	if info.signatures.is_empty():
		root.add_child(_make_empty_state("No signatures"))
		return root

	if info.signatures.size() > 1:
		_count_label = _make_rich_label()
		root.add_child(_count_label)

	for sig in info.signatures:
		var block := _make_sig_block(sig)
		_sig_blocks.append(block)
		root.add_child(block.panel)
	return root


func _apply_constructor_active(index: int) -> void:
	if _sig_blocks.is_empty():
		return
	var best := _best_signature(index)

	for i in _sig_blocks.size():
		var block := _sig_blocks[i]
		var is_best := i == best
		_style_sig_block(block, is_best)
		_fill_detail(block, index if is_best else -1)

	if _count_label:
		_count_label.text = "[color=%s]signature %d / %d[/color]" % [
			DIM_COLOR.to_html(false),
			best + 1,
			_sig_blocks.size(),
		]
	_smooth_scroll_to(_sig_blocks[best].panel)


# The signature matching the most parts typed so far; ties go to the first.
func _best_signature(index: int) -> int:
	var best := 0
	var best_score := -1
	for i in _sig_blocks.size():
		var m := _sig_blocks[i].info.matches_count(index)
		if m > best_score:
			best_score = m
			best = i
	return best


func _make_sig_block(sig: Sig.TypeSignatureInfo) -> SigBlock:
	var block := SigBlock.new()
	block.info = sig

	var root := _vbox(.5)
	if sig.usage != "":
		block.usage = _make_oneliner()
		root.add_child(block.usage)
	if sig.description != "":
		root.add_child(_rich(sig.description, DIM_COLOR))
	block.detail = _vbox(0)
	root.add_child(block.detail)

	block.panel = PanelContainer.new()
	block.panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.panel.add_child(_boxed(root, 1.0, .7, 1.0, .7))
	_style_sig_block(block, false)
	return block


func _style_sig_block(block: SigBlock, is_best: bool) -> void:
	if block.usage:
		block.usage.text = "[color=%s][code]%s[/code][/color]" % [
			(ACCENT_COLOR if is_best else DIM_COLOR).to_html(false),
			block.info.usage,
		]
	var style := _flat(ACTIVE_BG, ACTIVE_BORDER, 6) if is_best else _flat(DIM_BG, PANEL_BORDER, 5)
	block.panel.add_theme_stylebox_override("panel", style)


# part_index < 0 clears the detail.
func _fill_detail(block: SigBlock, part_index: int) -> void:
	for c in block.detail.get_children():
		block.detail.remove_child(c)
		c.queue_free()
	if part_index >= 0 and part_index < block.info.parts.size():
		block.detail.add_child(_make_part_detail(block.info.parts[part_index]))


func _make_part_detail(part: Sig.PartInfo) -> Control:
	var root := _vbox(.3)

	var tag := ""
	if part.type_hint != "":
		tag = ("  [color=%s]%s[/color]" % [DIM_COLOR.to_html(false), part.type_hint])

	var name_line := _make_oneliner()
	name_line.text = "[b][color=%s]%s[/color][/b]%s" % [ACCENT_COLOR.to_html(false), part.name, tag]
	root.add_child(name_line)

	if part.description != "":
		root.add_child(_rich(part.description, TEXT_COLOR))
	if part.accepted_types != "" and part.accepted_types != part.type_hint:
		root.add_child(_rich("accepts  " + part.accepted_types, DIM_COLOR))
	if part.spec != null and part.spec.has_content():
		root.add_child(_rich(_spec_text(part.spec), DIM_COLOR))
		if _focus != null:
			root.add_child(_rich(_focus_text().strip_edges(), DIM_COLOR))

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := _flat(ACTIVE_BG, ACTIVE_BORDER, 4)
	style.border_width_left = 3
	panel.add_theme_stylebox_override("panel", style)
	panel.add_child(_boxed(root, 1.0, .6, 1.0, .6))
	return _boxed(panel, 0, .5, 0, 0)


func _make_deprecated_banner(msg: String) -> Control:
	var text := "[color=%s][b]⚠  deprecated[/b][/color]" % WARN_COLOR.to_html(false)
	if msg != "":
		text += "\n[color=%s]%s[/color]" % [TEXT_COLOR.to_html(false), msg]
	var lbl := _make_rich_label()
	lbl.text = text

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := _flat(Color(WARN_COLOR, 0.08), Color(WARN_COLOR, 0.45), 4)
	style.border_width_left = 3
	panel.add_theme_stylebox_override("panel", style)
	panel.add_child(_boxed(lbl, 1, .5, 1.0, .5))
	return _boxed(panel, 0, 0, 0, .2)


func _make_aliases_row(aliases: PackedStringArray) -> Control:
	var parts: PackedStringArray = []
	for a in aliases:
		parts.append("[b][color=%s]%s[/color][/b]" % [ALIAS_COLOR.to_html(false), a])
	var lbl := _make_oneliner()
	lbl.text = "[color=%s]also  [/color]%s" % [DIM_COLOR.to_html(false), ", ".join(parts)]
	return _boxed(lbl, 0, 0, 0, .2)


func _make_log_mode_row(mode_name: String) -> Control:
	var lbl := _make_oneliner()
	lbl.text = "[color=%s]log  %s[/color]" % [
		DIM_COLOR.to_html(false),
		mode_name.to_lower().replace("_", " "),
	]
	return _boxed(lbl, 0, 0, 0, .2)


func _smooth_scroll_to(target: Control) -> void:
	if target == null or scroll_container == null:
		return

	# Let layout settle after the restyle, and after a fresh build.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(target) or not target.is_inside_tree():
		return

	var row_top := target.get_global_rect().position.y
	var scroll_top := scroll_container.get_global_rect().position.y
	var dest := int(row_top - scroll_top) + scroll_container.scroll_vertical
	dest = clampi(dest, 0, int(scroll_container.get_v_scroll_bar().max_value))

	if _scroll_tween and _scroll_tween.is_valid():
		_scroll_tween.kill()
	_scroll_tween = create_tween()
	_scroll_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_scroll_tween.tween_property(scroll_container, "scroll_vertical", dest, 0.2)


func _vbox(separation: int = 0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if separation > 0:
		v.add_theme_constant_override(
			"separation",
			_DCKitNS.UI.mobile_layout.get_scales().em_space(separation),
		)
	return v


func _flat(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	return s


func _rich(text: String, color: Color) -> RichTextLabel:
	var lbl := _make_rich_label()
	lbl.text = "[color=%s]%s[/color]" % [color.to_html(false), text]
	return lbl


func _make_empty_state(msg: String) -> Control:
	var lbl := _make_rich_label()
	lbl.text = "[color=%s][i]%s[/i][/color]" % [DIM_COLOR.to_html(false), msg]
	return _boxed(lbl, .8, .4, .8, .4)


func _make_oneliner() -> RichTextLabel:
	var lbl := _make_rich_label()
	lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	return lbl


func _make_rich_label() -> RichTextLabel:
	var lbl := RichTextLabel.new()
	lbl.bbcode_enabled = true
	lbl.fit_content = true
	lbl.scroll_active = false
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return lbl


func _boxed(node: Control, l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", _DCKitNS.UI.mobile_layout.get_scales().em_space(l))
	m.add_theme_constant_override("margin_top", _DCKitNS.UI.mobile_layout.get_scales().em_space(t))
	m.add_theme_constant_override(
		"margin_right",
		_DCKitNS.UI.mobile_layout.get_scales().em_space(r),
	)
	m.add_theme_constant_override(
		"margin_bottom",
		_DCKitNS.UI.mobile_layout.get_scales().em_space(b),
	)
	m.add_child(node)
	return m


# Handles to the parts that change when only the active slot moves.
class ParamRow:
	var info: Sig.ParamInfo
	var panel: PanelContainer
	var line: RichTextLabel
	var desc: RichTextLabel # null when the param has no description
	var spec: RichTextLabel # null when the param has no spec


class SigBlock:
	var info: Sig.TypeSignatureInfo
	var panel: PanelContainer
	var usage: RichTextLabel # null when there is no usage text
	var detail: VBoxContainer # holds the active part's detail
