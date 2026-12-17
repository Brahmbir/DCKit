## DCKit's public API.
##
## [b]When the backend is absent[/b] (the console is disabled, or stripped from a release export) every call
## behaves like a failed call, by one rule: methods that change state return [code]false[/code]; lookups
## return their documented empty value (null, "", [], -1, or the default you passed); [method run],
## [method get_var_result] and [method analyze] return a failed result, never null; fire-and-forget methods
## (logging, abort) do nothing. In a debug build the first such call logs one warning per session
## (set [member log_absent_backend_warnings] to false to silence it); [method has_backend] checks up front.
extends Node

signal console_visibility_changed(is_open: bool)
# A get_var() read failed (broken binding or failing expression).
signal var_read_failed(key: String, message: String)

const _DISABLED := "Console disabled"
const BackendInterface = preload("./utils/backend_interface.gd")
const Utils = preload("./utils/utils.gd")

## Log one warning, once per session, the first time a call finds the backend absent (debug builds only).
var log_absent_backend_warnings: bool = true
var _absent_warned := false
var _backend_path: String:
	get:
		return get_script().resource_path.get_base_dir().path_join("backend.gd")
var _backend: BackendInterface = null
var _dc_kit_ui: BackendInterface.UI_HOST_INTERFACE = null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not ResourceLoader.exists(_backend_path):
		if OS.is_debug_build():
			Utils.warn(
				"DCKit._init()",
				"backend script not found at '%s' — running without backend." % _backend_path,
			)
		else:
			print("DCKit console disabled")
		return

	var backend_impl = load(_backend_path)
	if backend_impl == null:
		if OS.is_debug_build():
			Utils.error("DCKit._ready()", "failed to load backend script at '%s'" % _backend_path)
		return

	_backend = backend_impl.new() as BackendInterface
	if _backend == null:
		Utils.error("DCKit._ready()", "backend instantiation returned null")
		return

	_backend.var_read_failed.connect(var_read_failed.emit)
	_dc_kit_ui = _backend.init_ui()
	if _dc_kit_ui:
		_dc_kit_ui.console_visibility_changed.connect(console_visibility_changed.emit)
		add_child(_dc_kit_ui)


func set_console_scene(scene: PackedScene) -> bool:
	if not _dc_kit_ui:
		return false
	printerr("NOT IMPLEMENTED") # INFO functional is partial implemented and not stable
	return false
	#return _dc_kit_ui.set_console_scene(scene)


func reset_console_scene() -> bool:
	printerr("NOT IMPLEMENTED") # INFO functional is partial implemented and not stable
	return false
	#return _dc_kit_ui != null and _dc_kit_ui.reset_console_scene()


## The live UI config; setting its properties (or `console`'s) applies immediately.
## Without a UI it returns a detached config, so writes do nothing.
func get_ui_config() -> DCUIConfig:
	return _dc_kit_ui.get_config() if _dc_kit_ui else DCUIConfig.new()


func has_backend() -> bool:
	return _backend != null


#region Public API for command execution
func analyze(input: String, cursor_pos: int = -1) -> DCAnalysisResult:
	if _guard():
		return DCAnalysisResult.failed(_DISABLED)
	return _backend.analyze(input, cursor_pos)


func run(raw_string: String) -> DCResult:
	if _guard():
		return DCResult.fail(_DISABLED)
	return await _backend.run(raw_string)


func abort() -> void:
	if _guard():
		return
	_backend.abort()
#endregion


#region Logger API
func log_info(msg: Variant, details: String = "") -> void:
	if _guard():
		return
	_backend.log_info(msg, details)


func log_warn(msg: Variant, details: String = "") -> void:
	if _guard():
		return
	_backend.log_warn(msg, details)


func log_error(msg: Variant, details: String = "") -> void:
	if _guard():
		return
	_backend.log_error(msg, details)


func log_help(msg: Variant, details: String = "") -> void:
	if _guard():
		return
	_backend.log_help(msg, details)
#endregion


#region method to manage cmd definition
func register_method(p_name: String, fn: Callable, description: String = "") -> bool:
	return false if _guard() else _backend.register_method(p_name, fn, description)


func register_definition(def: DCDefinition) -> bool:
	if _guard():
		return false
	return _backend.register_definition(def)


func unregister(p_name: String) -> bool:
	if _guard():
		return false
	return _backend.unregister(p_name)


## True if a command with this name or alias is registered. Use it to tell an unknown command from an empty
## answer: get_param_count() is -1 and get_params() / get_aliases() are empty for both an unknown command and
## a known one with none. False when the backend is absent.
func has_command(name: String) -> bool:
	return false if _guard() else _backend.has_command(name)
#endregion


#region method to manage types
## Registers a custom type (see DCType). All or nothing: any clash with a built-in
## or earlier type, in the name or an alias, warns and returns false. Registered types are sealed.
func register_type(type: DCType) -> bool:
	return false if _guard() else _backend.register_type(type)


## Removes a custom type and its aliases. Built-in types cannot be removed.
func unregister_type(p_name: String) -> bool:
	return false if _guard() else _backend.unregister_type(p_name)


func get_type(p_name: String) -> DCType:
	return null if _guard() else _backend.get_type(p_name)


func get_type_names() -> PackedStringArray:
	return PackedStringArray() if _guard() else _backend.get_type_names()
#endregion


#region method to manage module
func register_module(module: DCModule) -> bool:
	if _guard():
		return false
	return _backend.register_module(module)


