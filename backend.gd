extends "./utils/backend_interface.gd"

const CORE_BUILTIN_MODULES: Array[Script] = [
	preload("./modules/variables_module.gd"),
	preload("./modules/diagnostics_module.gd"),
]
const OPTIONAL_BUILTIN_MODULES: Array[Dictionary] = [
	{ "path": "modules/utility_module.gd", "setting": _DCKitSetting.MODULES_UTILITY },
	{ "path": "modules/logic_module.gd", "setting": _DCKitSetting.MODULES_LOGIC },
	{ "path": "modules/math_module.gd", "setting": _DCKitSetting.MODULES_MATH },
	{ "path": "modules/string_module.gd", "setting": _DCKitSetting.MODULES_STRING },
	{ "path": "modules/batch_module.gd", "setting": _DCKitSetting.MODULES_BATCH },
	{ "path": "modules/system_module.gd", "setting": _DCKitSetting.MODULES_SYSTEM },
]

const UI_HOST_PRIVATE_INTERFACE = preload("./ui/dckit_host_interface.gd")
const DCKIT_HOST = preload("./ui/dckit_ui_host.tscn")

var _cmd_reg: _DCKitNS.Registries.CommandRegistry = null
var _type_reg: _DCKitNS.Registries.TypeRegistry = null
var _var_store: _DCKitNS.Core.VariableStore = null
var _tracer: _DCKitNS.Core.Tracer = null

var _analyzer: _DCKitNS.Analyzer.Analyzer = null
var _executor: _DCKitNS.Executor.Executor = null

var _input_feedback_controller: _DCKitNS.UI.InputFeedbackController = null

var _dckit_host_ref := WeakRef.new()

var _modules: Dictionary = { } # id → DCModule
var _protected_modules: Dictionary = { } # id → bool


func _init() -> void:
	_cmd_reg = _DCKitNS.Registries.CommandRegistry.new()
	_type_reg = _DCKitNS.Registries.TypeRegistry.new()
	_var_store = _DCKitNS.Core.VariableStore.new()

	_tracer = _DCKitNS.Core.Tracer.new()
	_tracer.open_session()

	_analyzer = _DCKitNS.Analyzer.Analyzer.new(_cmd_reg, _type_reg, _var_store)

	var auto = _DCKitNS.Core.AutoComplete.new(_cmd_reg, _type_reg, _var_store)

	_input_feedback_controller = _DCKitNS.UI.InputFeedbackController.new(_analyzer)
	_input_feedback_controller.set_completion_provider(auto)

	_executor = _DCKitNS.Executor.Executor.new(_cmd_reg, _type_reg, _var_store, _analyzer, _tracer)

	_load_builtin_modules()


func init_ui() -> UI_HOST_INTERFACE:
	var dckit_host := DCKIT_HOST.instantiate() as UI_HOST_INTERFACE
	_dckit_host_ref = weakref(dckit_host)

	if not dckit_host:
		_DCKitNS.error("DCKit.init_ui()", "DCKIT_HOST is `null`")
		return null

	dckit_host.ready.connect(dckit_host.hide_console)
	dckit_host.set_connection_request_callback(_on_host_connection_requested)

	return dckit_host


#region Public API for command execution
func analyze(input: String, cursor_pos: int = -1) -> DCAnalysisResult:
	if input.strip_edges().is_empty():
		return DCAnalysisResult.new()
	return _executor._analyzer.analyze(input, cursor_pos)


func run(raw_string: String) -> DCResult:
	if raw_string.strip_edges().is_empty():
		return DCResult.fail("Empty string passed")
	return await _executor.run(raw_string)


func abort() -> void:
	_executor.abort()
#endregion


#region method to manage cmd definition
func register_method(p_name: String, fn: Callable, description: String = "") -> bool:
	if not fn.is_valid():
		_DCKitNS.error("DCKit.register_method('%s')" % p_name, "invalid callable")
		return false
	var why := _DCKitNS.Registries.PlainCommand.refusal(fn)
	if not why.is_empty():
		log_error("register_method('%s') refused: %s" % [p_name, why])
		return false
	var built := _DCKitNS.Registries.PlainCommand.build(p_name, fn, description)
	return _cmd_reg.register(built.def, "", built.contract)


func register_definition(definition: DCDefinition) -> bool:
	if not definition:
		_DCKitNS.error("DCKit.register_definition()", "definition is null")
		return false
	return _cmd_reg.register(definition)


func unregister(p_name: String) -> bool:
	return _cmd_reg.unregister(p_name)


func has_command(name: String) -> bool:
	return _cmd_reg.has(name)
#endregion


#region method to manage types
func register_type(type: DCType) -> bool:
	if not type:
		_DCKitNS.error("DCKit.register_type()", "type is null")
		return false
	return _type_reg.register(type)


func unregister_type(p_name: String) -> bool:
	return _type_reg.unregister(p_name)


func get_type(p_name: String) -> DCType:
	return _type_reg.get_definition(p_name)


func get_type_names() -> PackedStringArray:
	return _type_reg.get_names()
#endregion


#region method to manage module
func register_module(module: DCModule) -> bool:
	return _register_module(module, false)


func unregister_module(id: String) -> bool:
	if _protected_modules.has(id):
		_DCKitNS.warn("DCKit.unregister_module('%s')" % id, "internal module cannot be removed")
		return false

	if not _modules.has(id):
		_DCKitNS.warn("DCKit.unregister_module('%s')" % id, "not registered")
		return false

	var module: DCModule = _modules[id]

	_cmd_reg.unregister_owner(id)
	module.shutdown()
	_modules.erase(id)

	return true


func get_module(id: String) -> DCModule:
	return _modules.get(id)


