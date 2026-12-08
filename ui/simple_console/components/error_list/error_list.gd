@tool
extends "../../../ui_base_class/error_comp_base.gd"

signal expanded_changed(expanded: bool)

const MAX_HEIGHT_IN_LINE := 8.65
const MIN_HEIGHT_IN_LINE := 4.25

## At most this many diagnostics are listed; the rest are summarised in one line.
const MAX_SHOWN := 5

@export var expanded: bool = false:
	set(value):
		_pending_expanded = value
		if is_node_ready():
			transition(value)
	get:
		return _expanded

@export var label: RichTextLabel

@export_color_no_alpha var col_error := Color("ff6b6b")
@export_color_no_alpha var col_warn := Color("ffd166")
@export_color_no_alpha var col_hint := Color("4dabf7")
@export_color_no_alpha var col_text := Color("E6E6E6")
@export_color_no_alpha var col_sub := Color("858585")

var expanded_height := 0.0:
	set(h):
		if is_equal_approx(h, expanded_height):
			return
		expanded_height = h
		if _expanded:
			_tween_height()

var _diags: Array = []

var _pending_expanded := false
var _expanded := false
var _tween: Tween

@onready var margin := $MarginContainer


func _ready() -> void:
	clip_contents = true

	label.bbcode_enabled = true
	label.meta_clicked.connect(_on_meta_clicked)

	_DCKitNS.UI.mobile_layout.changed.connect(
		func(_v):
			_rebuild_text(),
	)
	_DCKitNS.UI.mobile_layout.get_scales().font_changed.connect(_on_font_changed)
	label.resized.connect(_update_height)
	_on_font_changed()

	size_flags_vertical = SIZE_SHRINK_BEGIN
	modulate.a = 0.0
	custom_minimum_size.y = 0.0
	_apply(_pending_expanded)


func show_diagnostic(diags: Array) -> void:
	_diags = diags.duplicate()
	_diags.sort_custom(
		func(a, b) -> bool:
			return a.severity > b.severity if a.severity != b.severity else a.position < b.position,
	)
	_rebuild_text()
	transition(not diags.is_empty())


func transition(expanded: bool) -> void:
	if expanded == _expanded:
		return
	_expanded = expanded
	expanded_changed.emit(expanded)
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(self, "modulate:a", 1.0 if expanded else 0.0, 0.18)
	_tween.tween_property(self, "custom_minimum_size:y", expanded_height if expanded else 0.0, 0.18)


func _on_font_changed(_v: float = 0.0) -> void:
	_update_height()


func _update_height() -> void:
	var em: float = _DCKitNS.UI.mobile_layout.get_scales().em_font(1)
	var pad: int = margin.get_theme_constant("margin_top") + margin.get_theme_constant(
		"margin_bottom"
	)
	expanded_height = clampf(
		label.get_content_height() + pad,
		MIN_HEIGHT_IN_LINE * em,
		MAX_HEIGHT_IN_LINE * em,
	)


func _tween_height() -> void:
	if _tween:
		_tween.kill()
	modulate.a = 1.0
	_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(self, "custom_minimum_size:y", expanded_height, 0.12)


func _rebuild_text() -> void:
	if label == null or _diags.is_empty():
		return

	var bb := ""
	for i in mini(_diags.size(), MAX_SHOWN):
		var diag = _diags[i]
		var d: Dictionary = diag.to_ui_dict()
		# The glyph names the stage; its colour is the severity, as the source tag's was before.
		var glyph := "λ"
		match diag.source:
			diag.Source.PARSER:
				glyph = "¶"
			diag.Source.SEMANTIC:
				glyph = "≡"
		var glyph_col: Color
		match diag.severity:
			diag.Severity.ERROR:
				glyph_col = col_error
			diag.Severity.WARNING:
				glyph_col = col_warn
			_:
				glyph_col = col_hint

		var msg := _esc(d.get("message", ""))
		var nav := "nav:%d,%d" % [int(d.get("position", -1)), int(d.get("length", -1))]
		bb += "[color=#%s][b]%s[/b][/color] [url=%s][color=#%s]%s[/color][/url]\n" % [
			glyph_col.to_html(false),
			glyph,
			nav,
			col_text.to_html(false),
			msg,
		]

		var actions: Array = d.get("actions", [])
		var hint := _esc(d.get("hint", ""))
		var titles: Array = actions.map(
			func(a):
				return _esc(a.get("title", "")),
		)
		if not hint.is_empty() and not titles.has(hint):
			bb += _sub_line(hint) + "\n"
		if int(d.get("related_pos", -1)) >= 0:
			bb += "[color=#%s]└─ [/color][url=nav:%d,%d][color=#%s]%s[/color][/url]\n" % [
				col_sub.to_html(false),
				d.related_pos,
				d.related_len,
				col_sub.to_html(false),
				_esc(d.related_message),
			]
		for j in actions.size():
			bb += "%s [url=act:%d:%d][color=#%s]Fix it[/color][/url]\n" % [
				_sub_line(titles[j]),
				i,
				j,
				col_hint.to_html(false),
			]
		bb += "\n"

	if _diags.size() > MAX_SHOWN:
		bb += "[color=#%s]+ %d more[/color]\n" % [col_sub.to_html(false), _diags.size() - MAX_SHOWN]

	label.text = bb.strip_edges(false, true)
	_update_height()


func _sub_line(text: String) -> String:
	return "[color=#%s]└─ %s[/color]" % [col_sub.to_html(false), text]


func _esc(value: Variant) -> String:
	return str(value).replace("[", "[lb]")


func _on_meta_clicked(meta: Variant) -> void:
	var s := str(meta)
	var sep := s.find(":")
	if sep == -1:
		return
	var kind := s.substr(0, sep)
	var payload := s.substr(sep + 1)
	match kind:
		"nav":
			_handle_nav(payload)
		"act":
			_handle_act(payload)


func _handle_nav(payload: String) -> void:
	var parts := payload.split(",")
	if parts.size() != 2:
		return
	var pos := int(parts[0])
	var len := int(parts[1])
	if pos == -1 or len == -1:
		return
	item_pressed.emit(pos, len)


func _handle_act(payload: String) -> void:
	var parts := payload.split(":") # "diag_index:action_index"
	if parts.size() != 2:
		return
	var di := int(parts[0])
	if di < 0 or di >= _diags.size():
		return
	action_requested.emit(_diags[di], int(parts[1]))


func _apply(expanded: bool) -> void:
	_expanded = expanded
	modulate.a = 1.0 if expanded else 0.0
	custom_minimum_size.y = expanded_height if expanded else 0.0
