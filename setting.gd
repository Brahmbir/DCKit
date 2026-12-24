class_name _DCKitSetting
extends RefCounted

enum LoggerPrintThreshold {
	HELP = 0,
	OK = 1,
	INFO = 2,
	WARN = 3,
	FAIL = 4,
	ERROR = 5,
}

## Which quote character starts a template string without a prefix; the other quotes make plain strings.
## None (the default): only t"..." is a template.
enum TemplateQuote {
	NONE,
	DOUBLE,
	SINGLE,
	BACKTICK,
}

const SETTING_PATH = "addons/DCKit/"
const _TEMPLATE_QUOTE_HINT := "None:0,Double quote (\"):1,Single quote ('):2,Backtick (`):3"

static var _dirty := false

#region setting path
const CONSOLE_MODE = "console_mode"
const WINDOW_EDGE = "window_edge"
const DEFAULT_CANVAS_LAYER = "default_canvas_layer"

const BATCH_DIR = "batch_directory"
const BATCH_ALLOW_OUTSIDE_ROOT = "batch_allow_outside_root"

const DEFAULT_FONT_SCALE = "scale/default_font_scale"
const DEFAULT_SPACE_SCALE = "scale/default_space_scale"
const DEFAULT_LOGGER_FONT_SCALE = "scale/default_logger_font_scale"

const MAX_EXECUTION_DEPTH = "execution/max_depth"
const MAX_ARGUMENT_DEPTH = "execution/max_argument_depth"
const MAX_INPUT_LENGTH = "execution/max_input_length"
const MAX_PARAM_SLOTS = "commands/max_param_slots"

const TEMPLATE_QUOTE = "syntax/template_quote"

const ENABLED_IN_RELEASE = "export/enable_in_release"

## Log files contain commands exactly as typed, including any passwords or tokens.
const LOGGING_ENABLED = "logging/enabled"
const LOGGING_DIRECTORY = "logging/directory"
const LOGGING_MAX_SESSION_FILES = "logging/max_session_files"
const LOGGING_PRINT_THRESHOLD = "logging/print_threshold"

## Saved history contains commands exactly as typed, including any passwords or tokens.
const HISTORY_ENABLED = "cmd_history/enabled"
const HISTORY_DIRECTORY = "cmd_history/directory"
const HISTORY_LIMIT = "cmd_history/limit"

const MODULES_UTILITY = "modules/utility"
const MODULES_LOGIC = "modules/logic"
const MODULES_MATH = "modules/math"
const MODULES_STRING = "modules/string"
const MODULES_BATCH = "modules/batch"
const MODULES_SYSTEM = "modules/system"

const FEEDBACK_INFO_PANEL = "feedback/info_panel"
const FEEDBACK_ERROR_PANEL = "feedback/error_panel"
const SIGNATURE_HELP_DEPTH = "feedback/signature_help_depth"
#endregion


#region Generic
static func get_setting(key: String, default_value: Variant) -> Variant:
	return ProjectSettings.get_setting(SETTING_PATH + key, default_value)


static func set_dckit_settings_as_internal(internal: bool) -> void:
	for property in ProjectSettings.get_property_list():
		var name: String = property.name
		if name.begins_with(SETTING_PATH):
			ProjectSettings.set_as_internal(name, internal)
	ProjectSettings.save()


