extends "./dckit_host_interface.gd"

const DEFAULT_CONSOLE_SCENE: PackedScene = preload("./simple_console/SimpleConsole.tscn")

@export_group("Console Scene")
@export var console_scene: PackedScene = DEFAULT_CONSOLE_SCENE


@export_group("Dock size")
# Console's share of the screen. x: left/right dock, y: top/bottom dock.
@export var default_split_ratio: Vector2 = Vector2(0.45, 0.65)
@export var min_split_ratio: Vector2 = Vector2(0.30, 0.35)

# State the host owns, so it outlives any one console.
var cmd_history_obj: _DCKitNS.UI.CommandHistory = _DCKitNS.UI.CommandHistory.new()
var _mode: DCUIConfig.ConsoleMode:
	get:
		return _config.mode
	set(v):
		_config.mode = v
var _edge: DCUIConfig.WindowEdge:
	# remembered while in WINDOW mode
	get:
		return _config.edge
	set(v):
		_config.edge = v

var _console: _DCKitNS.UI.ConsoleBase = null
var _open := true # independent of mode: whichever host is active follows this
var _ratio_pending := false # default ratio still owed (it couldn't be measured while closed)
var _ratio_serial := 0 # bumped on every layout request; stale awaits bail out

var _connection_request_callback: Callable

var _config := DCUIConfig.new()
var _schema: _DCKitNS.UI.ConfigSchema

@onready var split: SplitContainer = $CanvasLayer/SplitContainer
@onready var window: Window = $Window
@onready var container_for_window: MarginContainer = $Window/MarginContainer
@onready var canvas_layer: CanvasLayer = $CanvasLayer


func _init() -> void:
	_config.canvas_layer = _DCKitSetting.get_default_canvas_layer()
	_config.edge = _DCKitSetting.get_window_edge()
	_config.mode = _DCKitSetting.get_console_mode()
	_schema = _DCKitNS.UI.ConfigSchema.new(_config)


func _ready() -> void:
	canvas_layer.layer = _DCKitSetting.get_default_canvas_layer()
	window.close_requested.connect(hide_console)

	split.resized.connect(_update_min_size)

	set_mode(_DCKitSetting.get_console_mode())
	set_edge(_DCKitSetting.get_window_edge())

	_DCKitNS.UI.mobile_layout.manual_changed.connect(_on_mobile_manual_changed)
	_on_mobile_manual_changed(_DCKitNS.UI.mobile_layout.manual)

	_bind_core()

	var new_console := _instantiate_console(console_scene)
	if new_console == null and console_scene != DEFAULT_CONSOLE_SCENE:
		console_scene = DEFAULT_CONSOLE_SCENE
		new_console = _instantiate_console(console_scene)
	if new_console == null:
		return
	_install_console(new_console)


func configure(values: Dictionary) -> void:
	if _console:
		_schema.apply(values)


func apply_config(cfg: DCUIConfig) -> void:
	if _console:
		_schema.apply_resource(cfg)


func get_config() -> DCUIConfig:
	return _config.duplicate_clean()


func get_config_schema() -> Dictionary:
	return _schema.snapshot() if _console else { }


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
func set_mode(new_mode: DCUIConfig.ConsoleMode) -> void:
	if new_mode == _mode:
		return

	if _console and _open:
		_console.release_focus_on_input()

	_mode = new_mode
	_apply()

	if _console and _open:
		_console.grab_focus_on_input()


func set_edge(new_edge: DCUIConfig.WindowEdge) -> void:
	if new_edge == _edge:
		return
	_edge = new_edge
	if _mode != DCUIConfig.ConsoleMode.DOCK:
		placement_changed.emit(_mode, _edge) # kept for later, nothing visible changes
		return
	var refocus := _console != null and _open
	if refocus:
		_console.release_focus_on_input()
	_apply()
	if refocus:
		_console.grab_focus_on_input()


