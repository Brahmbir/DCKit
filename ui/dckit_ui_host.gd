extends "./dckit_host_interface.gd"

const DEFAULT_CONSOLE_SCENE: PackedScene = preload("./simple_console/SimpleConsole.tscn")

@export var config: DCUIConfig:
	get:
		return _config
	set(v):
		if v == null or v == _config:
			return
		_config.changed.disconnect(_sync_config)
		_config = v
		_config.changed.connect(_sync_config)
		_sync_config()
@export var console_scene: PackedScene = DEFAULT_CONSOLE_SCENE


# State the host owns, so it outlives any one console.
var cmd_history_obj: _DCKitNS.UI.CommandHistory = _DCKitNS.UI.CommandHistory.new()

var _console: _DCKitNS.UI.ConsoleBase = null
var _open := true # independent of mode: whichever host is active follows this
var _ratio_pending := false # default ratio still owed (it couldn't be measured while closed)
var _ratio_serial := 0 # bumped on every layout request; stale awaits bail out

var _seen_ratio := Vector2(-1, -1) # last values applied; -1 forces the first run
var _seen_min_ratio := Vector2(-1, -1)

var _connection_request_callback: Callable

var _config := DCUIConfig.new()
var _applied_mode: DCUIConfig.ConsoleMode # what is on screen now, not what was asked for
var _bound_console_config: Resource = null
var _applied_edge: DCUIConfig.WindowEdge

@onready var split: SplitContainer = $CanvasLayer/SplitContainer
@onready var window: Window = $Window
@onready var container_for_window: MarginContainer = $Window/MarginContainer
@onready var canvas_layer: CanvasLayer = $CanvasLayer


func _init() -> void:
	_init_config()


func _ready() -> void:
	window.close_requested.connect(hide_console)
	split.resized.connect(_update_min_size)
	_DCKitNS.UI.mobile_layout.manual_changed.connect(_on_mobile_manual_changed)
	_on_mobile_manual_changed(_DCKitNS.UI.mobile_layout.manual)
	_sync_config() # single place that applies settings to the scene

	var new_console := _instantiate_console(console_scene)
	if new_console == null and console_scene != DEFAULT_CONSOLE_SCENE:
		console_scene = DEFAULT_CONSOLE_SCENE
		new_console = _instantiate_console(console_scene)
	if new_console:
		_install_console(new_console)


#region config
func get_config() -> DCUIConfig:
	return _config


func _init_config() -> void:
	var s := _DCKitNS.UI.mobile_layout.get_scales()
	_config.canvas_layer = _DCKitSetting.get_default_canvas_layer()
	_config.edge = _DCKitSetting.get_window_edge()
	_config.mode = _DCKitSetting.get_console_mode()
	_config.font_scale = s.font
	_config.space_scale = s.space
	_config.log_font_scale = s.log_font
	s.font_changed.connect(
		func(v):
			_config.font_scale = v,
	)
	s.space_changed.connect(
		func(v):
			_config.space_scale = v,
	)
	s.log_font_changed.connect(
		func(v):
			_config.log_font_scale = v,
	)
	_config.changed.connect(_sync_config)


func _sync_config() -> void:
	if not is_node_ready():
		return
	_bind_console_config()

	if canvas_layer.layer != _config.canvas_layer:
		canvas_layer.layer = _config.canvas_layer

	# set_manual / set_font / set_space / set_log_font already ignore equal values.
	_DCKitNS.UI.mobile_layout.set_manual(_config.is_mobile)
	var s := _DCKitNS.UI.mobile_layout.get_scales()
	s.set_font(_config.font_scale)
	s.set_space(_config.space_scale)
	s.set_log_font(_config.log_font_scale)

	# Both already return early when the value is unchanged. A mode or edge change
	# goes through _apply_placement, which re-lays the split out by itself.
	var placement_changed := _config.mode != _applied_mode or _config.edge != _applied_edge
	_apply_mode(_config.mode)
	_apply_edge(_config.edge)

	if _config.min_split_ratio != _seen_min_ratio:
		_seen_min_ratio = _config.min_split_ratio
		_update_min_size()

	# Only a ratio change re-lays the split out here. A colour edit no longer hides
	# the split for two frames, and a ratio the user dragged is left alone.
	if _config.default_split_ratio != _seen_ratio:
		_seen_ratio = _config.default_split_ratio
		if not placement_changed and _applied_mode == DCUIConfig.ConsoleMode.DOCK and _console:
			_apply_default_ratio()


