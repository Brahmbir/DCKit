extends "../../../ui_base_class/logger_comp_base.gd"

signal unhandled_meta_clicked(meta: Variant)

enum Menu {
	OPEN = 1,
	SHOW_IN_FOLDER,
	COPY_META,
	COPY_META_TEXT,
	COPY_STYLED,
	COPY_PLAIN,
	SELECT_ALL,
	CLEAR,
	AUTOSCROLL,
}

enum MetaKind {
	NONE,
	URL,
	PATH,
	CUSTOM,
}

const META_NOUN := { MetaKind.URL: "link", MetaKind.PATH: "path", MetaKind.CUSTOM: "meta" }
const MD_TAGS := {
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

const SYMBOL_MAP := {
	"OK": "✓",
	"FAIL": "X",
	"ERROR": "X",
	"WARN": "!",
	"INFO": "i",
	"HELP": "?",
	"DEBUG": "D",
	"CMD": ">",
	"SYS": "-",
}

const MAX_LINK_TEXTS := 2000
const _LB := "\uE000"
const _RB := "\uE001"

## When the log reaches this many lines, the oldest [member trim_lines] are dropped.
@export var max_lines: int = 1500
@export var trim_lines: int = 650

@export var menu: PopupMenu

@export var icon_checked: Texture2D = preload("../../../../assets/images/checked.svg")
@export var icon_unchecked: Texture2D = preload("../../../../assets/images/unchecked.svg")
@export var _label: RichTextLabel

var COLOR_MAP := { }

const _TAGS := {
	"OK": "success",
	"FAIL": "danger",
	"WARN": "warning",
	"ERROR": "danger",
	"INFO": "info",
	"CMD": "primary_soft",
	"HELP": "text_muted",
	"SYS": "text_muted",
	"muted": "text_muted",
	"plain": "text",
}

var _menu_meta: Variant = null
var _bbtag_re := RegEx.create_from_string(
	"\\[/?(?:color|bgcolor|fgcolor|font|font_size|outline_size|outline_color|u|url|img|hint|center|left|right|fill|indent|p|ul|ol|table|cell|wave|shake|rainbow|tornado|fade|pulse)(?:[= ][^\\]]*)?\\]"
)
var _hover_meta: Variant = null
## url -> visible text, so "Copy link text" works (RichTextLabel can't report the text under a meta).
var _link_texts := { }
## One record per log entry: { start: index of its first paragraph, bbcode: source markup }.
var _entries: Array = []
var _link_re := RegEx.create_from_string("\\[url=([^\\]]+)\\](.*?)\\[/url\\]")
var _tag_re := RegEx.create_from_string("\\[[^\\]]*\\]")


func _enter_tree() -> void:
	_ensure_label()
	_attach()


func _ready() -> void:
	_refresh_colors()
	if not _label:
		_DCKitNS.error("RichLogLabel._ready()", "_label is null")
		return
	_setup_menu()


func _refresh_colors() -> void:
	for k in _TAGS:
		COLOR_MAP[k] = get_theme_color(_TAGS[k], "DCKit")


func _exit_tree() -> void:
	_detach()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_refresh_colors()


func set_colour_map(data := { }):
	COLOR_MAP = data
	return


func _get_icon_width() -> int:
	return _DCKitNS.UI.mobile_layout.get_scales().em_font(12)


func _ensure_label() -> void:
	if _label:
		return
	_label = RichTextLabel.new()
	_label.name = "simple_log_viewer"
	_label.bbcode_enabled = true
	_label.scroll_following = true
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.context_menu_enabled = false
	_label.selection_enabled = true
	_label.fit_content = false
	_label.focus_mode = Control.FOCUS_ACCESSIBILITY
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.theme_type_variation = &"Logger_RichTextLabel"
	add_child(_label)


func _append_entry(entry: _DCKitNS.Core.Tracer.LogEntry) -> void:
	_entries.append(
		{ "start": maxi(_label.get_paragraph_count() - 1, 0), "bbcode": _entry_bbcode(entry) }
	)
	_render_entry(entry)
	_label.add_text("\n")
	_trim_if_needed()


func _trim_if_needed() -> void:
	if _label.get_paragraph_count() < max_lines:
		return
	# Every removal normally invalidates and reflows the whole label, which is a visible hitch for
	# hundreds in a row. Skip that for all but the last one, so the label reflows once.
	var count := mini(trim_lines, max_lines)
	for i in count:
		_label.remove_paragraph(0, i < count - 1)
	# Paragraph indices shift by exactly the number removed (no character arithmetic involved).
	for e in _entries:
		e.start -= count
	while _entries.size() > 1 and _entries[1].start <= 0:
		_entries.pop_front()


func _on_cleared() -> void:
	_label.clear()
	_entries.clear()
	_link_texts.clear()


# Rendering
func _render_entry(entry: _DCKitNS.Core.Tracer.LogEntry) -> void:
	_render_badge(entry.tag)
	if entry.kind == "SYSTEM" or entry.level == "HELP":
		_label.push_color(COLOR_MAP.get("muted", Color.WHITE))
	if entry.level == "HELP":
		_label.push_italics()
	# Commands are raw user input: shown exactly as typed, never parsed.
	if entry.kind == "COMMAND":
		_label.add_text(entry.content)
	else:
		_render_body(entry.content)


func _render_body(text: String) -> void:
	# Raw text is fed straight to the RichTextLabel's own bbcode parser.
	# pop_all() guarantees that any tag left open by malformed/unbalanced
	# markup in this entry cannot bleed into the next entry's styling.
	_collect_links(text)
	_label.append_text(text)
	_label.pop_all()


func _render_badge(level: String, details: String = "") -> void:
	if level.is_empty():
		return
	var hinted := not details.is_empty()
	if hinted:
		_label.push_hint(details)
	_label.push_color(COLOR_MAP.get(level, COLOR_MAP.get("muted", Color.WHITE)))
	_label.add_text("[%s]" % SYMBOL_MAP.get(level, "-"))
	_label.pop() # color
	if hinted:
		_label.pop() # hint
	_label.add_text(" ")


# Context menu
func _setup_menu() -> void:
	_label.context_menu_enabled = false # replaced by our own menu
	_label.meta_hover_started.connect(
		func(meta):
			_hover_meta = meta,
	)
	_label.meta_hover_ended.connect(
		func(_meta):
			_hover_meta = null,
	)
	_label.gui_input.connect(_on_label_gui_input)

	if not menu:
		menu = PopupMenu.new()
		_label.add_child(menu)
	# Embedded popups draw below the dock's CanvasLayer, so prefer a native window. Platforms without
	# native subwindows (mobile, web) must stay embedded.
	menu.force_native = DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS)
	menu.transparent = false
	menu.id_pressed.connect(_on_menu_id)

	_label.meta_clicked.connect(_on_meta_clicked)