static func register_dckit_settings():
	declare_setting(
		CONSOLE_MODE,
		DCUIConfig.ConsoleMode.DOCK,
		TYPE_INT,
		PROPERTY_HINT_ENUM,
		_enum_hint_string(DCUIConfig.ConsoleMode),
	)
	declare_setting(
		WINDOW_EDGE,
		DCUIConfig.WindowEdge.BOTTOM,
		TYPE_INT,
		PROPERTY_HINT_ENUM,
		_enum_hint_string(DCUIConfig.WindowEdge),
	)

	declare_setting(DEFAULT_CANVAS_LAYER, RenderingServer.CANVAS_ITEM_Z_MAX, TYPE_INT)

	declare_setting(MODULES_LOGIC, true, TYPE_BOOL)
	declare_setting(MODULES_MATH, true, TYPE_BOOL)
	declare_setting(MODULES_STRING, true, TYPE_BOOL)
	declare_setting(MODULES_UTILITY, true, TYPE_BOOL)
	declare_setting(MODULES_BATCH, true, TYPE_BOOL)
	declare_setting(MODULES_SYSTEM, true, TYPE_BOOL)

	declare_setting(BATCH_DIR, "res://batch_file", TYPE_STRING, PROPERTY_HINT_GLOBAL_DIR)
	# Off by default: bat only runs scripts inside the batch directory.
	declare_setting(BATCH_ALLOW_OUTSIDE_ROOT, false, TYPE_BOOL)

	declare_setting(
		DEFAULT_FONT_SCALE,
		1.0,
		TYPE_FLOAT,
		PROPERTY_HINT_RANGE,
		"0.5,3.0,0.05,suffix:x",
	)
	declare_setting(
		DEFAULT_SPACE_SCALE,
		1.0,
		TYPE_FLOAT,
		PROPERTY_HINT_RANGE,
		"0.5,3.0,0.05,suffix:x",
	)
	declare_setting(
		DEFAULT_LOGGER_FONT_SCALE,
		1.0,
		TYPE_FLOAT,
		PROPERTY_HINT_RANGE,
		"0.5,3.0,0.05,suffix:x",
	)

	declare_setting(FEEDBACK_INFO_PANEL, true, TYPE_BOOL)
	declare_setting(FEEDBACK_ERROR_PANEL, true, TYPE_BOOL)
	declare_setting(SIGNATURE_HELP_DEPTH, 3, TYPE_INT, PROPERTY_HINT_RANGE, "1,16,1")

	declare_setting(MAX_INPUT_LENGTH, 4096, TYPE_INT, PROPERTY_HINT_RANGE, "256,1048576,1")
	declare_setting(MAX_EXECUTION_DEPTH, 16, TYPE_INT, PROPERTY_HINT_RANGE, "1,32,1")
	declare_setting(MAX_ARGUMENT_DEPTH, 32, TYPE_INT, PROPERTY_HINT_RANGE, "1,128,1")
	declare_setting(MAX_PARAM_SLOTS, 32, TYPE_INT, PROPERTY_HINT_RANGE, "1,256,1")

	declare_setting(
		TEMPLATE_QUOTE,
		TemplateQuote.NONE,
		TYPE_INT,
		PROPERTY_HINT_ENUM,
		_TEMPLATE_QUOTE_HINT,
	)

	declare_setting(ENABLED_IN_RELEASE, false, TYPE_BOOL)

	declare_setting(LOGGING_ENABLED, true, TYPE_BOOL)
	declare_setting(LOGGING_DIRECTORY, "user://DCKit/logs", TYPE_STRING, PROPERTY_HINT_GLOBAL_DIR)
	declare_setting(LOGGING_MAX_SESSION_FILES, 5, TYPE_INT)
	declare_setting(
		LOGGING_PRINT_THRESHOLD,
		LoggerPrintThreshold.WARN,
		TYPE_INT,
		PROPERTY_HINT_ENUM,
		_enum_hint_string(LoggerPrintThreshold),
	)

	declare_setting(HISTORY_ENABLED, false, TYPE_BOOL)
	declare_setting(HISTORY_DIRECTORY, "user://DCKit", TYPE_STRING, PROPERTY_HINT_GLOBAL_DIR)
	declare_setting(HISTORY_LIMIT, 100, TYPE_INT, PROPERTY_HINT_RANGE, "20,400,1")

	if _dirty:
		ProjectSettings.save()
		_dirty = false


static func declare_setting(
	key: String,
	value: Variant,
	type: Variant.Type,
	hint: PropertyHint = PROPERTY_HINT_NONE,
	hint_str: String = "",
) -> void:
	if !ProjectSettings.has_setting(SETTING_PATH + key):
		ProjectSettings.set_setting(SETTING_PATH + key, value)
		_dirty = true

	ProjectSettings.set_initial_value(SETTING_PATH + key, value)
	ProjectSettings.set_as_basic(SETTING_PATH + key, true)
	ProjectSettings.add_property_info(
		{ "name": SETTING_PATH + key, "type": type, "hint": hint, "hint_string": hint_str }
	)


static func set_setting(key: String, value: Variant) -> void:
	ProjectSettings.set_setting(SETTING_PATH + key, value)
#endregion


#region console settings Getter
static func get_console_mode(
	default: DCUIConfig.ConsoleMode = DCUIConfig.ConsoleMode.DOCK
) -> DCUIConfig.ConsoleMode:
	return _get_enum_setting(CONSOLE_MODE, DCUIConfig.ConsoleMode, default)


static func get_window_edge(
	default: DCUIConfig.WindowEdge = DCUIConfig.WindowEdge.BOTTOM
) -> DCUIConfig.WindowEdge:
	return _get_enum_setting(WINDOW_EDGE, DCUIConfig.WindowEdge, default)