func toggle_mode() -> void:
	set_mode(
		(
			DCUIConfig.ConsoleMode.WINDOW
			if _mode == DCUIConfig.ConsoleMode.DOCK
			else DCUIConfig.ConsoleMode.DOCK
		)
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


func _bind_core() -> void: # root keys + live write-back
	_schema.bind("mode", set_mode)
	_schema.bind("edge", set_edge)
	_schema.bind(
		"canvas_layer",
		func(v):
			canvas_layer.layer = v,
	)
	_schema.bind("is_mobile", _DCKitNS.UI.mobile_layout.set_manual)

	_config.is_mobile = _DCKitNS.UI.mobile_layout.manual
	var s := _DCKitNS.UI.mobile_layout.get_scales()
	s.font_changed.connect(
		func(v):
			_set_console_scale("font_scale", v),
	)
	s.space_changed.connect(
		func(v):
			_set_console_scale("space_scale", v),
	)
	s.log_font_changed.connect(
		func(v):
			_set_console_scale("log_font_scale", v),
	)


func _bind_console_base() -> void:
	var s := _DCKitNS.UI.mobile_layout.get_scales()
	_schema.bind(
		"bg_color",
		func(v):
			if _console:
				_console.set_bg_color(v),
	)
	_schema.bind("font_scale", s.set_font)
	_schema.bind("space_scale", s.set_space)
	_schema.bind("log_font_scale", s.set_log_font)


func _set_console_scale(key: String, value: float) -> void:
	if _config.console:
		_config.console.set(key, value)


func _seed_console_scales(res: DCConsoleConfig) -> void:
	var s := _DCKitNS.UI.mobile_layout.get_scales()
	res.font_scale = s.font
	res.space_scale = s.space
	res.log_font_scale = s.log_font


func _on_mobile_manual_changed(is_mobile: bool) -> void:
	_config.is_mobile = is_mobile
	split.touch_dragger_enabled = is_mobile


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
	_schema.remove_owner(_console)
	_config.console = null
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

	_config.console = _console.create_config()
	_seed_console_scales(_config.console)
	_schema.register_console(_config.console, _console)
	_bind_console_base() # after register: overrides the setters register derived
	_schema.apply_console_resource(_config.console)

	_apply()
	_update_connections()
	if _open:
		_console.grab_focus_on_input()
	console_changed.emit(_console)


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
	match _mode:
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
func _apply() -> void:
	if _console == null:
		return
	match _mode:
		DCUIConfig.ConsoleMode.DOCK:
			_console.set_title_bar_visibility(true)
			_place_in_dock()
		DCUIConfig.ConsoleMode.WINDOW:
			_console.set_title_bar_visibility(false)
			_place_in_window()

	placement_changed.emit(_mode, _edge)


func _place_in_dock() -> void:
	window.hide()
	_move_console_to(split)

	split.vertical = _edge in [DCUIConfig.WindowEdge.TOP, DCUIConfig.WindowEdge.BOTTOM]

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
	return _edge in [DCUIConfig.WindowEdge.LEFT, DCUIConfig.WindowEdge.TOP]


func _axis(ratio: Vector2) -> float:
	return ratio.y if split.vertical else ratio.x


func _total() -> float:
	return split.size.y if split.vertical else split.size.x


func _console_length() -> float:
	return _console.size.y if split.vertical else _console.size.x


func _update_min_size() -> void:
	if _mode != DCUIConfig.ConsoleMode.DOCK or _console == null:
		return
	var min_length := _total() * _axis(min_split_ratio)
	_console.custom_minimum_size = (
		Vector2(0, min_length)
		if split.vertical
		else Vector2(min_length, 0)
	)


# A newer layout request (or a swap, _mode change, or hide) invalidates this one.
func _layout_stale(serial: int) -> bool:
	return (
		serial != _ratio_serial or _mode != DCUIConfig.ConsoleMode.DOCK
		or not _open or _console == null
	)


func _apply_default_ratio() -> void:
	_ratio_serial += 1
	var serial := _ratio_serial
	split.modulate.a = 0.0 # stale offsets must not render while layout settles
	await get_tree().process_frame
	if _layout_stale(serial):
		_reveal_split(serial)
		return
	split.split_offsets = PackedInt32Array([0])
	await get_tree().process_frame
	if _layout_stale(serial):
		_reveal_split(serial)
		return

	_ratio_pending = false
	var wanted := _total() * _axis(default_split_ratio)
	var delta := wanted - _console_length()
	split.split_offsets = PackedInt32Array([int(delta if _console_first() else -delta)])
	_reveal_split(serial)


# Only the newest request reveals; an older one finishing late mustn't unhide a layout still in flight.
func _reveal_split(serial: int) -> void:
	if serial == _ratio_serial:
		split.modulate.a = 1.0
#endregion