## Stable string for any meta. [url={"a":1}] and [url=5] reach us as Dictionary/float, not String.
func _meta_key(meta: Variant) -> String:
	return meta if typeof(meta) == TYPE_STRING else JSON.stringify(meta)


func _classify(meta: Variant) -> MetaKind:
	if meta == null:
		return MetaKind.NONE
	if typeof(meta) != TYPE_STRING:
		return MetaKind.CUSTOM
	var s: String = meta
	if s.is_empty():
		return MetaKind.NONE
	if s.begins_with("http://") or s.begins_with("https://"):
		return MetaKind.URL
	if _is_path(s):
		return MetaKind.PATH
	return MetaKind.CUSTOM


func _is_path(s: String) -> bool:
	if not (s.is_absolute_path() or s.begins_with("file://")):
		return false
	var g := _to_global(s)
	return FileAccess.file_exists(g) or DirAccess.dir_exists_absolute(g)


func _to_global(path: String) -> String:
	if path.begins_with("file://"):
		path = path.trim_prefix("file://")
		if path.length() > 2 and path[0] == "/" and path[2] == ":":
			path = path.substr(1)
	return ProjectSettings.globalize_path(path)


func _open_modifier_down() -> bool:
	return Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)


func _on_meta_clicked(meta: Variant) -> void:
	if _classify(meta) == MetaKind.CUSTOM or _open_modifier_down():
		_activate_meta(meta)


func _activate_meta(meta: Variant) -> void:
	match _classify(meta):
		MetaKind.URL:
			OS.shell_open(str(meta))
		MetaKind.PATH:
			OS.shell_open(_to_global(str(meta)))
		MetaKind.CUSTOM:
			unhandled_meta_clicked.emit(meta)


func _on_label_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_open_menu()
		_label.accept_event()


func _open_menu() -> void:
	menu.clear()
	_menu_meta = _hover_meta
	var kind := _classify(_menu_meta)
	if kind != MetaKind.NONE:
		_add_meta_items(kind)
		menu.add_separator()
	if _has_selection():
		menu.add_item("Copy", Menu.COPY_PLAIN)
		menu.add_item("Copy as MD", Menu.COPY_STYLED) # Copy as markdown

	menu.add_item("Select all", Menu.SELECT_ALL)
	menu.add_separator()
	menu.add_item("Clear", Menu.CLEAR)

	menu.add_item("Auto-scroll", Menu.AUTOSCROLL)
	var idx := menu.get_item_index(Menu.AUTOSCROLL)
	menu.set_item_icon(idx, icon_checked if _label.scroll_following else icon_unchecked)
	menu.reset_size()
	# Native popups need real screen coordinates; embedded ones use the viewport's own.
	var pos := (
		DisplayServer.mouse_get_position()
		if menu.force_native
		else Vector2i(_label.get_viewport().get_mouse_position())
	)
	menu.popup(Rect2i(pos, Vector2i.ZERO))


