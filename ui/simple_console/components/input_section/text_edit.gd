extends "./text_edit_interface.gd"

const _QUOTES := [KEY_APOSTROPHE, KEY_QUOTEDBL, KEY_QUOTELEFT] # compared with InputEventKey.unicode
## An opening quote is only closed automatically when what follows it is one of these (or nothing).
const _CLOSE_BEFORE := " \t)]},;"

## Owned by the parent UI. Swapping it (or the input) ends any browse session.
var _history: _DCKitNS.UI.CommandHistory
## Text we last put into the box ourselves; null once the user edits or submits.
var _shown: Variant = null


func _enter_tree() -> void:
	text_changed.connect(_on_user_edited)


func _ready() -> void:
	if syntax_highlighter is _DCKitNS.UI.HighlighterBase:
		(syntax_highlighter as _DCKitNS.UI.HighlighterBase).sync_theme(self)
	for child in get_children(true):
		if child is ScrollBar:
			for style_name in [
				"grabber",
				"grabber_highlight",
				"grabber_pressed",
				"scroll",
				"scroll_focus",
			]:
				child.add_theme_stylebox_override(style_name, StyleBoxEmpty.new())


func _exit_tree() -> void:
	text_changed.disconnect(_on_user_edited)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not editable or not has_focus():
		return

	if _is_event_handle_by_auto_complete(event):
		return

	if _handle_quote(key) or _handle_pair_backspace(key):
		get_viewport().set_input_as_handled()
		return

	var ctrl := key.is_command_or_control_pressed()
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			submit()
		KEY_UP:
			get_viewport().set_input_as_handled()
			if _history != null:
				_show(_history.browse_older(text, ctrl))
		KEY_DOWN:
			get_viewport().set_input_as_handled()
			if _history != null:
				_show(_history.browse_newer(text))


func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_THEME_CHANGED and syntax_highlighter
		and syntax_highlighter is _DCKitNS.UI.HighlighterBase
	):
		(syntax_highlighter as _DCKitNS.UI.HighlighterBase).sync_theme(self)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return false # INFO remove when _to_single_line() actual works
	return editable and typeof(data) == TYPE_STRING


func _drop_data(at_position: Vector2, data: Variant) -> void:
	if not editable or not data is String:
		return
	insert_text_at_caret(_to_single_line(data as String))


func set_history_obj(new_history: _DCKitNS.UI.CommandHistory) -> void:
	if _history == new_history:
		return
	if _history != null:
		_history.reset_browse() # end the session on the old object too
	_history = new_history
	_shown = null
	if _history != null:
		_history.reset_browse()


func submit() -> void:
	var cmd := text.strip_edges()
	_shown = null
	clear()

	if _history != null:
		_history.push(cmd) # ignores empty, dedupes, resets browse

	if not cmd.is_empty():
		text_submitted.emit(cmd)


# Quotes behave like brackets in a code editor, but only where that is unlikely to get in the way:
#  - a selection is wrapped in the quote
#  - typing the closing quote of a string steps over the one already there
#  - an opening quote gets its pair only after a non-word character and before a space, a closer or the end
#    (so `don't`, `'abc|'` and a quote typed inside another string stay single)
func _handle_quote(key: InputEventKey) -> bool:
	if key.unicode not in _QUOTES or key.meta_pressed or (key.ctrl_pressed and not key.alt_pressed):
		return false
	var ch := char(key.unicode)
	var col := get_caret_column()

	if has_selection():
		var selected := get_selected_text()
		var from := get_selection_from_column()
		begin_complex_operation()
		delete_selection()
		insert_text_at_caret(ch + selected + ch)

		set_caret_line(0)
		set_caret_column(from + 1 + selected.length())
		#select(0, from + 1, 0, from + 1 + selected.length())
		end_complex_operation()
		return true

	var line := get_line(0)
	var next := line.substr(col, 1)
	var prev := line.substr(col - 1, 1) if col > 0 else ""
	var open := _open_quote(line.substr(0, col))

	if open == key.unicode:
		if next != ch:
			return false # closing a string that has no pair: plain character
		set_caret_column(col + 1)
		return true
	if open != 0 or prev == "\\" or prev == ch or _is_word_char(prev):
		return false
	if not next.is_empty() and not _CLOSE_BEFORE.contains(next):
		return false

	begin_complex_operation()
	insert_text_at_caret(ch + ch)
	set_caret_column(col + 1)
	end_complex_operation()
	return true


# Backspace between an empty pair removes both quotes.
func _handle_pair_backspace(key: InputEventKey) -> bool:
	if key.keycode != KEY_BACKSPACE or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return false
	var col := get_caret_column()
	var line := get_line(0)
	if has_selection() or col == 0 or col >= line.length():
		return false
	var c := line.unicode_at(col - 1)
	if c not in _QUOTES or line.unicode_at(col) != c or _open_quote(line.substr(0, col - 1)) != 0:
		return false
	remove_text(0, col - 1, 0, col + 1)
	set_caret_column(col - 1)
	return true


# The quote still open at the end of `before` (0 when none); a backslash escapes the next character.
func _open_quote(before: String) -> int:
	var open := 0
	var i := 0
	while i < before.length():
		var c := before.unicode_at(i)
		if open != 0:
			if c == KEY_BACKSLASH:
				i += 1
			elif c == open:
				open = 0
		elif c in _QUOTES:
			open = c
		i += 1
	return open


func _is_word_char(c: String) -> bool:
	return not c.is_empty() and (c == "_" or c.to_upper() != c.to_lower() or c.is_valid_int())


func _show(t: String) -> void:
	if t == text:
		return
	_shown = t
	text = t
	set_caret_column(t.length())


func _on_user_edited() -> void:
	# Ignore the change event caused by our own _show().
	if _shown != null and text == _shown:
		return
	_shown = null
	if _history != null:
		_history.reset_browse()


func _to_single_line(text: String) -> String:
	return text.replace("\r\n", " ").replace("\r", " ").replace("\n", " ").strip_edges()


func _paste(caret_index: int) -> void:
	_paste_single_line(caret_index)


func _paste_primary_clipboard(caret_index: int) -> void:
	_paste_single_line(caret_index)


func _paste_single_line(caret_col := -1) -> void:
	var clip := DisplayServer.clipboard_get()
	insert_text_at_caret(_to_single_line(clip), caret_col)
