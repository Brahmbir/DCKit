extends "./utils/backend_interface.gd"

const CORE: Array[Resource] = [
	preload("./modules/variables_module.gd"),
	preload("./modules/diagnostics_module.gd"),
]
const OPTIONAL: Array[Dictionary] = [
	{ "path": "modules/utility_module.gd", "setting": _DCKitSetting.MODULES_UTILITY },
	{ "path": "modules/logic_module.gd", "setting": _DCKitSetting.MODULES_LOGIC },
	{ "path": "modules/math_module.gd", "setting": _DCKitSetting.MODULES_MATH },
	{ "path": "modules/string_module.gd", "setting": _DCKitSetting.MODULES_STRING },
	{ "path": "modules/batch_module.gd", "setting": _DCKitSetting.MODULES_BATCH },
	{ "path": "modules/system_module.gd", "setting": _DCKitSetting.MODULES_SYSTEM },
]

const UI_HOST_PRIVATE_INTERFACE = preload("./ui/dckit_host_interface.gd")
const DCKit_Host = preload("./ui/dckit_ui_host.tscn")

var _cmd_reg: _DCKitNS.Registries.CommandRegistry = null
var _ctor_reg: _DCKitNS.Registries.ConstructorRegistry = null
var _var_store: _DCKitNS.Core.VariableStore = null
var _tracer: _DCKitNS.Core.Tracer = null

var _analyzer: _DCKitNS.Analyzer.Analyzer = null
var _executor: _DCKitNS.Executor.Executor = null

var _input_feedback_controller: _DCKitNS.UI.InputFeedbackController = null

var _dckit_host_ref := WeakRef.new()

var _modules: Dictionary = { } # id → DCModule


func _init() -> void:
	_cmd_reg = _DCKitNS.Registries.CommandRegistry.new()
	_ctor_reg = _DCKitNS.Registries.ConstructorRegistry.new()
	_var_store = _DCKitNS.Core.VariableStore.new()

	_tracer = _DCKitNS.Core.Tracer.new()
	_tracer.open_session()

	_analyzer = _DCKitNS.Analyzer.Analyzer.new(_cmd_reg, _ctor_reg, _var_store)

	var auto = _DCKitNS.Core.AutoComplete.new(_cmd_reg, _ctor_reg, _var_store)

	_input_feedback_controller = _DCKitNS.UI.InputFeedbackController.new(_analyzer)
	_input_feedback_controller.set_completion_provider(auto)

	_executor = _DCKitNS.Executor.Executor.new(_cmd_reg, _ctor_reg, _var_store, _analyzer, _tracer)

	_register_modules()


func init_ui() -> UI_HOST_INTERFACE:
	var dckit_host := DCKit_Host.instantiate() as UI_HOST_INTERFACE
	_dckit_host_ref = weakref(dckit_host)

	var valid := true

	if not dckit_host:
		push_error("DCKit_Host is `null`")
		return null

	dckit_host.ready.connect(dckit_host.hide_console)
	dckit_host.set_connection_request_callback(_on_host_connection_requested)

	return dckit_host


#region Public API
func analyze(input: String, cursor_pos: int = -1) -> DCAnalysisResult:
	if input.is_empty():
		return null
	return _executor._analyzer.analyze(input, cursor_pos)


func run(raw_string: String) -> DCResult:
	if raw_string.is_empty():
		return DCResult.fail("Empty string passed")
	return await _executor.run(raw_string)


func abort() -> void:
	_executor.abort()


# Command register API
func register(p_name: String, fn: Callable, description: String = "") -> bool:
	if not fn.is_valid():
		push_warning("DCKit: register('%s') — invalid callable." % p_name)
		return false
	return register_def(DCDefinition.from_function(p_name, fn, description))


func set_param(
	command: String,
	index: int,
	p_name: String,
	suggestor: Variant = null,
) -> DCDefinition.Param:
	return _cmd_reg.set_param(command, index, p_name, suggestor)


func remove_param(command: String, index: int) -> bool:
	return _cmd_reg.remove_param(command, index)


func get_aliases(command: String) -> PackedStringArray:
	return _cmd_reg.get_aliases(command)


func set_aliases(command: String, aliases: PackedStringArray) -> bool:
	return _cmd_reg.set_aliases(command, aliases)


func add_alias(command: String, alias: String) -> bool:
	return _cmd_reg.add_alias(command, alias)


func remove_alias(alias: String) -> bool:
	return _cmd_reg.remove_alias(alias)


func clear_aliases(command: String) -> void:
	_cmd_reg.clear_aliases(command)


func register_def(def: DCDefinition) -> bool:
	if not def:
		push_warning("Definition is null")
		return false
	return _cmd_reg.register(def)