func _add_meta_items(kind: MetaKind) -> void:
	var meta := _meta_key(_menu_meta)
	match kind:
		MetaKind.URL:
			menu.add_item("Open link", Menu.OPEN)
		MetaKind.PATH:
			var is_dir := DirAccess.dir_exists_absolute(_to_global(meta))
			menu.add_item("Open folder" if is_dir else "Open file", Menu.OPEN)
			menu.add_item("Show in folder", Menu.SHOW_IN_FOLDER)
		MetaKind.CUSTOM:
			menu.add_item("Activate", Menu.OPEN)
	var noun: String = META_NOUN[kind]
	menu.add_item("Copy " + noun, Menu.COPY_META)
	var text: String = _link_texts.get(meta, "")
	if not text.is_empty() and text != meta:
		menu.add_item("Copy %s text" % noun, Menu.COPY_META_TEXT)


func _on_menu_id(id: int) -> void:
	match id:
		Menu.OPEN:
			_activate_meta(_menu_meta)
		Menu.SHOW_IN_FOLDER:
			OS.shell_show_in_file_manager(_to_global(str(_menu_meta)))
		Menu.COPY_META:
			DisplayServer.clipboard_set(_meta_key(_menu_meta))
		Menu.COPY_META_TEXT:
			DisplayServer.clipboard_set(_link_texts.get(_meta_key(_menu_meta), ""))
		Menu.COPY_STYLED:
			DisplayServer.clipboard_set(_get_styled_text())
		Menu.COPY_PLAIN:
			DisplayServer.clipboard_set(_get_plain_text())
		Menu.SELECT_ALL:
			_label.select_all()
		Menu.CLEAR:
			var logger := _get_logger()
			if logger:
				logger.clear() # emits cleared -> _on_cleared, keeps other views in sync
			else:
				_on_cleared()
		Menu.AUTOSCROLL:
			_label.scroll_following = not _label.scroll_following


func _has_selection() -> bool:
	return not _label.get_selected_text().is_empty()


func _bbcode_to_markdown(bbcode: String) -> String:
	var s := bbcode
	for tag in MD_TAGS:
		s = s.replace(tag, MD_TAGS[tag])
	s = _link_re.sub(s, _LB + "$2" + _RB + "($1)", true)
	s = _bbtag_re.sub(s, "", true)
	return s.replace(_LB, "[").replace(_RB, "]")


func _get_plain_text() -> String:
	return _label.get_selected_text() if _has_selection() else _label.get_parsed_text()


## BBCode of the selected entries (whole entries, not partial lines), or of everything.
func _get_styled_text() -> String:
	var out := PackedStringArray()
	var all := not _has_selection()
	var from := _label.get_character_paragraph(_label.get_selection_from())
	var last_char := maxi(_label.get_selection_to() - 1, _label.get_selection_from())
	var to := _label.get_character_paragraph(last_char)
	for i in _entries.size():
		var start: int = _entries[i].start
		var end: int = _entries[i + 1].start - 1 if i + 1 < _entries.size() else _label.get_paragraph_count()
		if all or (end >= from and start <= to):
			out.append(_bbcode_to_markdown(_entries[i].bbcode))
	return "\n".join(out)


# BBCode mirror of _render_entry, kept for "Copy with style".
func _entry_bbcode(entry: _DCKitNS.Core.Tracer.LogEntry) -> String:
	var muted: Color = COLOR_MAP.get("muted", Color.WHITE)
	var out := ""
	if not entry.tag.is_empty():
		var col: Color = COLOR_MAP.get(entry.tag, muted)
		out = "[color=#%s][lb]%s][/color] " % [col.to_html(false), SYMBOL_MAP.get(entry.tag, "-")]
	var body: String = entry.content.replace("[", "[lb]") if entry.kind == "COMMAND" else entry.content
	if entry.level == "HELP":
		body = "[i]%s[/i]" % body
	if entry.kind == "SYSTEM" or entry.level == "HELP":
		body = "[color=#%s]%s[/color]" % [muted.to_html(false), body]
	return out + body


func _collect_links(text: String) -> void:
	if _link_texts.size() > MAX_LINK_TEXTS:
		_link_texts.clear()
	for m in _link_re.search_all(text):
		var url := m.get_string(1).strip_edges().lstrip("\"'").rstrip("\"'")
		var parsed: Variant = JSON.parse_string(url) # same JSON-or-string rule the label applies to metas
		_link_texts[_meta_key(parsed if parsed != null else url)] = _tag_re.sub(
			m.get_string(2),
			"",
			true,
		)
