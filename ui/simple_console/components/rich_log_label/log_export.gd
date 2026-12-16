extends RefCounted
## BBCode to markdown, for "Copy as MD". No state, no nodes.

# Private-use characters stand in for literal brackets while tags are rewritten.
const _LB := "\uE000"
const _RB := "\uE001"

const TAGS := {
	"[lb]": _LB,
	"[rb]": _RB,
	"[b]": "**",
	"[/b]": "**",
	"[i]": "*",
	"[/i]": "*",
	"[s]": "~~",
	"[/s]": "~~",
	"[code]": "`",
	"[/code]": "`",
}

static var _link_re := RegEx.create_from_string("\\[url=([^\\]]+)\\](.*?)\\[/url\\]")
static var _tag_re := RegEx.create_from_string(
	"\\[/?(?:color|bgcolor|fgcolor|font|font_size|outline_size|outline_color|u|url|img|hint|center|left|right|fill|indent|p|ul|ol|table|cell|wave|shake|rainbow|tornado|fade|pulse)(?:[= ][^\\]]*)?\\]"
)


static func to_markdown(bbcode: String) -> String:
	var s := bbcode
	for tag in TAGS:
		s = s.replace(tag, TAGS[tag])
	s = _link_re.sub(s, _LB + "$2" + _RB + "($1)", true)
	s = _tag_re.sub(s, "", true)
	return s.replace(_LB, "[").replace(_RB, "]")
