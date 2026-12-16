@tool
extends "../../../ui_base_class/error_comp_base.gd"

signal expanded_changed(expanded: bool)

## What a clicked meta asks for. A meta is { "action": Action, <action name>: data }.
enum Action {
	NAVIGATE,
	FIX,
}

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

@export_group("Height")
## Smallest and largest open height, in lines of the console font.
@export var min_height_in_lines := 4.25:
	set(v):
		min_height_in_lines = v
		_queue_height_update()
@export var max_height_in_lines := 8.65:
	set(v):
		max_height_in_lines = v
		_queue_height_update()

const COLOR_ROLES := {
	"error": "danger",
	"warn": "warning",
	"hint": "info",
	"text": "text",
	"sub": "text_dim",
}

var _colors := { } # key of COLOR_ROLES -> Color, resolved from the theme

var expanded_height := 0.0:
	set(h):
		if is_equal_approx(h, expanded_height):
			return
		expanded_height = h
		if _expanded:
			_tween_height()

var _diags: Array = []
var _has_line := false
var _height_queued := false

var _pending_expanded := false
var _expanded := false
var _tween: Tween

@onready var margin := $MarginContainer


func _enter_tree() -> void:
	_refresh_colors()
	var ml := _DCKitNS.UI.mobile_layout
	if not ml.get_scales().font_changed.is_connected(_on_font_changed):
		ml.get_scales().font_changed.connect(_on_font_changed)


func _ready() -> void:
	clip_contents = true
	_refresh_colors()

	label.bbcode_enabled = true
	label.meta_clicked.connect(_on_meta_clicked)
	label.resized.connect(_queue_height_update)
	_on_font_changed()

	size_flags_vertical = SIZE_SHRINK_BEGIN
	modulate.a = 0.0
	custom_minimum_size.y = 0.0
	_apply(_pending_expanded)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		if _refresh_colors():
			_rebuild_text()


## Returns true if any colour differs from what the text was last drawn with.
func _refresh_colors() -> bool:
	var changed := false
	for key in COLOR_ROLES:
		var c := get_theme_color(COLOR_ROLES[key], "DCKit")
		if _colors.get(key) != c:
			_colors[key] = c
			changed = true
	return changed


func _exit_tree() -> void:
	var ml := _DCKitNS.UI.mobile_layout
	if ml.get_scales().font_changed.is_connected(_on_font_changed):
		ml.get_scales().font_changed.disconnect(_on_font_changed)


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


func _has_action_title(actions: Array, title: String) -> bool:
	return actions.any(
		func(a):
			return a.get("title", "") == title,
	)


func _on_font_changed(_v: float = 0.0) -> void:
	_queue_height_update()


## At most one height update per frame, so a burst of resizes starts one tween, not many.
func _queue_height_update() -> void:
	if _height_queued:
		return
	_height_queued = true
	_update_height.call_deferred()


func _update_height() -> void:
	_height_queued = false
	if label == null or margin == null:
		return
	var em: float = _DCKitNS.UI.mobile_layout.get_scales().em_font(1)
	var pad: int = margin.get_theme_constant("margin_top") + margin.get_theme_constant(
		"margin_bottom"
	)
	expanded_height = clampf(
		label.get_content_height() + pad,
		min_height_in_lines * em,
		max_height_in_lines * em,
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

	label.clear()
	_has_line = false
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
				glyph_col = _colors.error
			diag.Severity.WARNING:
				glyph_col = _colors.warn
			_:
				glyph_col = _colors.hint

		if i > 0:
			label.add_text("\n") # blank line between diagnostics
		_nl()
		_add(glyph, glyph_col, null, true)
		label.add_text(" ")
		_add(
			d.get("message", ""),
			_colors.text,
			_nav_meta(d.get("position", -1), d.get("length", -1)),
		)

		var actions: Array = d.get("actions", [])
		var hint: String = d.get("hint", "")

		if not hint.is_empty() and not _has_action_title(actions, hint):
			_nl()
			_add("└─ " + hint, _colors.sub)
		if int(d.get("related_pos", -1)) >= 0:
			_nl()
			_add("└─ ", _colors.sub)
			_add(d.related_message, _colors.sub, _nav_meta(d.related_pos, d.related_len))
		for j in actions.size():
			_nl()
			_add("└─ " + str(actions[j].get("title", "")), _colors.sub)
			label.add_text(" ")
			_add("Fix it", _colors.hint, { "action": Action.FIX, "fix": Vector2i(i, j) })

	if _diags.size() > MAX_SHOWN:
		label.add_text("\n")
		_nl()
		_add("+ %d more" % (_diags.size() - MAX_SHOWN), _colors.sub)
	_update_height() # now, not deferred: transition() reads the height next


## Starts a new line (never leaves a trailing one, so the content height stays exact).
func _nl() -> void:
	if _has_line:
		label.add_text("\n")
	_has_line = true


## Appends literal text (no BBCode parsing, so nothing to escape) with optional meta and bold.
func _add(text: Variant, col: Color, meta: Variant = null, bold := false) -> void:
	if meta != null:
		label.push_meta(meta)
	label.push_color(col)
	if bold:
		label.push_bold()
	label.add_text(str(text))
	if bold:
		label.pop()
	label.pop()
	if meta != null:
		label.pop()


## Meta is passed to the label as a Variant, so it arrives in meta_clicked untouched
## (no string formatting or parsing). Returns null (no link) for an invalid range.
func _nav_meta(pos: Variant, length: Variant) -> Variant:
	if int(pos) < 0 or int(length) < 0:
		return null
	return { "action": Action.NAVIGATE, "navigate": Vector2i(int(pos), int(length)) }


func _on_meta_clicked(meta: Variant) -> void:
	if typeof(meta) != TYPE_DICTIONARY:
		return
	match meta.get("action", -1):
		Action.NAVIGATE:
			var n: Vector2i = meta.navigate
			item_pressed.emit(n.x, n.y)
		Action.FIX:
			var f: Vector2i = meta.fix # (diagnostic index, action index)
			if f.x >= 0 and f.x < _diags.size():
				action_requested.emit(_diags[f.x], f.y)


func _apply(expanded: bool) -> void:
	_expanded = expanded
	modulate.a = 1.0 if expanded else 0.0
	custom_minimum_size.y = expanded_height if expanded else 0.0
