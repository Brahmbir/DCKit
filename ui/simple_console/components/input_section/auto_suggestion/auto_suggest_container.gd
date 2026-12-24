extends "./auto_complete_base.gd"

const MAX_EM_FONT := 10

@export var toggle_shortcut: Shortcut = null

@export_group("nodes")
@export var item_list: ItemList

@export_group("icon", "icon")
@export var icon_command: Texture2D = preload("../../../../../assets/images/command.svg")
@export var icon_command_alias: Texture2D = preload("../../../../../assets/images/alias.svg")
@export var icon_variable: Texture2D = preload("../../../../../assets/images/variable.svg")
@export var icon_type: Texture2D = preload("../../../../../assets/images/ctype.svg")
@export var icon_value: Texture2D = preload("../../../../../assets/images/value.svg")
@export var icon_key_hash: Texture2D = preload("../../../../../assets/images/hash.svg")

var _selected_index := 0
var _pinned := false # opened with the shortcut
var _navigated := false # moved into the list with Tab
var _start := 0
var _items: Array = [] # Array[_DCKitNS.Core.AutoComplete.CompletionItem]

var _end := 0
var _widths := { } # row text -> pixel width


func _ready() -> void:
	if toggle_shortcut == null:
		toggle_shortcut = _DCKitNS.UI.make_shortcut(KEY_SPACE, true)
	_DCKitNS.UI.shortcut_labels["ac"] = toggle_shortcut.get_as_text()

	hide_popup()
	item_list.item_activated.connect(_on_item_activated)
	item_list.gui_input.connect(_on_list_hover)

	_DCKitNS.UI.mobile_layout.get_scales().font_changed.connect(_on_scale_change)
	_DCKitNS.UI.mobile_layout.get_scales().space_changed.connect(_on_scale_change)

	_on_scale_change()
	_apply_layout_to_child()


# Click / tap anywhere outside the popup dismisses it. The event is never consumed.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	var mouse := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	var pos: Vector2
	if mouse and mouse.pressed:
		pos = mouse.position
	elif touch and touch.pressed:
		pos = touch.position
	else:
		return
	if not _popup_local_rect().has_point(get_global_transform_with_canvas().affine_inverse() * pos):
		hide_popup()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_VISIBILITY_CHANGED:
			# An ancestor (the console) was hidden while the popup was still open.
			if visible and not is_visible_in_tree():
				hide_popup()
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			hide_popup()
		NOTIFICATION_THEME_CHANGED:
			_widths.clear()
			if is_node_ready() and item_list:
				_tint_icons()


# Data
func populate() -> void:
	item_list.clear()
	_selected_index = 0
	_navigated = false

	for item: _DCKitNS.Core.AutoComplete.CompletionItem in _items:
		item_list.add_item(_row_text(item), _icon_for(item.kind))

	if layout == Layout.PopUp:
		_fit_popup_height()
		_fit_popup_width()

	if has_items():
		_show_selection()
		selection_changed.emit(_selected_index)
	_tint_icons()


func has_items() -> bool:
	return item_list.item_count > 0


func expected_height(count: int = -1) -> float:
	if count < 0:
		count = item_list.item_count
	if count == 0:
		return 0.0
	return _item_height() * count + _frame_margin()


# Show / hide
func show_popup() -> bool:
	if not has_items():
		return false
	visible = true

	_selected_index = clampi(_selected_index, 0, item_list.item_count - 1)
	_show_selection()

	set_process_input(true)
	opened.emit()
	return true


func hide_popup() -> void:
	set_process_input(false)
	_pinned = false
	_navigated = false
	if visible:
		closed.emit()
	visible = false


func is_open() -> bool:
	return visible


# Nothing is highlighted while Enter would submit the input instead of accepting.
func _captures() -> bool:
	return _pinned or _navigated


func _show_selection() -> void:
	if _captures():
		item_list.select(_selected_index)
		item_list.ensure_current_is_visible()
	else:
		item_list.deselect_all()


# Navigation / accept
func navigate(delta: int) -> void:
	if not has_items():
		return
	_selected_index = clampi(_selected_index + delta, 0, item_list.item_count - 1)
	item_list.select(_selected_index)
	item_list.ensure_current_is_visible()

	selection_changed.emit(_selected_index)


func get_selected_index() -> int:
	return _selected_index


func get_selected_text() -> String:
	return item_list.get_item_text(_selected_index) if has_items() else ""


func accept(replace := false) -> void:
	if not has_items():
		return
	var item = _items[_selected_index]
	hide_popup()
	item_accepted.emit(_start, item.insert, _end if replace else -1, item.caret)


func input_handler(event: InputEvent) -> bool:
	if _DCKitNS.UI.shortcut_pressed(event, toggle_shortcut):
		if is_open() and _captures():
			hide_popup()
		elif has_items():
			_pinned = true
			show_popup()
		get_viewport().set_input_as_handled()
		return true

	if not is_open():
		return false

	# Auto-opened: only Tab enters the list, Esc closes it; other keys go to the input.
	if not _captures() and event.keycode != KEY_ESCAPE:
		if event.keycode != KEY_TAB or not event.pressed or event.echo:
			return false
		_navigated = true
		_show_selection()
		selection_changed.emit(_selected_index)
		get_viewport().set_input_as_handled()
		return true

	match event.keycode:
		KEY_UP:
			navigate(-1)
			get_viewport().set_input_as_handled()
			return true
		KEY_DOWN:
			navigate(1)
			get_viewport().set_input_as_handled()
			return true
		KEY_TAB:
			if not event.echo:
				if event.shift_pressed:
					navigate(-1)
				else:
					navigate(1)
				get_viewport().set_input_as_handled()
				return true
		KEY_ENTER, KEY_KP_ENTER:
			if not event.echo and has_items():
				accept(event.shift_pressed)
				get_viewport().set_input_as_handled()
				return true
			return false
		KEY_ESCAPE:
			if not event.echo:
				hide_popup()
				get_viewport().set_input_as_handled()
				return true

	return false