func unregister(p_name: String) -> bool:
	return _cmd_reg.unregister(p_name)


func lock_command(p_name: String) -> void:
	_cmd_reg.lock(p_name)


func unlock_command(p_name: String) -> void:
	_cmd_reg.unlock(p_name)


# Public: built-in and user modules take the same path. Add-only.
func add_module(module: DCModule) -> bool:
	if module == null or module.get_id().is_empty():
		push_warning("DCKit: module is null or has no id.")
		return false
	if _modules.has(module.get_id()):
		push_warning("DCKit: module '%s' already added." % module.get_id())
		return false
	_modules[module.get_id()] = module

	module.setup(_build_services(module.get_needs())) # always called; default is a no-op
	for def in module.get_commands():
		_cmd_reg.register(def)
	return true


# Lets callers reach a module's own public API (e.g. batch aliases).
func get_module(id: String) -> DCModule:
	return _modules.get(id)
#endregion


#region Logger API
# `details` is optional short context (max 100 chars) shown as a tooltip on
# the badge and written to the log file. Executor entries fill it with the
# breadcrumb themselves; callers here normally leave it empty.
func log_info(msg: String, details: String = "") -> void:
	_tracer.info(msg, details)


func log_warn(msg: String, details: String = "") -> void:
	_tracer.warn(msg, details)


func log_error(msg: String, details: String = "") -> void:
	_tracer.error(msg, details)


func log_help(msg: String, details: String = "") -> void:
	_tracer.help(msg, details)
#endregion


#region Variable store API
var _read_warned: Dictionary = { } # key -> last failure message already warned about

func set_var(key: String, value: Variant) -> bool:
	_read_warned.erase(key)
	return _var_store.set_value(key, value).ok


func has_var(key: String) -> bool:
	return _var_store.has(key)


func delete_var(key: String) -> bool:
	_read_warned.erase(key)
	return _var_store.delete(key)


func get_var_keys() -> Array:
	return _var_store.get_keys()


func resolve_var(key: String) -> DCResult:
	return await _executor.resolve_var(key)


## The value of a variable, whatever its kind (static, live or lazy).
## Missing, or a lazy command with no value: `default`.
## A failed read (broken binding, failing expression): `default`, plus one warning.
## A stored null is a real null and is returned as it is.
func get_var(key: String, default: Variant = null) -> Variant:
	if not _var_store.has(key):
		_read_warned.erase(key)
		return default
	var r: DCResult = await resolve_var(key)
	if not r.success:
		_report_read_failure(key, r.full_message())
		return default
	_read_warned.erase(key)
	if not r.has_value:
		return default
	return r.value


## Strict twin of get_var: a missing or failing variable is an error (and returns null).
func require_var(key: String) -> Variant:
	if not _var_store.has(key):
		push_error("DCKit: variable '%s' is not defined." % key)
		return null
	var r: DCResult = await resolve_var(key)
	if not r.success:
		push_error("DCKit: variable '%s': %s" % [key, r.full_message()])
		return null
	return r.value


func _report_read_failure(key: String, message: String) -> void:
	var_read_failed.emit(key, message)
	if _read_warned.get(key, "") == message:
		return # one warning per variable and message, not one per read
	_read_warned[key] = message
	_tracer.warn("get_var('%s') failed: %s" % [key, message])
#endregion


func _register_modules() -> void:
	for path in CORE:
		add_module(path.new())

	for entry in OPTIONAL:
		if not _DCKitSetting.is_module_enabled(entry.setting):
			continue # skipped before anything is created or set up
		var module_res := load(get_script().resource_path.get_base_dir().path_join(entry.path))
		if module_res:
			add_module(module_res.new())


func _build_services(needs: int) -> DCModule.Services:
	var s := DCModule.Services.new()
	if needs & DCModule.Need.VARIABLES:
		s.variables = _var_store
	if needs & DCModule.Need.LOGGER:
		s.logger = _tracer
	if needs & DCModule.Need.PROFILER:
		s.profiler = _executor.profiler
	if needs & DCModule.Need.REGISTRY:
		s.registry = _cmd_reg
	return s


func _on_host_connection_requested() -> void:
	var dckit_host = _dckit_host_ref.get_ref() as UI_HOST_PRIVATE_INTERFACE
	if not dckit_host:
		push_warning("dckit_host is null in '_on_host_connection_requested' function")
		return
	var console = dckit_host.get_console_node()
	if not console:
		push_warning("console is null in '_on_host_connection_requested' function")
		return
	console.connect_executor(_executor)
	console.connect_tracer(_tracer)
	console.connect_feedback_controller(_input_feedback_controller)
