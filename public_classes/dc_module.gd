## Base class for DCKit command modules.
##
## Override only what you need:
##   get_module_id() — unique name of the module.
##   get_command_definitions() — the definitions this module provides.
##   get_required_services()  — Need flags for the services you want in setup().
##   initialize(services) — called once, before get_command_definitions().
class_name DCModule
extends RefCounted

## What a module asks for. Combine with | in get_needs().
enum Need {
	VARIABLES = 1 << 0,
	LOGGER = 1 << 1,
	PROFILER = 1 << 2,
	REGISTRY = 1 << 3,
}


func get_module_id() -> String:
	return ""


func get_command_definitions() -> Array[DCDefinition]:
	return []


## Default: needs nothing, so initialize() is called with Services with null objects.
func get_required_services() -> int:
	return 0


func initialize(_services: Services) -> void:
	pass


## Called when the module is unregistered.
func shutdown() -> void:
	pass


## What a module gets. Only the services it asked for are set.
class Services extends RefCounted:
	var variables: Object = null
	var logger: Object = null
	var profiler: Object = null
	var registry: Object = null
