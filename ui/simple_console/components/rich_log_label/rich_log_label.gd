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

const LogMeta := preload("./log_meta.gd")
const LogExport := preload("./log_export.gd")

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

## When the log reaches this many lines, the oldest [member trim_lines] are dropped.
@export var max_lines: int = 1500
@export var trim_lines: int = 650

@export var menu: PopupMenu

@export var icon_checked: Texture2D = preload("../../../../assets/images/checked.svg")
@export var icon_unchecked: Texture2D = preload("../../../../assets/images/unchecked.svg")
@export var _label: RichTextLabel

## theme role per badge tag / style; resolved into _colors on every theme change.
const TAG_ROLES := {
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

## Never rebuilds the log: lines already written keep their colours, new lines use these.
var _colors := { }
var _menu_meta: Variant = null
var _hover_meta: Variant = null
## url -> visible text, see LogMeta.collect_links.
var _link_texts := { }
## One record per log entry: { start: index of its first paragraph, bbcode: source markup }.
var _entries: Array = []


func _enter_tree() -> void:
	_refresh_colors()
	_ensure_label()
	_attach()


func _ready() -> void:
	if not _label:
		_DCKitNS.error("RichLogLabel._ready()", "_label is null")
		return
	_setup_menu()


func _refresh_colors() -> void:
	for k in TAG_ROLES:
		_colors[k] = get_theme_color(TAG_ROLES[k], "DCKit")


func _exit_tree() -> void:
	_detach()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_refresh_colors()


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
	var bbcode := _entry_bbcode(entry)
	_entries.append({ "start": maxi(_label.get_paragraph_count() - 1, 0), "bbcode": bbcode })
	if entry.kind != "COMMAND":
		LogMeta.collect_links(entry.content, _link_texts)
	_label.append_text(bbcode)
	_label.pop_all() # a tag left open by malformed markup must not bleed into the next entry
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


# The one place that decides how an entry looks; the label renders it and "Copy as MD" reuses it.
func _entry_bbcode(entry: _DCKitNS.Core.Tracer.LogEntry) -> String:
	var muted: Color = _colors.get("muted", Color.WHITE)
	var out := ""
	if not entry.tag.is_empty():
		var badge: Color = _colors.get(entry.tag, muted)
		out = "[color=#%s][lb]%s][/color] " % [badge.to_html(false), SYMBOL_MAP.get(entry.tag, "-")]
	# Commands are raw user input: shown exactly as typed, never parsed.
	var body: String = entry.content.replace("[", "[lb]") if entry.kind == "COMMAND" else entry.content
	if entry.level == "HELP":
		body = "[i]%s[/i]" % body
	if entry.kind == "SYSTEM" or entry.level == "HELP":
		body = "[color=#%s]%s[/color]" % [muted.to_html(false), body]
	return out + body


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


func _open_modifier_down() -> bool:
	return Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)


func _on_meta_clicked(meta: Variant) -> void:
	if LogMeta.classify(meta) == LogMeta.Kind.CUSTOM or _open_modifier_down():
		_activate_meta(meta)


func _activate_meta(meta: Variant) -> void:
	if not LogMeta.open(meta) and LogMeta.classify(meta) == LogMeta.Kind.CUSTOM:
		unhandled_meta_clicked.emit(meta)


func _on_label_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_open_menu()
		_label.accept_event()


func _open_menu() -> void:
	menu.clear()
	_menu_meta = _hover_meta
	var kind := LogMeta.classify(_menu_meta)
	if kind != LogMeta.Kind.NONE:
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


func _add_meta_items(kind: LogMeta.Kind) -> void:
	var meta := LogMeta.key(_menu_meta)
	match kind:
		LogMeta.Kind.URL:
			menu.add_item("Open link", Menu.OPEN)
		LogMeta.Kind.PATH:
			var is_dir := DirAccess.dir_exists_absolute(LogMeta.to_global(meta))
			menu.add_item("Open folder" if is_dir else "Open file", Menu.OPEN)
			menu.add_item("Show in folder", Menu.SHOW_IN_FOLDER)
		LogMeta.Kind.CUSTOM:
			menu.add_item("Activate", Menu.OPEN)
	var noun: String = LogMeta.NOUN[kind]
	menu.add_item("Copy " + noun, Menu.COPY_META)
	var text: String = _link_texts.get(meta, "")
	if not text.is_empty() and text != meta:
		menu.add_item("Copy %s text" % noun, Menu.COPY_META_TEXT)


func _on_menu_id(id: int) -> void:
	match id:
		Menu.OPEN:
			_activate_meta(_menu_meta)
		Menu.SHOW_IN_FOLDER:
			OS.shell_show_in_file_manager(LogMeta.to_global(str(_menu_meta)))
		Menu.COPY_META:
			DisplayServer.clipboard_set(LogMeta.key(_menu_meta))
		Menu.COPY_META_TEXT:
			DisplayServer.clipboard_set(_link_texts.get(LogMeta.key(_menu_meta), ""))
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
			out.append(LogExport.to_markdown(_entries[i].bbcode))
	return "\n".join(out)
