@tool
extends EditorExportPlugin

const Utils = preload("./utils/utils.gd")

const INCLUDE_FILES := [
	# public helper
	"keywords.gd",
	"literal.gd",
	"spec_base.gd",
	# Global classes
	"dc_analysis_result.gd",
	"dc_console_config.gd",
	"dc_context.gd",
	"dc_definition.gd",
	"dc_hint.gd",
	"dc_module.gd",
	"dc_result.gd",
	"dc_type.gd",
	"dc_ui_config.gd",
	# utills
	"utils.gd",
	"backend_interface.gd",
	"ui_interface.gd",
	# Autoload
	"dckit_autoload.gd",
]

const TAG_INCLUDE := "dckit_include"
const TAG_EXCLUDE := "dckit_exclude"

var _is_debug_export := false
var _override := "" # "", "include", "exclude"

var _root := ""


func _get_name() -> String:
	return "DCKitBatFileExport"


func _is_enabled(is_debug: bool) -> bool:
	match _override:
		"exclude":
			return false
		"include":
			return true
	return is_debug or _DCKitSetting.get_enabled_in_release()


func _resolve_override(features: PackedStringArray) -> String:
	var has_include := false
	for feature in features:
		match feature.to_lower():
			TAG_EXCLUDE:
				return "exclude" # exclude always wins, no need to keep scanning
			TAG_INCLUDE:
				has_include = true
	return "include" if has_include else ""


func _export_file(path: String, type: String, features: PackedStringArray) -> void:
	if not path.begins_with(_root + "/"):
		return

	if _should_skip_file(path, _is_debug_export):
		skip()


func _should_skip_file(path: String, is_debug: bool) -> bool:
	var file_path := path.get_file()

	# Console feature is active (debug build, or opted into release) —
	# it needs its full file set, so nothing else gets skipped here.
	if _is_enabled(is_debug):
		return false

	# Console feature is inactive: ship only the minimal footprint
	# listed in INCLUDE_FILES, and skip everything not on that list.
	if not INCLUDE_FILES.is_empty():
		return not INCLUDE_FILES.has(file_path)

	# No include list defined — nothing else to skip.
	return false


func _export_end() -> void:
	_is_debug_export = false
	_override = ""
	_root = ""


func _export_begin(features, is_debug, path, _flags):
	_root = (get_script() as Script).resource_path.get_base_dir()
	_is_debug_export = is_debug
	_override = _resolve_override(features)

	var source_dir := _DCKitSetting.get_batch_directory()

	if not _is_enabled(is_debug):
		return
	if source_dir.is_empty():
		return

	source_dir = ProjectSettings.globalize_path(source_dir)
	var project_root = ProjectSettings.globalize_path("res://")

	if !source_dir.begins_with(project_root):
		Utils.error(
			"DCKitBatFileExport._export_begin()",
			"Batch directory must be inside the project: %s" % source_dir,
		)
		return

	if !DirAccess.dir_exists_absolute(source_dir):
		Utils.error(
			"DCKitBatFileExport._export_begin()",
			"Batch directory does not exist: %s" % source_dir,
		)
		return

	var relative: String = source_dir.trim_prefix(project_root).trim_prefix("/")
	var export_dir: String = path.get_base_dir().path_join(relative)

	_copy_text_files(source_dir, export_dir)


func _copy_text_files(source: String, destination: String) -> void:
	if DirAccess.dir_exists_absolute(source):
		DirAccess.make_dir_recursive_absolute(destination)

		var entries := DirAccess.get_directories_at(source)
		entries.append_array(DirAccess.get_files_at(source))

		for entry in entries:
			_copy_text_files(source.path_join(entry), destination.path_join(entry))
		return

	if source.get_extension().to_lower() != "txt":
		return

	var bytes := FileAccess.get_file_as_bytes(source)
	var file := FileAccess.open(destination, FileAccess.WRITE)
	if file:
		file.store_buffer(bytes)
		file.close()