func get_module_ids() -> Array:
	return _modules.keys()
#endregion


#region method to manage cmd param/args
func set_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	return _cmd_reg.set_param(command, index, param)


func merge_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	return _cmd_reg.merge_param(command, index, param)


func set_param_list(command: String, params: Array) -> bool:
	return _cmd_reg.set_param_list(command, params)


func merge_param_list(command: String, params: Array) -> bool:
	return _cmd_reg.merge_param_list(command, params)


func add_param(command: String, param: DCDefinition.Param) -> bool:
	return _cmd_reg.add_param(command, param)


func insert_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	return _cmd_reg.insert_param(command, index, param)


func remove_param(command: String, index: int) -> bool:
	return _cmd_reg.remove_param(command, index)


func get_param(command: String, index: int) -> DCDefinition.Param:
	return _cmd_reg.get_param(command, index)


func get_rules(command: String, index: int) -> Dictionary:
	return _cmd_reg.get_rules(command, index)


func get_params(command: String) -> Array:
	return _cmd_reg.get_params(command)


func get_param_count(command: String) -> int:
	return _cmd_reg.get_param_count(command)


func is_fixed_arity(command: String) -> bool:
	return _cmd_reg.is_fixed_arity(command)
#endregion


#region util method for cmd definition
func get_aliases(command: String) -> PackedStringArray:
	return _cmd_reg.get_aliases(command)


func set_aliases(command: String, aliases: PackedStringArray) -> bool:
	return _cmd_reg.set_aliases(command, aliases)


func add_alias(command: String, alias: String) -> bool:
	return _cmd_reg.add_alias(command, alias)


func remove_alias(alias: String) -> bool:
	return _cmd_reg.remove_alias(alias)


func clear_aliases(command: String) -> bool:
	return _cmd_reg.clear_aliases(command)


func lock_command(p_name: String) -> bool:
	return _cmd_reg.lock(p_name)


func unlock_command(p_name: String) -> bool:
	return _cmd_reg.unlock(p_name)
#endregion


#region Logger API
# `details` is optional short context (max 100 chars) shown as a tooltip on
# the badge and written to the log file. Executor entries fill it with the
# breadcrumb themselves; callers here normally leave it empty.
func log_info(msg: Variant, details: String = "") -> void:
	_tracer.info(msg, details)


func log_warn(msg: Variant, details: String = "") -> void:
	_tracer.warn(msg, details)


func log_error(msg: Variant, details: String = "") -> void:
	_tracer.error(msg, details)


func log_help(msg: Variant, details: String = "") -> void:
	_tracer.help(msg, details)
#endregion


func _register_module(module: DCModule, internal: bool) -> bool:
	if module == null:
		_DCKitNS.error("DCKit.register_module()", "module is null")
		return false

	var id := module.get_module_id()

	if id.is_empty():
		_DCKitNS.error("DCKit.register_module()", "module has no id")
		return false

	if _modules.has(id):
		_DCKitNS.warn("DCKit.register_module('%s')" % id, "already registered")
		return false

	var services := _build_services(module.get_required_services())
	module.initialize(services)

	for definition in module.get_command_definitions():
		if not _cmd_reg.register(definition, id):
			_DCKitNS.error(
				"DCKit.register_module('%s')" % id,
				"failed to register one of its commands",
			)
			_cmd_reg.unregister_owner(id)
			module.shutdown()
			return false

	_modules[id] = module

	if internal:
		_protected_modules[id] = true

	return true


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


func get_var_result(key: String) -> DCResult:
	return await _executor.resolve_var(key)


## The value of a variable, whatever its kind (static, live or lazy).
## Missing, or a lazy command with no value: `default`.
## A failed read (broken binding, failing expression): `default`, plus one warning.
## A stored null is a real null and is returned as it is.
func get_var(key: String, default: Variant = null) -> Variant:
	if not _var_store.has(key):
		_read_warned.erase(key)
		return default
	var r: DCResult = await get_var_result(key)
	if not r.success:
		_report_read_failure(key, r.full_message())
		return default
	_read_warned.erase(key)
	if not r.has_value():
		return default
	return r.value


## Strict twin of get_var: a missing or failing variable is an error (and returns null).
func require_var(key: String) -> Variant:
	if not _var_store.has(key):
		_DCKitNS.error("DCKit.require_var('%s')" % key, "variable is not defined")
		return null
	var r: DCResult = await get_var_result(key)
	if not r.success:
		_DCKitNS.error("DCKit.require_var('%s')" % key, r.full_message())
		return null
	return r.value


func _report_read_failure(key: String, message: String) -> void:
	var_read_failed.emit(key, message)
	if _read_warned.get(key, "") == message:
		return # one warning per variable and message, not one per read
	_read_warned[key] = message
	_tracer.warn("get_var('%s') failed: %s" % [key, message])
#endregion


func _load_builtin_modules() -> void:
	for path in CORE_BUILTIN_MODULES:
		_register_module(path.new(), true)

	for entry in OPTIONAL_BUILTIN_MODULES:
		if not _DCKitSetting.is_module_enabled(entry.setting):
			continue

		var module_res := (
			load(get_script().resource_path.get_base_dir().path_join(entry.path)) as Script
		)

		if module_res and module_res.can_instantiate():
			_register_module(module_res.new(), true)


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
		_DCKitNS.error("DCKit._on_host_connection_requested()", "dckit_host is null")
		return
	var console = dckit_host.get_console_node()
	if not console:
		_DCKitNS.error("DCKit._on_host_connection_requested()", "console is null")
		return
	console.connect_executor(_executor)
	console.connect_tracer(_tracer)
	console.connect_feedback_controller(_input_feedback_controller)
