class_name _DCKitNS
extends RefCounted

const Core = preload("./core/_namespace.gd")
const Analyzer = preload("./core/analyzer/_namespace.gd")
const Executor = preload("./core/executor/_namespace.gd")

const Registries = preload("./core/registries/_namespace.gd")

const UI = preload("./ui/_namespace.gd")

const Keywords = preload("./public_classes/helper_class/keywords.gd")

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

static var _bbcode: RegEx
static var _img: RegEx
static var _url_named: RegEx
static var _url_bare: RegEx
static var _table: RegEx
static var _cell: RegEx
static var _list_open: RegEx
static var _list_close: RegEx


static func not_implemented(function_name: String) -> void:
	push_warning("'%s' is not implemented." % function_name)


# Reusable: tooltips, logs, anywhere BBCode must become readable text.
#  - Data tags: url/img use markdown syntax, tables become plain `| a | b |` rows,
#    lists start/end on their own line.
#  - Style tags are stripped. Anything that is not a known tag (e.g. "list[0]") stays as typed.
static func plain_text(text: String) -> String:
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
	text = _img.sub(text, "![image]($1)", true)
	text = _url_named.sub(text, "[$2]($1)", true)
	text = _url_bare.sub(text, "$1", true)
	text = _tables_to_markdown(text)
	text = _list_open.sub(text, "\n", true)
	text = _list_close.sub(text, "\n", true)
	# [lb]/[rb] are escapes for literal brackets: keep them out of the strip.
	text = text.replace("[lb]", "\u0001").replace("[rb]", "\u0002")
	text = _bbcode.sub(text, "", true)
	return text.replace("\u0001", "[").replace("\u0002", "]")


static func _tables_to_markdown(text: String) -> String:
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
