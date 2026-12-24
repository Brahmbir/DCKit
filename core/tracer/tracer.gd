## The console's log: keeps the latest entries for the UI, writes each one to the session file, and prints
## those at or above `print_threshold` to the Godot console.
extends RefCounted

## A new entry was logged.
signal entry_added(entry: LogEntry)
## The buffer was emptied.
signal cleared

const LogFileWriter := preload("./log_file_writer.gd")

## Entries kept for the UI to replay when the console opens.
const BUFFER_LIMIT := 170

# Level name -> severity; higher = more severe.
const _SEVERITY := _DCKitSetting.LoggerPrintThreshold

## Lowest level (HELP, OK, INFO, WARN, FAIL, ERROR) that is also printed to the Godot console.
var print_threshold: String = _DCKitSetting.LoggerPrintThreshold.find_key(
	_DCKitSetting.get_logging_print_threshold()
)
var _buffer: Array[LogEntry] = []

var _file_writer := LogFileWriter.new()


func _init() -> void:
	_file_writer.configure(
		_DCKitSetting.get_logging_directory(),
		_DCKitSetting.get_logging_max_session_files(),
		_DCKitSetting.get_logging_enabled(),
	)


## A copy of the buffered entries, oldest first.
func get_entries() -> Array[LogEntry]:
	return _buffer.duplicate()


## Starts this run's log file.
func open_session() -> void:
	_file_writer.open_session()


# Write API. `details` is optional short context (tooltip + log file, cut to
# LogEntry.DETAILS_LIMIT). The executor passes its breadcrumb here.
func simple_print(text: String) -> void:
	_add("LOG", "", DCResult.escape(text))


func log_command(raw: String, details: String = "") -> void:
	_add("COMMAND", "INFO", raw, details)


func log_system(message: String, details: String = "") -> void:
	_add("SYSTEM", "INFO", message, details)


func log_result(result: DCResult, details: String = "") -> void:
	_add("RESULT", "OK" if result.success else "FAIL", result.display_text(), details)


func info(msg: Variant, details: String = "") -> void:
	_add("LOG", "INFO", DCResult.escape(str(msg)), details)


func warn(msg: Variant, details: String = "") -> void:
	_add("LOG", "WARN", DCResult.escape(str(msg)), details)


func error(msg: Variant, details: String = "") -> void:
	_add("LOG", "ERROR", DCResult.escape(str(msg)), details)


func help(msg: Variant, details: String = "") -> void:
	_add("LOG", "HELP", DCResult.escape(str(msg)), details)


## The only log call that reads BBCode. Never pass it untrusted text unescaped.
func rich(bbcode: String, details: String = "", level: String = "INFO") -> void:
	_add("LOG", level, bbcode, details)


func clear() -> void:
	_buffer.clear()
	cleared.emit()


func _add(kind: String, level: String, body: String, details: String = "") -> void:
	var entry := LogEntry.new(kind, level, body, details)
	var line := entry.format_line()

	if not level.is_empty(): # live-only prints (the hint) are never replayed
		if _buffer.size() >= BUFFER_LIMIT:
			_buffer.pop_front()
		_buffer.append(entry)

	# HELP is contextual output for the user, not a log event: skip the file.
	if level != "HELP":
		_file_writer.append(line)
	_maybe_print(level, line)
	entry_added.emit(entry)


func _maybe_print(level: String, line: String) -> void:
	if _SEVERITY.get(level, 0) < _SEVERITY.get(print_threshold, 0):
		return
	match level:
		"ERROR":
			push_error(line)
		"WARN":
			push_warning(line)
		_:
			print(line)


# LOG ENTRY
class LogEntry extends RefCounted:
	const DETAILS_LIMIT: int = 100
	const _TAG_WIDTH: int = 5 # longest tag: ERROR

	var kind: String # COMMAND | SYSTEM | RESULT | LOG
	var level: String # INFO | OK | FAIL | WARN | ERROR | HELP
	var content: String # raw input / event message / result text / bbcode string
	var details: String # short extra context (breadcrumb, caller note), ≤ DETAILS_LIMIT

	var tag: String # badge text: CMD | SYS | the level. "" for plain prints.


	func _init(p_kind: String, p_level: String, p_content: String, p_details: String = "") -> void:
		kind = p_kind
		level = p_level
		content = p_content
		details = p_details
		if details.length() > DETAILS_LIMIT:
			details = details.left(DETAILS_LIMIT - 1) + "…"
		match kind:
			"COMMAND":
				tag = "CMD"
			"SYSTEM":
				tag = "SYS"
			_:
				tag = level


	# One readable line for the log file and the Godot console:
	#   TAG   text  [details]
	# Extra lines of multi-line text are indented under the text.
	func format_line() -> String:
		var text := to_plain_text()
		# Commands are logged exactly as typed: no whitespace cleanup either.
		if kind != "COMMAND":
			text = text.strip_edges(false, true).replace("\t", "  ")
		text = text.replace("\n", "\n" + " ".repeat(_TAG_WIDTH + 1))
		var line := "%-5s %s" % [tag if not tag.is_empty() else "LOG", text]
		if not details.is_empty():
			line += ("  " if not text.is_empty() else "") + "[%s]" % details
		return line.strip_edges(false, true)


	func to_plain_text() -> String:
		return content if kind == "COMMAND" else _DCKitNS.Keywords.plain_text(content)