func _on_mobile_manual_changed(is_mobile: bool) -> void:
	_config.is_mobile = is_mobile
	split.touch_dragger_enabled = is_mobile
#endregion


#region console ownership
## Replaces the console. Returns false and keeps the current one if the scene is invalid.
func set_console_scene(scene: PackedScene) -> bool:
	if scene == null or not scene.can_instantiate():
		_DCKitNS.error("DckitUiHost.set_console_scene()", "invalid or null console scene.")
		return false
	if not is_node_ready():
		console_scene = scene # stored; _ready builds it
		return true
	var new_console := _instantiate_console(scene)
	if new_console == null:
		return false
	console_scene = scene
	_install_console(new_console)
	return true


func reset_console_scene() -> bool:
	return set_console_scene(DEFAULT_CONSOLE_SCENE)


func get_console_node() -> _DCKitNS.UI.ConsoleBase:
	return _console
#endregion


#region placement API
func set_mode(m: DCUIConfig.ConsoleMode) -> void:
	_config.mode = m


func set_edge(e: DCUIConfig.WindowEdge) -> void:
	_config.edge = e


func toggle_mode() -> void:
	_config.mode = (
		DCUIConfig.ConsoleMode.WINDOW
		if _config.mode == DCUIConfig.ConsoleMode.DOCK
		else DCUIConfig.ConsoleMode.DOCK
	)
#endregion


#region visibility API
func show_console() -> void:
	_set_open(true)


func hide_console() -> void:
	_set_open(false)


func toggle_console() -> void:
	_set_open(not _open)


func is_console_open() -> bool:
	return _open


# For a backend that connects after the console already exists.
func request_connections() -> void:
	_update_connections()
#endregion


func set_connection_request_callback(callback: Callable) -> void:
	if callback.is_valid():
		_connection_request_callback = callback


#region console
func _instantiate_console(scene: PackedScene) -> _DCKitNS.UI.ConsoleBase:
	if scene == null:
		_DCKitNS.error("DckitUiHost._instantiate_console()", "no console scene to instantiate.")
		return null
	var node := scene.instantiate()
	var new_console := node as _DCKitNS.UI.ConsoleBase
	if new_console == null:
		_DCKitNS.error(
			"DckitUiHost._instantiate_console()",
			"'%s' root must extend ConsoleBase (got %s)." % [scene.resource_path, node.get_class()],
		)
		node.free()
		return null
	new_console.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_console.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return new_console


func _uninstall_console() -> void:
	if _console == null:
		return
	_bound_console_config = null # the config stays; the next console binds it again
	if _open:
		_console.release_focus_on_input()
	if _console.ui_close_requested.is_connected(hide_console):
		_console.ui_close_requested.disconnect(hide_console)
	var parent := _console.get_parent()
	if parent:
		parent.remove_child(_console)
	_console.queue_free()
	_console = null


func _install_console(new_console: _DCKitNS.UI.ConsoleBase) -> void:
	_uninstall_console()
	_console = new_console
	_console.ui_close_requested.connect(hide_console)

	# Keep a config the user already set if it is the kind this console makes.
	var fresh := _console.create_config()
	var current := _config.console
	if current == null or current.get_script() != fresh.get_script():
		_config.console = fresh
	_bind_console_config()

	_apply_placement()
	_update_connections()
	if _open:
		_console.grab_focus_on_input()
	console_changed.emit(_console)


# Idempotent: runs on every config change but only binds when the resource was swapped
# (null and the user's own resource included); edits to it are followed by the console itself.
func _bind_console_config() -> void:
	if _console == null or _config.console == _bound_console_config:
		return
	_bound_console_config = _config.console
	_console.bind_config(_bound_console_config)


# Attach everything the host owns, then ask the backend to attach the rest.
func _update_connections() -> void:
	if _console == null:
		return
	_console.connect_cmd_history(cmd_history_obj)
	if _connection_request_callback.is_valid():
		_connection_request_callback.call()


func _set_open(open: bool) -> void:
	if open == _open:
		return
	_open = open
	match _applied_mode:
		DCUIConfig.ConsoleMode.DOCK:
			split.visible = _open
			if _open and _ratio_pending:
				_apply_default_ratio()
		DCUIConfig.ConsoleMode.WINDOW:
			window.visible = _open
	if _console:
		if _open:
			_console.grab_focus_on_input()
		else:
			_console.release_focus_on_input()

	console_visibility_changed.emit(_open)
