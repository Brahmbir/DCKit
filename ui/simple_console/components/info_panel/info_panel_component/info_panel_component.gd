@tool
extends "./collapsible_info_base.gd"
## Hosts the view for whatever the cursor is on. All drawing lives in the views.

const Sig = _DCKitNS.UI.Signature
const DCTypeView = preload("./dc_type_view.gd")
const DCCommandView = preload("./dc_command_view.gd")

var _command_view: DCCommandView = null
var _scroll_tween: Tween = null


func set_focus(spec: Sig.SpecInfo, label: String) -> void:
	if _command_view != null:
		_command_view.set_focus(spec, label)


func _create_editor_view() -> Control:
	return _command_view_for(_sample_command())


func _sample_command() -> Sig.CommandInfo:
	var info := Sig.CommandInfo.new()
	info.description = "Sample command used for the editor preview."
	info.aliases = PackedStringArray(["sample", "demo"])

	var names := ["target", "amount", "options"]
	var descs := ["Who the command applies to.", "How much to apply.", ""]
	for i in names.size():
		var p := Sig.ParamInfo.new()
		p.index = i
		p.name = names[i]
		p.description = descs[i]
		p.has_suggestions = i == 0
		p.is_rest = i == names.size() - 1
		info.params.append(p)
	return info


func _create_view(info: Sig.SignatureInfo) -> Control:
	_command_view = null
	match info.type:
		"command":
			return _command_view_for(info as Sig.CommandInfo)
		"constructor":
			var view := DCTypeView.new()
			view.show_type(info as Sig.TypeInfo)
			return view
		_:
			_DCKitNS.warn("InfoPanelComponent._create_view()", "no view for type '%s'" % info.type)
			return null


func _apply_active(index: int) -> void:
	if _command_view != null:
		_smooth_scroll_to(_command_view.set_active(index))


func _command_view_for(info: Sig.CommandInfo) -> Control:
	_command_view = DCCommandView.new()
	_command_view.show_command(info)
	return _command_view


func _smooth_scroll_to(target: Control) -> void:
	if target == null or scroll_container == null:
		return

	# Let layout settle after the restyle, and after a fresh build.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(target) or not target.is_inside_tree():
		return

	var row_top := target.get_global_rect().position.y
	var scroll_top := scroll_container.get_global_rect().position.y
	var dest := int(row_top - scroll_top) + scroll_container.scroll_vertical
	dest = clampi(dest, 0, int(scroll_container.get_v_scroll_bar().max_value))

	if _scroll_tween and _scroll_tween.is_valid():
		_scroll_tween.kill()
	_scroll_tween = create_tween()
	_scroll_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_scroll_tween.tween_property(scroll_container, "scroll_vertical", dest, 0.2)
