extends RefCounted
## What a link or meta in the log is, and how to act on it. No state, no nodes.

enum Kind {
	NONE,
	URL,
	PATH,
	CUSTOM,
}

const NOUN := { Kind.URL: "link", Kind.PATH: "path", Kind.CUSTOM: "meta" }
const MAX_LINK_TEXTS := 2000

static var _link_re := RegEx.create_from_string("\\[url=([^\\]]+)\\](.*?)\\[/url\\]")
static var _tag_re := RegEx.create_from_string("\\[[^\\]]*\\]")


## Stable string for any meta. [url={"a":1}] and [url=5] reach us as Dictionary/float, not String.
static func key(meta: Variant) -> String:
	return meta if typeof(meta) == TYPE_STRING else JSON.stringify(meta)


static func classify(meta: Variant) -> Kind:
	if meta == null:
		return Kind.NONE
	if typeof(meta) != TYPE_STRING:
		return Kind.CUSTOM
	var s: String = meta
	if s.is_empty():
		return Kind.NONE
	if s.begins_with("http://") or s.begins_with("https://"):
		return Kind.URL
	if is_path(s):
		return Kind.PATH
	return Kind.CUSTOM


static func is_path(s: String) -> bool:
	# No network shares: even the exists check can contact the server.
	if (
		s.replace("\\", "/").begins_with("//")
		or (s.begins_with("file://") and not s.begins_with("file:///"))
	):
		return false
	if not (s.is_absolute_path() or s.begins_with("file://")):
		return false
	var g := to_global(s)
	return FileAccess.file_exists(g) or DirAccess.dir_exists_absolute(g)


static func to_global(path: String) -> String:
	if path.begins_with("file://"):
		path = path.trim_prefix("file://")
		if path.length() > 2 and path[0] == "/" and path[2] == ":":
			path = path.substr(1)
	return ProjectSettings.globalize_path(path)


## Opens a URL or path. Returns false for a custom meta, which only the owner can handle.
static func open(meta: Variant) -> bool:
	match classify(meta):
		Kind.URL:
			OS.shell_open(str(meta))
		Kind.PATH:
			OS.shell_show_in_file_manager(to_global(str(meta)), false) # reveal, never launch
		_:
			return false
	return true


## Records url -> visible text from [url=..]text[/url], so "Copy link text" works
## (RichTextLabel can't report the text under a meta).
static func collect_links(bbcode: String, into: Dictionary) -> void:
	if into.size() > MAX_LINK_TEXTS:
		into.clear()
	for m in _link_re.search_all(bbcode):
		var url := m.get_string(1).strip_edges().lstrip("\"'").rstrip("\"'")
		var parsed: Variant = JSON.parse_string(url) # same JSON-or-string rule the label applies to metas
		into[key(parsed if parsed != null else url)] = _tag_re.sub(m.get_string(2), "", true)
