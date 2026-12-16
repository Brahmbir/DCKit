@tool
extends "../ui_base_class/console_base.gd"

const Palette := preload("../utills/console_palette.gd")
const ThemeBinding := preload("../utills/theme_binding.gd")

@export var background: ColorRect

# Never null: an unset or unusable config falls back to the default look.
var _config := DCConsoleConfig.new()
var _roles := { } # last palette applied; an identical rebuild is skipped
var _font_applied: Font = null
var _palette_queued := false


#region Lifecycle
func _enter_tree() -> void:
	for sig in _scale_signals():
		_link(sig, _on_scale_changed)
	_link(resized, _on_resize)
	_on_resize()


func _exit_tree() -> void:
	for sig in _scale_signals():
		if sig.is_connected(_on_scale_changed):
			sig.disconnect(_on_scale_changed)


func _ready() -> void:
	_rebuild_theme() # synchronous: the palette is applied to the copy, never to the shared default theme

	if header_component:
		_link(header_component.ui_close_requested, ui_close_requested.emit)

	if not _require(input_component, "input_component", "_ready"):
		return

	if error_component:
		var input_node: TextEdit = input_component.get_input_node()
		error_component.item_pressed.connect(
			func(pos, _length):
				input_node.grab_focus.call_deferred()
				input_node.set_caret_column(pos),
		)
#endregion


#region Public API
func set_title_bar_visibility(visibility: bool) -> void:
	if header_component:
		header_component.set_title_bar_visibility(visibility)


## Watches the given config itself. null (or a resource of another type) means the default look.
func bind_config(cfg: Resource) -> void:
	if _config.changed.is_connected(_queue_palette):
		_config.changed.disconnect(_queue_palette)
	_config = cfg as DCConsoleConfig
	if _config == null:
		if cfg != null:
			_DCKitNS.warn(
				"SimpleConsole.bind_config()",
				"'%s' is not a DCConsoleConfig; using defaults." % cfg,
			)
		_config = DCConsoleConfig.new()
	_config.changed.connect(_queue_palette)
	_roles = { } # force the next apply
	_queue_palette()


func grab_focus_on_input() -> void:
	var node := _get_input_node("grab_focus_on_input")
	if node:
		node.grab_focus()


func release_focus_on_input() -> void:
	var node := _get_input_node("release_focus_on_input")
	if node:
		node.release_focus()


func connect_cmd_history(history: _DCKitNS.UI.CommandHistory) -> void:
	if _require(input_component, "input_component", "connect_cmd_history"):
		input_component.connect_history_obj(history)


func connect_executor(executor: _DCKitNS.Executor.Executor) -> void:
	if _require(input_component, "input_component", "connect_executor"):
		input_component.connect_executor(executor)


func connect_tracer(tracer: _DCKitNS.Core.Tracer) -> void:
	if _require(log_component, "log_component", "connect_tracer"):
		log_component.connect_logger(tracer)


func connect_feedback_controller(controller: _DCKitNS.UI.InputFeedbackController) -> void:
	var caller := "connect_feedback_controller"
	if not (
		_require(input_component, "input_component", caller)
		and _require(controller, "controller", caller)
	):
		return

	_set_panel_active(info_component, controller.signature_help_enabled)
	_set_panel_active(error_component, controller.diagnostics_enabled)

	if error_component:
		_link(controller.diagnostics_view.diagnostics_changed, error_component.show_diagnostic)
		_link(error_component.action_requested, _apply_fix.bind(controller))

	if info_component:
		var sig := controller.signature_help_view
		_link(sig.definition_changed, info_component.show_info)
		_link(sig.active_changed, info_component.set_active)
		_link(sig.focus_changed, info_component.set_focus)

	input_component.connect_autocomplete_obj(controller.completion_provider)
	_link(input_component.cmd_text_changed, controller.handle_text_changed)
	_link(input_component.cmd_caret_location_changed, controller.handle_cursor_moved)

	var highlighter := input_component.get_input_node().syntax_highlighter as _DCKitNS \
			.UI \
			.HighlighterBase
	if highlighter:
		_link(controller.analysis_changed, highlighter.set_analysis)

	controller.handle_text_changed("", 0)
#endregion


#region Helpers
func _scale_signals() -> Array[Signal]:
	var s := _DCKitNS.UI.mobile_layout.get_scales()
	return [s.font_changed, s.log_font_changed, s.space_changed]


func _link(sig: Signal, fn: Callable) -> void:
	if not sig.is_connected(fn):
		sig.connect(fn)


func _require(obj: Object, what: String, caller: String) -> bool:
	if obj == null:
		_DCKitNS.error("SimpleConsole.%s()" % caller, "%s must be assigned." % what)
		return false
	return true


func _get_input_node(caller: String) -> Control:
	if not _require(input_component, "input_component", caller):
		return null
	return input_component.get_input_node()


# A switched-off panel is hidden and stops processing, shortcuts included
# (the info panel listens to _shortcut_input).
func _set_panel_active(panel: Control, active: bool) -> void:
	if panel == null:
		return
	panel.visible = active
	panel.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


