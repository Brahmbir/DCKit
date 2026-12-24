extends "../../../ui_base_class/input_comp_base.gd"

const DIVIDER_TEXT := " :~$"
const _DEBOUNCE_SEC := 0.1

const _TextEditInterface := preload("./text_edit_interface.gd")
const _AutoCompleteBase := preload("./auto_suggestion/auto_complete_base.gd")
const _ExecuteBase := preload("./execute_btn/base.gd")

@export var label_prefix: String

@export_group("nodes")
@export var button: PanelContainer # has signal `pressed`
@export var text_edit: TextEdit
@export var auto_complete_comp: Control
@export var prompt_label: Label

var executor_ref: WeakRef = weakref(null)

var _state := _DCKitNS.UI.State.EXECUTE
var _last_submit := 0.0

#region Lifecycle
const CmdSyntaxHighlighter = preload("../../../utills/cmd_syntax_highlighter.gd")


func _enter_tree() -> void:
	for pair in _bindings():
		if pair[0] and not pair[0].is_connected(pair[1]):
			pair[0].connect(pair[1])


func _ready() -> void:
	set_state(_DCKitNS.UI.State.EXECUTE, true)
	if _suggestions() and _edit():
		_edit().syntax_highlighter = CmdSyntaxHighlighter.new()
		_edit().set_auto_complete_ref(_suggestions())
	_on_mobile_changed(_DCKitNS.UI.mobile_layout.mobile) # catch up if spawned late


func _exit_tree() -> void:
	for pair in _bindings():
		if pair[0] and pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])


# [signal, handler] pairs that live exactly as long as this node is in the tree.
func _bindings() -> Array:
	var edit := _edit()
	var pairs: Array = [
		[_DCKitNS.UI.mobile_layout.changed, _on_mobile_changed],
		[button.pressed if is_instance_valid(button) else null, _on_button_pressed],
		[_suggestions().item_accepted if _suggestions() else null, _on_completion_accepted],
	]
	if edit:
		pairs.append_array(
			[
				[edit.text_submitted, _on_submit],
				[edit.text_set, _on_text_edit_changed],
				[edit.text_changed, _on_text_edit_changed],
				[edit.caret_changed, _on_caret_changed],
				[edit.focus_entered, _on_focus_entered],
				[edit.focus_exited, _on_focus_exited],
			]
		)
	return pairs
#endregion


#region Public API
func set_state(s: _DCKitNS.UI.State, focus := false) -> void:
	_state = s
	if is_instance_valid(text_edit):
		text_edit.editable = (s == _DCKitNS.UI.State.EXECUTE)
	var exe_btn := button as _ExecuteBase
	if exe_btn:
		exe_btn.set_state(_state, focus)


func get_input_node() -> TextEdit:
	return text_edit


func connect_history_obj(hist_obj: _DCKitNS.UI.CommandHistory) -> void:
	var edit := _edit()
	if edit and hist_obj:
		edit.set_history_obj(hist_obj)


func connect_autocomplete_obj(autocomplete_obj: _DCKitNS.Core.AutoComplete) -> void:
	var suggestions := _suggestions()
	if suggestions == null:
		_DCKitNS.error(
			"InputComponentPanel.connect_autocomplete_obj()",
			"auto_complete_comp is missing or has the wrong type",
		)
		return
	suggestions.setup(autocomplete_obj)


func connect_executor(executor) -> void:
	_disconnect_executor()
	if executor == null:
		return
	executor_ref = weakref(executor)
	executor.state_changed.connect(_on_executor_state_changed)
	_on_executor_state_changed() # sync right away, so hooking in mid-run is correct
#endregion


#region Helpers
func _edit() -> _TextEditInterface:
	return text_edit as _TextEditInterface


func _suggestions() -> _AutoCompleteBase:
	return auto_complete_comp as _AutoCompleteBase


func _disconnect_executor() -> void:
	var old = executor_ref.get_ref()
	if old and old.state_changed.is_connected(_on_executor_state_changed):
		old.state_changed.disconnect(_on_executor_state_changed)
	executor_ref = weakref(null)
#endregion


#region Handlers
func _on_mobile_changed(is_mobile: bool) -> void:
	prompt_label.text = DIVIDER_TEXT if is_mobile else label_prefix + DIVIDER_TEXT


func _on_text_edit_changed() -> void:
	cmd_text_changed.emit(text_edit.text, text_edit.get_caret_column())


func _on_caret_changed() -> void:
	var suggestions := _suggestions()
	if suggestions:
		suggestions.move_to_caret(text_edit.global_position.x + text_edit.get_caret_draw_pos().x)
	cmd_caret_location_changed.emit(text_edit.get_caret_column())


func _on_completion_accepted(start: int, label: String, end := -1, caret := -1) -> void:
	var to := maxi(text_edit.get_caret_column(), end)
	if start < to:
		text_edit.remove_text(0, start, 0, to)
	text_edit.set_caret_column(start)
	text_edit.insert_text_at_caret(label)
	if caret >= 0:
		text_edit.set_caret_column(start + caret)


func _on_focus_entered() -> void:
	focus_changed.emit(true)


func _on_focus_exited() -> void:
	focus_changed.emit(false)
	var suggestions := _suggestions()
	if suggestions and suggestions.is_open():
		suggestions.hide_popup()


func _on_submit(raw: String) -> void:
	if _state == _DCKitNS.UI.State.ABORT:
		return
	var now := Time.get_unix_time_from_system()
	if now - _last_submit < _DEBOUNCE_SEC:
		return
	var text := raw.strip_edges()
	if text.is_empty():
		return

	var executor := executor_ref.get_ref() as _DCKitNS.Executor.Executor
	if executor == null or executor.is_running():
		return # the text stays in the box
	_last_submit = now
	text_edit.accept(text)
	executor.run(text)
	command_submitted.emit(text)


func _on_button_pressed() -> void:
	if _state != _DCKitNS.UI.State.ABORT:
		_edit().submit()
		return
	var executor := executor_ref.get_ref() as _DCKitNS.Executor.Executor
	if executor and executor.is_running():
		executor.abort()
		abort_requested.emit()


func _on_executor_state_changed(_s = null) -> void:
	var ex = executor_ref.get_ref()
	set_state(_DCKitNS.UI.State.ABORT if ex and ex.is_running() else _DCKitNS.UI.State.EXECUTE)
#endregion
