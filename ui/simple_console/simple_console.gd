@tool
extends "../ui_base_class/console_base.gd"

const Palette := preload("../utills/console_palette.gd")
const ThemeBinding := preload("../utills/theme_binding.gd")

@export var LOGGER_COLOR_MAP := {
	"OK": Color("4EC9B0"),
	"FAIL": Color("F28B82"),
	"WARN": Color("FFD166"),
	"ERROR": Color("FF6B6B"),
	"INFO": Color("89B4FA"),
	"CMD": Color("89DCEB"),
	"HELP": Color("858aa0"),
	"SYS": Color("858aa0"),
	"muted": Color("858aa0"),
	"plain": Color("CDD6F4"),
}
@export var color_rect: ColorRect


func _enter_tree() -> void:
	var s := _DCKitNS.UI.mobile_layout.get_scales()
	s.font_changed.connect(_on_scale_changed)
	s.log_font_changed.connect(_on_scale_changed)
	s.space_changed.connect(_on_scale_changed)

	if header_component:
		header_component.ui_close_requested.connect(ui_close_requested.emit)
	resized.connect(_on_resize)
	_on_resize()


func _ready() -> void:
	_queue_theme_rebuild()

	if not input_component:
		_DCKitNS.error("SimpleConsole.connect_executor()", "input_component must be assigned.")
		return

	if info_component:
		info_component.shortcut_context = input_component
		pass

	if error_component:
		var input_node: TextEdit = input_component.get_input_node()
		error_component.item_pressed.connect(
			func(pos, _length):
				input_node.grab_focus.call_deferred()
				input_node.set_caret_column(pos),
		)
		pass


func _exit_tree() -> void:
	var s := _DCKitNS.UI.mobile_layout.get_scales()
	s.font_changed.disconnect(_on_scale_changed)
	s.log_font_changed.disconnect(_on_scale_changed)
	s.space_changed.disconnect(_on_scale_changed)

	if resized.is_connected(_on_resize):
		resized.disconnect(_on_resize)
	if header_component:
		header_component.ui_close_requested.disconnect(ui_close_requested.emit)


func set_title_bar_visibility(visibility: bool):
	if header_component:
		header_component.set_title_bar_visibility(visibility)


func set_bg_color(color: Color):
	if color_rect:
		color_rect.color = color


func create_config() -> DCConsoleConfig:
	return DCConsoleConfig.new()


var _base_font: Font
var _base_font_cached := false


func apply_config(cfg: DCConsoleConfig) -> void:
	var p := Palette.build(cfg)
	if theme:
		if not _base_font_cached:
			_base_font = theme.default_font
			_base_font_cached = true
		ThemeBinding.apply(theme, p)
		theme.default_font = cfg.font_family if cfg.font_family else _base_font
	set_bg_color(p.panel)
	#input_component.apply_palette(p)


func grab_focus_on_input():
	var node := _get_input_node("grab_focus_on_input")
	if node:
		node.grab_focus()


func release_focus_on_input():
	var node := _get_input_node("release_focus_on_input")
	if node:
		node.release_focus()


func connect_cmd_history(history: _DCKitNS.UI.CommandHistory):
	if not input_component:
		_DCKitNS.error("SimpleConsole.connect_executor()", "input_component must be assigned.")
		return
	input_component.connect_history_obj(history)


func connect_executor(executor: _DCKitNS.Executor.Executor):
	if not input_component:
		_DCKitNS.error("SimpleConsole.connect_executor()", "input_component must be assigned.")
		return

	input_component.connect_executor(executor)


func connect_tracer(tracer: _DCKitNS.Core.Tracer):
	if not log_component:
		_DCKitNS.error("SimpleConsole.connect_executor()", "log_component must be assigned.")
		return

	log_component.connect_logger(tracer)
	log_component.set_colour_map(LOGGER_COLOR_MAP)


func connect_feedback_controller(controller: _DCKitNS.UI.InputFeedbackController):
	if not input_component:
		_DCKitNS.error(
			"SimpleConsole.connect_feedback_controller()",
			"input_component must be assigned.",
		)
		return

	if not controller:
		_DCKitNS.error(
			"SimpleConsole.connect_feedback_controller()",
			"variable `controller` is null.",
		)
		return

	_set_panel_active(info_component, controller.signature_help_enabled)
	_set_panel_active(error_component, controller.diagnostics_enabled)

	_link(controller.diagnostics_view.diagnostics_changed, _on_diagnostics_changed)

	_link(controller.signature_help_view.definition_changed, _on_definition_changed)
	_link(controller.signature_help_view.active_changed, _on_active_changed)
	_link(controller.signature_help_view.focus_changed, _on_focus_changed)

	input_component.connect_autocomplete_obj(controller.completion_provider)

	input_component.cmd_text_changed.connect(controller.handle_text_changed)
	input_component.cmd_caret_location_changed.connect(controller.handle_cursor_moved)

	var highlighter: HighlighterBase = input_component.get_input_node().syntax_highlighter as HighlighterBase
	if highlighter != null:
		_link(controller.analysis_changed, highlighter.set_analysis)

	if error_component:
		_link(error_component.action_requested, _apply_fix.bind(controller))

	controller.handle_text_changed("", 0)


