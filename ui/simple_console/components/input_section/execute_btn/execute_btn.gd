extends "./base.gd"

signal pressed

enum Look {
	REST,
	HOVER,
	PRESSED,
	FOCUS,
}

@export var btn_icon_exe: Texture2D = preload("../../../../../assets/images/play.svg")
@export var btn_icon_abo: Texture2D = preload("../../../../../assets/images/octagon-minus.svg")
@export_group("Nodes")
@export var hidden_btn: Button
@export var btn_icon: TextureRect
@export var btn_label: Label
@export var transition_duration := 0.15

var state: _DCKitNS.UI.State = _DCKitNS.UI.State.EXECUTE
var state_data := {
	_DCKitNS.UI.State.EXECUTE: { "text": "EXECUTE", "icon": null },
	_DCKitNS.UI.State.ABORT: { "text": "ABORT", "icon": null },
}

var _look := Look.REST
var _bg: StyleBoxFlat # private: mutating it notifies nobody
var _tween: Tween


func _enter_tree() -> void:
	if not _DCKitNS.UI.mobile_layout.changed.is_connected(_on_mobile_changed):
		_DCKitNS.UI.mobile_layout.changed.connect(_on_mobile_changed)


func _exit_tree() -> void:
	if _DCKitNS.UI.mobile_layout.changed.is_connected(_on_mobile_changed):
		_DCKitNS.UI.mobile_layout.changed.disconnect(_on_mobile_changed)


func _ready() -> void:
	state_data[_DCKitNS.UI.State.EXECUTE]["icon"] = btn_icon_exe
	state_data[_DCKitNS.UI.State.ABORT]["icon"] = btn_icon_abo
	var panel := get_theme_stylebox("panel")
	_bg = panel.duplicate() as StyleBoxFlat if panel is StyleBoxFlat else StyleBoxFlat.new() # radius/margins only

	hidden_btn.pressed.connect(pressed.emit)
	hidden_btn.mouse_entered.connect(_set_look.bind(Look.HOVER))
	hidden_btn.mouse_exited.connect(_set_look.bind(Look.REST))
	hidden_btn.button_down.connect(_set_look.bind(Look.PRESSED))
	hidden_btn.button_up.connect(_on_button_up)
	hidden_btn.focus_entered.connect(_set_look.bind(Look.FOCUS))
	hidden_btn.focus_exited.connect(_set_look.bind(Look.REST))

	_on_mobile_changed(_DCKitNS.UI.mobile_layout.mobile)
	_apply_state(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_set_look(_look, false)
		btn_icon.modulate = get_theme_color("text_strong", "DCKit")


func _draw() -> void:
	draw_style_box(_bg, Rect2(Vector2.ZERO, size))


func set_state(new_state: _DCKitNS.UI.State, focus := false) -> void:
	if not focus and state == new_state:
		return
	state = new_state
	_apply_state(true)


func _apply_state(animate: bool) -> void:
	var data: Dictionary = state_data[state]
	btn_label.text = data["text"]
	btn_icon.texture = data["icon"]
	btn_icon.modulate = get_theme_color("text_strong", "DCKit")
	_set_look(Look.REST, animate)


func _color(look: Look) -> Color:
	var fill := "success_fill" if state == _DCKitNS.UI.State.EXECUTE else "danger_fill"
	match look:
		Look.HOVER:
			return get_theme_color(fill + "_hover", "DCKit")
		Look.PRESSED:
			return get_theme_color(fill + "_active", "DCKit")
	return get_theme_color(fill, "DCKit")


func _set_look(look: Look, animate := true) -> void:
	_look = look
	if _tween:
		_tween.kill()
	if not animate:
		_paint(_color(look))
		return
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_paint, _bg.bg_color, _color(look), transition_duration)


func _paint(color: Color) -> void:
	_bg.bg_color = color
	queue_redraw()


func _on_button_up() -> void:
	_set_look(Look.HOVER if hidden_btn.is_hovered() else Look.REST)


func _on_mobile_changed(is_mobile: bool) -> void:
	btn_icon.visible = not is_mobile