func unregister_module(id: String) -> bool:
	if _guard():
		return false
	return _backend.unregister_module(id)


func get_module(id: String) -> DCModule:
	if _guard():
		return null
	return _backend.get_module(id)


func get_module_ids() -> Array:
	if _guard():
		return []
	return _backend.get_module_ids()
#endregion


#region method to manage cmd param/args
## Replaces the param at `index` with `param` (see CommandRegistry.set_param).
func set_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	return false if _guard() else _backend.set_param(command, index, param)


## Merges `param` into the param at `index`: spec keys merge, flags can only turn on.
func merge_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	return false if _guard() else _backend.merge_param(command, index, param)


## set_param for a positional list; null entries are skipped.
func set_param_list(command: String, params: Array) -> bool:
	return false if _guard() else _backend.set_param_list(command, params)


## merge_param for a positional list; null entries are skipped.
func merge_param_list(command: String, params: Array) -> bool:
	return false if _guard() else _backend.merge_param_list(command, params)


## Free (custom-handler) commands only.
func add_param(command: String, param: DCDefinition.Param) -> bool:
	return false if _guard() else _backend.add_param(command, param)


## Free (custom-handler) commands only.
func insert_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	return false if _guard() else _backend.insert_param(command, index, param)


## Free (custom-handler) commands only.
func remove_param(command: String, index: int) -> bool:
	return false if _guard() else _backend.remove_param(command, index)


## Detached copy of the param at `index`, or null if the command is unknown or the index is out of range.
## Editing it changes nothing; use set_param.
func get_param(command: String, index: int) -> DCDefinition.Param:
	return null if _guard() else _backend.get_param(command, index)


## Detached copies of all of a command's params. Empty both for an unknown command and for one with no
## params; use has_command() to tell them apart.
func get_params(command: String) -> Array:
	return [] if _guard() else _backend.get_params(command)


## What the framework enforces for argument `index` of a command built from a plain function: a detached
## copy of its rule tree (type, items, fields, enum, min, max). {} for any other command or an unknown one.
func get_rules(command: String, index: int) -> Dictionary:
	return { } if _guard() else _backend.get_rules(command, index)


## Number of params, or -1 for an unknown command (0 means a known command with no params).
func get_param_count(command: String) -> int:
	return -1 if _guard() else _backend.get_param_count(command)


## True for a command built from a plain function: its params can be set or merged, not added or removed.
func is_fixed_arity(command: String) -> bool:
	return false if _guard() else _backend.is_fixed_arity(command)
#endregion


#region util method for cmd definition
## The command's aliases. Empty both for an unknown command and for one with no aliases; use has_command()
## to tell them apart.
func get_aliases(command: String) -> PackedStringArray:
	return PackedStringArray() if _guard() else _backend.get_aliases(command)


func set_aliases(command: String, aliases: PackedStringArray) -> bool:
	return false if _guard() else _backend.set_aliases(command, aliases)


func add_alias(command: String, alias: String) -> bool:
	return false if _guard() else _backend.add_alias(command, alias)


func remove_alias(alias: String) -> bool:
	return false if _guard() else _backend.remove_alias(alias)


func clear_aliases(command: String) -> bool:
	return false if _guard() else _backend.clear_aliases(command)


func lock_command(p_name: String) -> bool:
	return false if _guard() else _backend.lock_command(p_name)


func unlock_command(p_name: String) -> bool:
	return false if _guard() else _backend.unlock_command(p_name)
#endregion


#region Variable methods
func set_var(key: String, value: Variant) -> bool:
	if _guard():
		return false
	return _backend.set_var(key, value)


## The value of a variable (static, live or lazy). Use [code]await[/code].
## Missing or empty: [param default]. A failed read: [param default] plus one warning.
func get_var(key: String, default: Variant = null) -> Variant:
	if _guard():
		return default
	return await _backend.get_var(key, default)


## Like [method get_var], but a missing or failing variable is an error and returns null. Use [code]await[/code].
func require_var(key: String) -> Variant:
	if _guard():
		return null
	return await _backend.require_var(key)


func has_var(key: String) -> bool:
	if _guard():
		return false
	return _backend.has_var(key)


func delete_var(key: String) -> bool:
	if _guard():
		return false
	return _backend.delete_var(key)


func get_var_keys() -> Array:
	if _guard():
		return []
	return _backend.get_var_keys()


## Like [method get_var], but returns a [DCResult] so the caller can see why a read failed.
## Never null. A missing or failing variable gives a failed result; nothing is logged. Use [code]await[/code].
func get_var_result(key: String) -> DCResult:
	if _guard():
		return DCResult.fail(_DISABLED)
	return await _backend.get_var_result(key)
#endregion


#region visibility API for console UI
func show_console() -> void:
	if not _dc_kit_ui:
		return

	_dc_kit_ui.show_console()


func hide_console() -> void:
	if not _dc_kit_ui:
		return

	_dc_kit_ui.hide_console()


func toggle_console() -> void:
	if not _dc_kit_ui:
		return

	_dc_kit_ui.toggle_console()


func is_console_open() -> bool:
	if not _dc_kit_ui:
		return false

	return _dc_kit_ui.is_console_open() as bool
#endregion


func _guard() -> bool:
	if not has_backend():
		if log_absent_backend_warnings and not _absent_warned and OS.is_debug_build():
			_absent_warned = true
			Utils.warn(
				"DCKit",
				"backend unavailable (console disabled); calls fail or do nothing. Further calls stay silent.",
			)
		return true

	return false
