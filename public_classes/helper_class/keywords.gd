# keywords.gd
# The bare words the command language reads as values instead of text, in one place. The lexer,
# parser, autocomplete, analyzer and the type writer all take them from here.
extends RefCounted

const TRUE := "true"
const FALSE := "false"
const NULL := "null"
const INF_WORD := "inf"
const NEG_INF := "-inf"
const NAN_WORD := "nan"

## Words that lex as plain words but are values (inf, -inf and nan lex as numbers).
const WORDS := [TRUE, FALSE, NULL]
const BOOLS := [TRUE, FALSE]
const FLOATS := [INF_WORD, NEG_INF, NAN_WORD]
## Every keyword: text equal to one of these must be quoted to stay text.
const ALL := [TRUE, FALSE, NULL, INF_WORD, NEG_INF, NAN_WORD]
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


## true / false for the words, null for anything else.
static func bool_of(text: String) -> Variant:
	match text:
		TRUE:
			return true
		FALSE:
			return false
	return null


## The float a word stands for: inf, -inf, +inf, nan (sign included); null for anything else.
static func float_of(text: String) -> Variant:
	match text.lstrip("+-"):
		INF_WORD:
			return -INF if text.begins_with("-") else INF
		NAN_WORD:
			return NAN
	return null


## "nan", "inf" or "-inf" for a float without digits, "" for an ordinary number.
static func float_word(f: float) -> String:
	if is_nan(f):
		return NAN_WORD
	if is_inf(f):
		return INF_WORD if f > 0.0 else NEG_INF
	return ""


# Reusable: tooltips, logs, anywhere BBCode must become readable text.
#  - Data tags: url/img use markdown syntax, tables become plain `| a | b |` rows,
#    lists start/end on their own line.
#  - Style tags are stripped. Anything that is not a known tag (e.g. "list[0]") stays as typed.
static func plain_text(text: String) -> String:
	if not "[" in text: # most log entries have no tags
		return text
	if _bbcode == null:
		_bbcode = RegEx.create_from_string(
			"\\[/?(?:%s)(?:[= ][^\\[\\]]*)?\\]" % "|".join(_BBCODE_TAGS)
		)
		_img = RegEx.create_from_string(
			"(?s)\\[img(?:[= ][^\\[\\]]*)?\\]((?:(?!\\[img).)*?)\\[/img\\]"
		)
		_url_named = RegEx.create_from_string(
			"(?s)\\[url=([^\\[\\]]*)\\]((?:(?!\\[url).)*?)\\[/url\\]"
		)
		_url_bare = RegEx.create_from_string("(?s)\\[url\\]((?:(?!\\[url).)*?)\\[/url\\]")
		_table = RegEx.create_from_string(
			"(?s)\\[table(?:=(\\d+))?[^\\[\\]]*\\]((?:(?!\\[table).)*?)\\[/table\\]"
		)

		_list_open = RegEx.create_from_string("(?<=[^\\n])\\[(?:ul|ol)(?:[= ][^\\[\\]]*)?\\]")
		_list_close = RegEx.create_from_string("\\[/(?:ul|ol)\\](?!\\n|$)")
		_cell = RegEx.create_from_string("(?s)\\[cell[^\\[\\]]*\\]((?:(?!\\[cell).)*?)\\[/cell\\]")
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
