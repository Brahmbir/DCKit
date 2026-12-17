extends RefCounted

@warning_ignore("unused_signal")
signal var_read_failed(key: String, message: String)

const UI_HOST_INTERFACE = preload("./ui_interface.gd")


func init_ui() -> UI_HOST_INTERFACE:
	return null


#region Public API for command execution
func analyze(input: String, cursor_pos: int = -1) -> DCAnalysisResult:
	return DCAnalysisResult.new()


func run(raw_string: String) -> DCResult:
	return DCResult.fail("Backend unavailable")


func abort() -> void:
	return
#endregion


#region Logger API
func log_info(msg: Variant, details: String = "") -> void:
	pass


func log_warn(msg: Variant, details: String = "") -> void:
	pass


func log_error(msg: Variant, details: String = "") -> void:
	pass


func log_help(msg: Variant, details: String = "") -> void:
	pass
#endregion


#region method to manage cmd definition
func register_method(p_name: String, fn: Callable, description: String = "") -> bool:
	return false


func register_definition(definition: DCDefinition) -> bool:
	return false


func unregister(p_name: String) -> bool:
	return false


func has_command(name: String) -> bool:
	return false
#endregion


#region method to manage module
func register_module(module: DCModule) -> bool:
	return false


func unregister_module(id: String) -> bool:
	return false


func get_module(id: String) -> DCModule:
	return null


func get_module_ids() -> Array:
	return []
#endregion


#region method to manage cmd param/args
func set_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	return false


func merge_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	return false


func set_param_list(command: String, params: Array) -> bool:
	return false


func merge_param_list(command: String, params: Array) -> bool:
	return false


func add_param(command: String, param: DCDefinition.Param) -> bool:
	return false


func insert_param(command: String, index: int, param: DCDefinition.Param) -> bool:
	return false


func remove_param(command: String, index: int) -> bool:
	return false


func get_param(command: String, index: int) -> DCDefinition.Param:
	return null


func get_params(command: String) -> Array:
	return []


func get_param_count(command: String) -> int:
	return -1


func get_rules(command: String, index: int) -> Dictionary:
	return { }


func is_fixed_arity(command: String) -> bool:
	return false
#endregion


#region util method for cmd definition
func get_aliases(command: String) -> PackedStringArray:
	return PackedStringArray()


func set_aliases(command: String, aliases: PackedStringArray) -> bool:
	return false


func add_alias(command: String, alias: String) -> bool:
	return false


func remove_alias(alias: String) -> bool:
	return false


func clear_aliases(command: String) -> bool:
	return false


func lock_command(p_name: String) -> bool:
	return false


func unlock_command(p_name: String) -> bool:
	return false
#endregion


#region Variable methods
func set_var(key: String, value: Variant) -> bool:
	return false


func has_var(key: String) -> bool:
	return false


func delete_var(key: String) -> bool:
	return false


func get_var_keys() -> Array:
	return []


func get_var(_key: String, default: Variant = null) -> Variant:
	return default


func require_var(_key: String) -> Variant:
	return null


func get_var_result(key: String) -> DCResult:
	return DCResult.fail("Backend unavailable")
#endregion