func _row_text(item) -> String:
	return item.label if item.hint.is_empty() else "%s <%s>" % [item.label, item.hint]


func _icon_role(kind) -> String:
	var Kind := _DCKitNS.Core.AutoComplete.CompletionItem.Kind
	match kind:
		Kind.COMMAND:
			return "primary_soft"
		Kind.COMMAND_ALIAS, Kind.VARIABLE:
			return "special"
		Kind.TYPE:
			return "warning"
		Kind.KEY:
			return "info"
	return "success"


func _tint_icons() -> void:
	for i in item_list.item_count:
		item_list.set_item_icon_modulate(i, get_theme_color(_icon_role(_items[i].kind), "DCKit"))


func _popup_local_rect() -> Rect2:
	var rect := Rect2()
	var first := true
	for child in get_children():
		if child is Control and child.visible:
			rect = child.get_rect() if first else rect.merge(child.get_rect())
			first = false
	return rect


func _on_autocomplete_need_update() -> void:
	var r := _autocomplete.get_completions()
	_start = r.start
	_end = r.get("end", _start)
	_items = r.items
	populate()
	# Touch has no shortcut: the bar follows the typing.
	if layout == Layout.HorizontalBar:
		if has_items():
			show_popup()
		else:
			hide_popup()


func _on_scale_change(_v := 1):
	if item_list:
		var space = _DCKitNS.UI.mobile_layout.get_scales().em_space(1)
		item_list.add_theme_constant_override("icon_margin", space)

		var px = _DCKitNS.UI.mobile_layout.get_scales().em_font(1.15)
		item_list.fixed_icon_size = Vector2i(px, px)

		if layout == Layout.PopUp:
			_fit_popup_height()
			_fit_popup_width()


func _apply_layout_to_child() -> void:
	if layout == Layout.PopUp:
		item_list.auto_height = false
		item_list.auto_width = true

		item_list.max_columns = 1
		_fit_popup_height()
		_fit_popup_width()
	else:
		item_list.auto_height = true
		item_list.auto_width = false
		item_list.fixed_column_width = 0

		item_list.max_columns = 0
		item_list.custom_minimum_size = Vector2.ZERO

	item_list.ensure_current_is_visible()


func _max_popup_height() -> float:
	return _DCKitNS.UI.mobile_layout.get_scales().em_font(MAX_EM_FONT)


func _fit_popup_height() -> void:
	item_list.custom_minimum_size.y = minf(expected_height(), _max_popup_height())


func _fit_popup_width() -> void:
	if _widths.size() > 512:
		_widths.clear()
	var font := item_list.get_theme_font("font")
	var font_size := item_list.get_theme_font_size("font_size")
	var w := 0.0
	for item in _items:
		var text := _row_text(item)
		if not _widths.has(text):
			_widths[text] = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		w = maxf(w, _widths[text])
	var panel := item_list.get_theme_stylebox("panel")
	w += item_list.fixed_icon_size.x + item_list.get_theme_constant("icon_margin")
	w += panel.get_margin(SIDE_LEFT) + panel.get_margin(SIDE_RIGHT) if panel else 0.0

	var min_w = _DCKitNS.UI.mobile_layout.get_scales().em_font(10)
	var max_w = _DCKitNS.UI.mobile_layout.get_scales().em_font(20)

	item_list.fixed_column_width = clampf(w, min_w, max_w)
	item_list.custom_minimum_size.x = minf(w, min_w)


# Tooltips are built on first hover, not for every row on every keystroke.
func _on_list_hover(event: InputEvent) -> void:
	if not event is InputEventMouseMotion:
		return
	var i := item_list.get_item_at_position(event.position, true)
	if i >= 0 and i < _items.size() and item_list.get_item_tooltip(i).is_empty():
		item_list.set_item_tooltip(i, _DCKitNS.Keywords.plain_text(_items[i].detail))


func _icon_for(kind) -> Texture2D:
	var Kind := _DCKitNS.Core.AutoComplete.CompletionItem.Kind
	match kind:
		Kind.COMMAND:
			return icon_command
		Kind.COMMAND_ALIAS:
			return icon_command_alias
		Kind.VARIABLE:
			return icon_variable
		Kind.TYPE:
			return icon_type
		Kind.KEY:
			return icon_key_hash
	return icon_value


func _item_height() -> float:
	var font := item_list.get_theme_font("font")
	var font_size := item_list.get_theme_font_size("font_size")
	return font.get_height(font_size) + item_list.get_theme_constant("v_separation")


func _frame_margin() -> float:
	var panel := item_list.get_theme_stylebox("panel")
	return panel.get_margin(SIDE_TOP) + panel.get_margin(SIDE_BOTTOM) if panel else 0.0


func _on_item_activated(index: int) -> void:
	_selected_index = index
	accept()
