@tool
extends "../../../ui_base_class/info_panel_base.gd"

enum Alignment {
	BEGIN,
	END,
}

const InfoCompInterface = preload("./info_panel_component/info_comp_base.gd")

@export var toggle_shortcut: Shortcut = _DCKitNS.UI.make_shortcut(KEY_SPACE, true, true)

@export var info_panel: InfoCompInterface

@export var alignment: Alignment = Alignment.BEGIN:
	set(v):
		alignment = v
		queue_sort()

@export var skip: bool = false:
	set(v):
		skip = v
		update_minimum_size()
		queue_sort()
@export var stretch_curve: Curve

@export_group("spacer")
## Stretch ratio the curve's top (Y = 1) maps to.
@export_range(0.0, 2.0, 0.01) var max_ratio: float = 1.5

var _budget_queued := false

@onready var control: Control = $HBoxContainer/Control


func _enter_tree() -> void:
	_link(_DCKitNS.UI.mobile_layout.changed, _change_layout)

	var parent := get_parent_control()
	if parent and not Engine.is_editor_hint():
		_link(parent.resized, _refresh_width)

	if not Engine.is_editor_hint():
		_link(parent.resized if parent else Signal(), _queue_budget)
		_link(item_rect_changed, _queue_budget)


func _ready() -> void:
	if toggle_shortcut:
		_DCKitNS.UI.shortcut_labels["info"] = toggle_shortcut.get_as_text()
	_change_layout()
	_queue_budget()


func _exit_tree() -> void:
	var parent := get_parent_control()
	if parent:
		_unlink(parent.resized, _refresh_width)

	_unlink(_DCKitNS.UI.mobile_layout.changed, _change_layout)
	_unlink(item_rect_changed, _queue_budget)

	if parent:
		_unlink(parent.resized, _queue_budget)


func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN:
		return

	var kids := _flow()
	var used := 0.0
	var expanders := 0
	for k in kids:
		used += k.get_combined_minimum_size().y
		if k.size_flags_vertical & Control.SIZE_EXPAND:
			expanders += 1

	var extra := 0.0 if skip else maxf(size.y - used, 0.0)
	var total := used + (extra if expanders > 0 else 0.0)

	# BEGIN starts at the top edge. END ends on the bottom edge,
	# which is a negative start when skipped (size.y is 0).
	var y := 0.0 if alignment == Alignment.BEGIN else size.y - total
	for k in kids:
		var h := k.get_combined_minimum_size().y
		if expanders > 0 and (k.size_flags_vertical & Control.SIZE_EXPAND):
			h += extra / expanders
		fit_child_in_rect(k, Rect2(0.0, y, size.x, h))
		y += h


func _get_minimum_size() -> Vector2:
	var s := Vector2.ZERO
	for k in _flow():
		var m := k.get_combined_minimum_size()
		s.x = maxf(s.x, m.x)
		if not skip:
			s.y += m.y
	return s


func show_info(info: _DCKitNS.UI.Signature.SignatureInfo) -> void:
	if info_panel:
		info_panel.info = info


func set_focus(spec: _DCKitNS.UI.Signature.SpecInfo, label: String) -> void:
	if info_panel:
		info_panel.set_focus(spec, label)


func set_active(index: int) -> void:
	if info_panel:
		info_panel.active_index = index


func _shortcut_input(event: InputEvent) -> void:
	if not info_panel:
		return

	if _DCKitNS.UI.shortcut_pressed(event, toggle_shortcut):
		info_panel.toggle()
		get_viewport().set_input_as_handled()


func _flow() -> Array[Control]:
	var out: Array[Control] = []
	for c in get_children():
		var ctl := c as Control
		if ctl and ctl.visible and not ctl.top_level:
			out.append(ctl)
	return out


# How tall the panel may be. Only this container knows the layout around it:
# - overlay (skip): it grows upward from its bottom edge and may cover the part of the
#   parent that stretches (the log), but not the fixed rows above it (the header);
# - in flow: whatever the other rows leave free.
func _queue_budget() -> void:
	if _budget_queued:
		return
	_budget_queued = true
	_update_budget.call_deferred()


func _update_budget() -> void:
	_budget_queued = false
	var parent := get_parent_control()
	if info_panel == null or parent == null:
		return
	var rows: Array[Control] = []
	for c in parent.get_children():
		var ctl := c as Control
		if ctl and ctl.visible and not ctl.top_level:
			rows.append(ctl)

	var budget := 0.0
	if skip:
		var top := 0.0
		for r in rows:
			if r == self:
				break
			if r.size_flags_vertical & Control.SIZE_EXPAND:
				top = r.position.y
				break
		budget = position.y + size.y - top
	else:
		var used := 0.0
		for r in rows:
			if r != self:
				used += r.get_combined_minimum_size().y
		if parent is BoxContainer and rows.size() > 1:
			used += parent.get_theme_constant("separation") * (rows.size() - 1)
		budget = parent.size.y - used
	info_panel.max_height = maxf(budget, 0.0)


func _link(sig: Signal, fn: Callable) -> void:
	if not sig.is_null() and not sig.is_connected(fn):
		sig.connect(fn)


func _unlink(sig: Signal, fn: Callable) -> void:
	if not sig.is_null() and sig.is_connected(fn):
		sig.disconnect(fn)


func _refresh_width() -> void:
	if _DCKitNS.UI.mobile_layout.screen or not stretch_curve or not control:
		return
	var parent := get_parent_control()
	var w := (parent.size.x if parent else size.x) / _DCKitNS \
			.UI \
			.mobile_layout \
			.get_breakpoint_width()
	var ratio := stretch_curve.sample_baked(w - 1) * max_ratio
	if not is_equal_approx(ratio, control.size_flags_stretch_ratio):
		control.size_flags_stretch_ratio = ratio


func _change_layout(_val := false) -> void:
	skip = not _DCKitNS.UI.mobile_layout.screen
	if _DCKitNS.UI.mobile_layout.screen:
		if control:
			control.size_flags_stretch_ratio = 0.0
	else:
		_refresh_width()
	_queue_budget()