#endregion


#region placement internals
func _apply_mode(m: DCUIConfig.ConsoleMode) -> void:
	if m == _applied_mode:
		return
	var refocus := _console != null and _open
	if refocus:
		_console.release_focus_on_input()
	_applied_mode = m
	_apply_placement()
	if refocus:
		_console.grab_focus_on_input()


func _apply_edge(e: DCUIConfig.WindowEdge) -> void:
	if e == _applied_edge:
		return
	_applied_edge = e
	if _applied_mode != DCUIConfig.ConsoleMode.DOCK:
		placement_changed.emit(_applied_mode, _applied_edge) # remembered for later
		return
	var refocus := _console != null and _open
	if refocus:
		_console.release_focus_on_input()
	_apply_placement()
	if refocus:
		_console.grab_focus_on_input()


func _apply_placement() -> void:
	if _console == null:
		return
	match _applied_mode:
		DCUIConfig.ConsoleMode.DOCK:
			_console.set_title_bar_visibility(true)
			_place_in_dock()
		DCUIConfig.ConsoleMode.WINDOW:
			_console.set_title_bar_visibility(false)
			_place_in_window()

	placement_changed.emit(_applied_mode, _applied_edge)


func _place_in_dock() -> void:
	window.hide()
	_move_console_to(split)

	split.vertical = _applied_edge in [DCUIConfig.WindowEdge.TOP, DCUIConfig.WindowEdge.BOTTOM]

	var index := 0 if _console_first() else 1
	# Child order decides the side: console first = left/top.
	split.move_child(_console, mini(index, split.get_child_count() - 1))
	split.visible = _open
	_update_min_size()
	_ratio_pending = true
	_apply_default_ratio() # runs after layout; not awaited on purpose


func _place_in_window() -> void:
	split.hide()
	_console.custom_minimum_size = Vector2.ZERO
	_move_console_to(container_for_window)
	_console.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	window.visible = _open


func _move_console_to(new_parent: Node) -> void:
	if _console.get_parent() == new_parent:
		return
	if _console.get_parent():
		_console.reparent(new_parent, false)
	else:
		new_parent.add_child(_console)
#endregion


#region split sizing
func _console_first() -> bool:
	return _applied_edge in [DCUIConfig.WindowEdge.LEFT, DCUIConfig.WindowEdge.TOP]


func _axis(ratio: Vector2) -> float:
	return ratio.y if split.vertical else ratio.x


func _total() -> float:
	return split.size.y if split.vertical else split.size.x


func _console_length() -> float:
	return _console.size.y if split.vertical else _console.size.x


func _update_min_size() -> void:
	if _applied_mode != DCUIConfig.ConsoleMode.DOCK or _console == null:
		return
	var min_length := _total() * _axis(_config.min_split_ratio)
	_console.custom_minimum_size = (
		Vector2(0, min_length)
		if split.vertical
		else Vector2(min_length, 0)
	)


# A newer layout request (or a swap, _mode change, or hide) invalidates this one.
func _layout_stale(serial: int) -> bool:
	return (
		serial != _ratio_serial or _applied_mode != DCUIConfig.ConsoleMode.DOCK
		or not _open or _console == null
	)


func _apply_default_ratio() -> void:
	_ratio_serial += 1
	var serial := _ratio_serial
	split.modulate.a = 0.0 # stale offsets must not render while layout settles
	if not await _wait_frame(serial):
		return
	_set_split_offset(0)
	if not await _wait_frame(serial):
		return
	_ratio_pending = false
	var delta := _total() * _axis(_config.default_split_ratio) - _console_length()
	_set_split_offset(int(delta if _console_first() else -delta))
	_reveal_split(serial)


func _set_split_offset(value: int) -> void:
	if &"split_offsets" in split: # 4.6+
		split.set(&"split_offsets", PackedInt32Array([value]))
	else: # 4.5 and older
		split.split_offset = value


# False if this request went stale while waiting; reveals only if it is still the newest.
func _wait_frame(serial: int) -> bool:
	await get_tree().process_frame
	if _layout_stale(serial):
		_reveal_split(serial)
		return false
	return true


# Only the newest request reveals; an older one finishing late mustn't unhide a layout still in flight.
func _reveal_split(serial: int) -> void:
	if serial == _ratio_serial:
		split.modulate.a = 1.0
#endregion
