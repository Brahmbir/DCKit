extends RefCounted

signal entry_added(entry: LogEntry)
signal cleared

const LogFileWriter := preload("./log_file_writer.gd")

# Higher = more severe. HELP counts as INFO.
const _SEVERITY: Dictionary = {
	"OK": _DCKitSetting.LoggerPrintThershold.OK,
	"INFO": _DCKitSetting.LoggerPrintThershold.INFO,
	"HELP": _DCKitSetting.LoggerPrintThershold.INFO,
	"WARN": _DCKitSetting.LoggerPrintThershold.WARN,
	"FAIL": _DCKitSetting.LoggerPrintThershold.FAIL,
	"ERROR": _DCKitSetting.LoggerPrintThershold.ERROR,
}

const _BBCODE_TAGS: PackedStringArray = [
	"table",
	"cell",
	"b",
	"i",
	"u",
	"s",
	"code",
	"char",
	"p",
	"br",
	"hr",
	"center",
	"left",
	"right",
	"fill",
	"indent",
	"url",
	"hint",
	"img",
	"font",
	"font_size",
	"dropcap",
	"opentype_features",
	"lang",
	"color",
	"bgcolor",
	"fgcolor",
	"outline_size",
	"outline_color",
	"ul",
	"ol",
	"lb",
	"rb",
	"lrm",
	"rlm",
	"lre",
	"rle",
	"lro",
	"rlo",
	"pdf",
	"alm",
	"lri",
	"rli",
	"fsi",
	"pdi",
	"zwj",
	"zwnj",
	"wj",
	"shy",
]

var print_threshold: String = _DCKitSetting.LoggerPrintThershold.find_key(
	_DCKitSetting.get_logging_print_threshold()
)

var _file_writer := LogFileWriter.new()


func _init() -> void:
	_file_writer.configure(
		_DCKitSetting.get_logging_directory(),
		_DCKitSetting.get_logging_max_session_files(),
		_DCKitSetting.get_logging_enabled(),
	)


func open_session() -> void:
	_file_writer.open_session()


# Write API. `details` is optional short context (tooltip + log file, cut to
# LogEntry.DETAILS_LIMIT). The executor passes its breadcrumb here.
func simple_print(text: String) -> void:
	_add("LOG", "", text)


func log_command(raw: String, details: String = "") -> void:
	_add("COMMAND", "INFO", raw, details)


func log_system(message: String, details: String = "") -> void:
	_add("SYSTEM", "INFO", message, details)


func log_result(result: DCResult, details: String = "") -> void:
	_add("RESULT", "OK" if result.success else "FAIL", result.log_text(), details)


func info(msg: String, details: String = "") -> void:
	_add("LOG", "INFO", msg, details)


func warn(msg: String, details: String = "") -> void:
	_add("LOG", "WARN", msg, details)


func error(msg: String, details: String = "") -> void:
	_add("LOG", "ERROR", msg, details)


func help(msg: String, details: String = "") -> void:
	_add("LOG", "HELP", msg, details)


func clear() -> void:
	cleared.emit()


func _add(kind: String, level: String, body: String, details: String = "") -> void:
	var entry := LogEntry.new(kind, level, body, details)
	var line := entry.format_line()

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

	static var _bbcode: RegEx
	static var _img: RegEx
	static var _url_named: RegEx
	static var _url_bare: RegEx
	static var _table: RegEx
	static var _cell: RegEx
	static var _list_open: RegEx
	static var _list_close: RegEx

	var kind: String # COMMAND | SYSTEM | RESULT | LOG
	var level: String # INFO | OK | FAIL | WARN | ERROR | HELP
	var content: String # raw input / event message / result text / bbcode string
	var details: String # short extra context (breadcrumb, caller note), ≤ DETAILS_LIMIT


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


	# Text for the log file / Godot console.
	#  - COMMAND: verbatim, the user must see exactly what they typed.
	#  - Data tags: url/img use markdown syntax, tables become plain `| a | b |` rows
	#    (no header delimiter), lists start/end on their own line.
	#  - Style tags are stripped. Anything that is not a known tag stays as typed.
	func to_plain_text() -> String:
		if kind == "COMMAND":
			return content
		if _bbcode == null:
			_bbcode = RegEx.create_from_string(
				"\\[/?(?:%s)(?:[= ][^\\]]*)?\\]" % "|".join(_BBCODE_TAGS)
			)
			_img = RegEx.create_from_string("(?s)\\[img(?:[= ][^\\]]*)?\\](.*?)\\[/img\\]")
			_url_named = RegEx.create_from_string("(?s)\\[url=([^\\]]*)\\](.*?)\\[/url\\]")
			_url_bare = RegEx.create_from_string("(?s)\\[url\\](.*?)\\[/url\\]")
			_table = RegEx.create_from_string("(?s)\\[table(?:=(\\d+))?[^\\]]*\\](.*?)\\[/table\\]")
			_list_open = RegEx.create_from_string("(?<=[^\\n])\\[(?:ul|ol)(?:[= ][^\\]]*)?\\]")
			_list_close = RegEx.create_from_string("\\[/(?:ul|ol)\\](?!\\n|$)")
			_cell = RegEx.create_from_string("(?s)\\[cell[^\\]]*\\](.*?)\\[/cell\\]")
		var text := _img.sub(content, "![image]($1)", true)
		text = _url_named.sub(text, "[$2]($1)", true)
		text = _url_bare.sub(text, "$1", true)
		text = _tables_to_markdown(text)
		# Lists: no bullets, just make sure the block starts and ends on its own line.
		text = _list_open.sub(text, "\n", true)
		text = _list_close.sub(text, "\n", true)
		# [lb]/[rb] are escapes for literal brackets: keep them out of the strip.
		text = text.replace("[lb]", "\u0001").replace("[rb]", "\u0002")
		text = _bbcode.sub(text, "", true)
		return text.replace("\u0001", "[").replace("\u0002", "]")


	func _tables_to_markdown(text: String) -> String:
		var out := ""
		var pos := 0
		for m in _table.search_all(text):
			out += text.substr(pos, m.get_start() - pos)
			pos = m.get_end()
			var cols := maxi(int(m.get_string(1)), 1)
			var cells: Array[String] = []
			for c in _cell.search_all(m.get_string(2)):
				cells.append(c.get_string(1).replace("\n", " ").replace("|", "\\|"))
			out += "\n"
			for i in range(0, cells.size(), cols):
				var row := cells.slice(i, i + cols)
				while row.size() < cols:
					row.append("")
				out += "| " + " | ".join(row) + " |\n"
		return out + text.substr(pos)


	var tag: String # badge text: CMD | SYS | the level. "" for plain prints.
