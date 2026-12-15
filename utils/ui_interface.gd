extends Node

# Replaces the old, unused _request_connection_updates.
# Emitted whenever a console is in the tree and ready to be wired up.
signal console_visibility_changed(is_open: bool)
signal console_changed(console: _DCKitNS.UI.ConsoleBase) # after every install/swap
signal placement_changed(mode: DCUIConfig.ConsoleMode, edge: DCUIConfig.WindowEdge)


func set_console_scene(scene: PackedScene) -> bool:
	return false


func reset_console_scene() -> bool:
	return false


func set_connection_request_callback(callback: Callable):
	return


#region visibility API for console UI
func show_console() -> void:
	return


func hide_console() -> void:
	return


func toggle_console() -> void:
	return


func is_console_open() -> bool:
	return false
#endregion


func request_connections() -> void:
	return


func configure(config: Dictionary) -> void:
	return


func apply_config(_cfg: DCUIConfig) -> void:
	return


func get_config() -> DCUIConfig:
	return null


func get_config_schema() -> Dictionary:
	return { }
