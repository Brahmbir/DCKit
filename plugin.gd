# plugin.gd
# EditorPlugin entry point.
# Registers/unregisters the AutoLoad singleton so every project
# that enables this plugin gets "DCKit" as a global.
#
# The AutoLoad is the ONLY thing the editor touches.
# All systems (executor, logger, UI, etc.) are created at runtime by the AutoLoad.
@tool
extends EditorPlugin

const ExportPlugin = preload("./export_plugin.gd")
const _AUTOLOAD_NAME = "DCKit"
const _AUTOLOAD_SCRIPT = "./dckit_autoload.gd"

var _export_plugin: ExportPlugin = ExportPlugin.new()


func _enter_tree() -> void:
	_DCKitSetting.register_dckit_settings()
	add_export_plugin(_export_plugin)


func _exit_tree() -> void:
	remove_export_plugin(_export_plugin)


func _get_plugin_icon():
	return EditorInterface.get_editor_theme().get_icon("Node", "EditorIcons")


func _enable_plugin() -> void:
	_DCKitSetting.register_dckit_settings()
	_DCKitSetting.set_dckit_settings_as_internal(false)

	if not ProjectSettings.has_setting("autoload/" + _AUTOLOAD_NAME):
		var path := (get_script() as Script) \
				.resource_path \
				.get_base_dir() \
				.path_join(_AUTOLOAD_SCRIPT) \
				.simplify_path()
		add_autoload_singleton(_AUTOLOAD_NAME, path)


func _disable_plugin() -> void:
	_DCKitSetting.set_dckit_settings_as_internal(true)
	remove_autoload_singleton(_AUTOLOAD_NAME)