# Applies one quick fix as a single undo step. Stale fixes (text changed since analysis) are ignored.
func _apply_fix(diag, fix_index: int, controller) -> void:
	var te: TextEdit = input_component.get_input_node()
	if fix_index < 0 or fix_index >= diag.fixes.size() or not controller.is_current(te.text):
		return
	var edits: Array = diag.fixes[fix_index].edits.duplicate()
	edits.sort_custom(
		func(a, b):
			return a.start > b.start,
	) # back to front keeps offsets valid
	te.begin_complex_operation()
	for e in edits:
		if e.end > e.start:
			te.remove_text(0, e.start, 0, e.end)
		if not e.text.is_empty():
			te.insert_text(e.text, 0, e.start)
	te.end_complex_operation()
	var first = edits.back()
	te.set_caret_column(first.start + first.text.length())
	te.grab_focus()


func _on_resize() -> void:
	_DCKitNS.UI.mobile_layout.set_screen_width(size.x)


func _on_scale_changed(_v) -> void:
	_queue_theme_rebuild()
#endregion


#region Theme
# Colours, font family and background. Never rescales; at most one run per frame.
func _queue_palette() -> void:
	if _palette_queued:
		return
	_palette_queued = true
	_flush_palette.call_deferred()


func _flush_palette() -> void:
	_palette_queued = false
	# Still on the shared default: the full rebuild that is queued will apply the palette.
	if theme == null or theme == default_theme:
		return
	var roles := Palette.build(_config)
	if roles == _roles and _config.font == _font_applied:
		return
	var t: Theme = theme.duplicate() # detached: one propagation when it is swapped in
	_style_theme(t, roles)
	set_theme(t)


# Applies the palette to a theme that is not in use yet.
func _style_theme(t: Theme, roles: Dictionary) -> void:
	ThemeBinding.apply(t, roles)
	t.default_font = _config.font if _config.font else default_theme.default_font
	if background:
		background.color = roles.get("backdrop", Color(0.5, 0.5, 0.5, 1.0))
	_roles = roles
	_font_applied = _config.font


# Builds a scaled copy of default_theme with the palette already on it, then swaps it in once.
func _default_theme_changed() -> void:
	var s := _DCKitNS.UI.mobile_layout.get_scales()
	var t: Theme = default_theme.duplicate()
	_scale_fonts(t, s)
	_scale_controls(t, s)
	_scale_spacing(t, s)
	_scale_scrollbar(t, s)
	_style_theme(t, Palette.build(_config))
	set_theme(t)


func _scale_fonts(t: Theme, s: _DCKitNS.UI.MobileLayout.Scales) -> void:
	t.default_font_size = s.em_font(1)
	t.set_font_size("font_size", "Header_Label", s.em_font(0.8))
	_set_font_sizes(t, "Logger_RichTextLabel", s.em_log_font(1))
	_set_font_sizes(t, "RichTextLabel", s.em_font(0.75))
	t.set_font_size("font_separator_size", "PopupMenu", s.em_font(0.95))
	t.set_font_size("font_size", "PopupMenu", s.em_font(1))


func _scale_controls(t: Theme, s: _DCKitNS.UI.MobileLayout.Scales) -> void:
	t.set_constant("caret_width", "TextEdit", s.em_font(0.5))
	t.set_constant("icon_max_width", "Button", s.em_font(0.9))
	t.set_constant("icon_max_width", "PopupMenu", s.em_font(0.95))
	t.set_constant("resize_margin", "PopupMenu", s.em_font(5))


func _scale_spacing(t: Theme, s: _DCKitNS.UI.MobileLayout.Scales) -> void:
	for side in ["margin_bottom", "margin_left", "margin_right", "margin_top"]:
		t.set_constant(side, "MarginContainer", s.em_space(1))
	t.set_constant("margin_top", "Info_MarginContainer", s.em_space(0.5))
	t.set_constant("margin_top", "CMD_MarginContainer", s.em_space(0.5))
	t.set_constant("margin_right", "LoggerComponentPanel_Margin", s.em_space(0.5))

	t.set_constant("separation", "HBoxContainer", s.em_space(0.9))
	t.set_constant("separation", "VBoxContainer", s.em_space(0.9))
	t.set_constant("separation", "HBoxContainer_LineEdit", s.em_font(0.5))

	t.set_constant("h_separation", "ItemList", s.em_space(1))
	t.set_constant("v_separation", "ItemList", s.em_space(1))
	t.set_constant("scrollbar_v_separation", "ItemList", 0)
	t.set_constant("h_separation", "PopupMenu", s.em_space(1))
	t.set_constant("v_separation", "PopupMenu", s.em_space(1))


func _scale_scrollbar(t: Theme, s) -> void:
	var scroll := t.get_stylebox("scroll", "VScrollBar").duplicate()
	scroll.content_margin_left = s.em_space(0.275)
	scroll.content_margin_right = s.em_space(0.275)
	t.set_stylebox("scroll", "VScrollBar", scroll)


func _set_font_sizes(t: Theme, type: String, value: int) -> void:
	for item in t.get_font_size_list(type):
		t.set_font_size(item, type, value)
#endregion