static func get_default_canvas_layer() -> int:
	return get_setting(DEFAULT_CANVAS_LAYER, RenderingServer.CANVAS_ITEM_Z_MAX)
#endregion


#region Feedback settings Getter
static func get_feedback_info_panel() -> bool:
	return get_setting(FEEDBACK_INFO_PANEL, true) as bool


static func get_feedback_error_panel() -> bool:
	return get_setting(FEEDBACK_ERROR_PANEL, true) as bool


static func get_signature_help_depth() -> int:
	return clampi(get_setting(SIGNATURE_HELP_DEPTH, 3) as int, 1, 16)
#endregion


#region Modules setting Getter
static func is_module_enabled(key: String) -> bool:
	return get_setting(key, true) as bool
#endregion


#region Batch Directory setting Getter
static func get_batch_directory() -> String:
	return get_setting(BATCH_DIR, "res://batch_file") as String


static func get_batch_allow_outside_root() -> bool:
	return get_setting(BATCH_ALLOW_OUTSIDE_ROOT, false) as bool
#endregion


#region UI settings Getter
static func get_default_font_scale() -> float:
	return clampf(get_setting(DEFAULT_FONT_SCALE, 1.0) as float, 0.5, 3.0)


static func get_default_space_scale() -> float:
	return clampf(get_setting(DEFAULT_SPACE_SCALE, 1.0) as float, 0.5, 3.0)


static func get_default_log_font_scale() -> float:
	return clampf(get_setting(DEFAULT_LOGGER_FONT_SCALE, 1.0) as float, 0.5, 3.0)
#endregion


#region Execution settings Getter
static func get_max_execution_depth() -> int:
	return clampi(get_setting(MAX_EXECUTION_DEPTH, 16) as int, 1, 32)


static func get_max_argument_depth() -> int:
	return clampi(get_setting(MAX_ARGUMENT_DEPTH, 32) as int, 1, 128)


static func get_max_input_length() -> int:
	return clampi(get_setting(MAX_INPUT_LENGTH, 4096) as int, 256, 1048576)


static func get_max_param_slots() -> int:
	return clampi(get_setting(MAX_PARAM_SLOTS, 32) as int, 1, 256)
#endregion


#region Syntax setting Getter
static func get_template_quote(default: TemplateQuote = TemplateQuote.NONE) -> TemplateQuote:
	return _get_enum_setting(TEMPLATE_QUOTE, TemplateQuote, default)


## The character code of the quote that starts a template string, or -1 when no quote does.
static func get_template_quote_char() -> int:
	match get_template_quote():
		TemplateQuote.DOUBLE:
			return KEY_QUOTEDBL
		TemplateQuote.SINGLE:
			return KEY_APOSTROPHE
		TemplateQuote.BACKTICK:
			return KEY_QUOTELEFT
	return -1
#endregion


#region Export setting Getter
static func get_enabled_in_release() -> bool:
	return get_setting(ENABLED_IN_RELEASE, false) as bool
#endregion


#region Logging settings Getter
static func get_logging_enabled() -> bool:
	return get_setting(LOGGING_ENABLED, true) as bool


static func get_logging_directory() -> String:
	return get_setting(LOGGING_DIRECTORY, "user://DCKit/logs") as String


static func get_logging_max_session_files() -> int:
	return maxi(get_setting(LOGGING_MAX_SESSION_FILES, 5), 0) as int


static func get_logging_print_threshold(
	default: LoggerPrintThreshold = LoggerPrintThreshold.WARN
) -> LoggerPrintThreshold:
	return _get_enum_setting(LOGGING_PRINT_THRESHOLD, LoggerPrintThreshold, default)
#endregion


#region History settings Getter
static func get_history_enabled() -> bool:
	return get_setting(HISTORY_ENABLED, false) as bool


static func get_history_limit() -> int:
	return clampi(get_setting(HISTORY_LIMIT, 100) as int, 20, 400)


static func get_history_directory() -> String:
	return get_setting(HISTORY_DIRECTORY, "user://DCKit") as String
#endregion


static func _enum_hint_string(obj):
	var parts := []
	for key in obj:
		parts.append("%s:%d" % [key, obj[key]])
	return ",".join(parts)


## Returns the stored value only if it is an int that exists in the enum, otherwise `default`.
static func _get_enum_setting(key: String, enum_dict: Dictionary, default: int) -> int:
	var value: Variant = get_setting(key, default)
	if typeof(value) == TYPE_INT and enum_dict.values().has(value):
		return value
	return default