func _link(sig: Signal, fn: Callable) -> void:
	if not sig.is_connected(fn):
		sig.connect(fn)


# Applies one quick fix to the input as a single undo step. Stale fixes (text changed since the
# analysis) are ignored.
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


# A switched-off panel is hidden and stops processing, shortcuts included
# (the info panel listens to _shortcut_input).
func _set_panel_active(panel: Control, active: bool) -> void:
	if panel == null:
		return
	panel.visible = active
	panel.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


func _on_resize():
	_DCKitNS.UI.mobile_layout.set_screen_width(size.x)


func _on_definition_changed(info: _DCKitNS.UI.Signature.SignatureInfo) -> void:
	if not info_component:
		_DCKitNS.error(
			"SimpleConsole.connect_feedback_controller()",
			"info_component must be assigned.",
		)
		return
	info_component.show_info(info)


func _on_focus_changed(spec: _DCKitNS.UI.Signature.SpecInfo, label: String) -> void:
	if info_component:
		info_component.set_focus(spec, label)


func _on_active_changed(index: int) -> void:
	if not info_component:
		_DCKitNS.error(
			"SimpleConsole.connect_feedback_controller()",
			"info_component must be assigned.",
		)
		return
	info_component.set_active(index)


func _on_scale_changed(_v) -> void:
	_queue_theme_rebuild()


func _on_diagnostics_changed(diagnostics):
	if not error_component:
		_DCKitNS.error(
			"SimpleConsole.connect_feedback_controller()",
			"error_component must be assigned.",
		)
		return
	error_component.show_diagnostic(diagnostics)


func _get_input_node(caller: String) -> Control:
	if not input_component:
		_DCKitNS.error("SimpleConsole.%s()" % caller, "input_component is not assigned.")
		return null
	var node: Control = input_component.get_input_node()
	if not node:
		_DCKitNS.error("SimpleConsole.%s()" % caller, "input_component returned no input node.")
	return node


#region UI Response
func _default_theme_changed():
	var new_theme: Theme = default_theme.duplicate()

	var scales = _DCKitNS.UI.mobile_layout.get_scales()

	new_theme.default_font_size = scales.em_font(1)

	new_theme.set_font_size("font_size", "Header_Label", scales.em_font(0.8))
	for property in new_theme.get_font_size_list("Looger_RichTextLabel"):
		new_theme.set_font_size(property, "Looger_RichTextLabel", scales.em_log_font(1))

	for property in new_theme.get_font_size_list("RichTextLabel"):
		new_theme.set_font_size(property, "RichTextLabel", scales.em_font(.75))

	new_theme.set_constant("caret_width", "TextEdit", scales.em_font(0.5))

	new_theme.set_font_size("font_separator_size", "PopupMenu", scales.em_font(0.95))
	new_theme.set_font_size("font_size", "PopupMenu", scales.em_font(0.825))
	new_theme.set_constant("icon_max_width", "PopupMenu", scales.em_font(0.95))
	new_theme.set_constant("resize_margin", "PopupMenu", scales.em_font(5))

	new_theme.set_constant("icon_max_width", "Button", scales.em_font(0.9))

	for property in ["margin_bottom", "margin_left", "margin_right", "margin_top"]:
		new_theme.set_constant(property, "MarginContainer", scales.em_space(1))

	new_theme.set_constant("margin_top", "Info_MarginContainer", scales.em_space(0.5))
	new_theme.set_constant("margin_top", "CMD_MarginContainer", scales.em_space(0.5))

	new_theme.set_constant("separation", "HBoxContainer", scales.em_space(.9))
	new_theme.set_constant("separation", "VBoxContainer", scales.em_space(.9))

	new_theme.set_constant("h_separation", "ItemList", scales.em_space(1))
	new_theme.set_constant("v_separation", "ItemList", scales.em_space(1))
	new_theme.set_constant("scrollbar_v_separation", "ItemList", scales.em_space(0))

	new_theme.set_constant("separation", "HBoxContainer_LineEdit", scales.em_font(.5))

	var new_scroll_VScrollBar := new_theme.get_stylebox("scroll", "VScrollBar").duplicate()
	for property in ["content_margin_left", "content_margin_right"]:
		new_scroll_VScrollBar.set(property, scales.em_space(.275))
	new_theme.set_stylebox("scroll", "VScrollBar", new_scroll_VScrollBar)
	new_theme.set_constant("margin_right", "LoggerComponentPanel_Margin", scales.em_space(.5))

	set_theme(new_theme)
#endregion
