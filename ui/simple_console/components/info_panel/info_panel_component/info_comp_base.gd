@tool
extends Container
## Holds the state a panel needs from its host: how tall it may be,
## what data to show, and which row is active.

## Tallest the whole panel may be, header and padding included; 0 = no limit.
## Set by the host, because only the host knows how much space is free.
var max_height := 0.0:
	set(v):
		if is_equal_approx(v, max_height):
			return
		max_height = v
		_refresh_height()

var info: _DCKitNS.UI.Signature.SignatureInfo = null:
	set(v):
		if v == info:
			return
		var had_info := info != null
		info = v
		_info_changed(had_info)

var active_index: int = -1:
	set(v):
		active_index = v
		if info != null:
			_apply_active(v)


func set_focus(_spec: _DCKitNS.UI.Signature.SpecInfo, _label: String) -> void:
	pass


func toggle() -> void:
	pass


func expand() -> void:
	pass


func collapse() -> void:
	pass


# Virtual hooks, overridden by subclasses.
func _refresh_height() -> void:
	pass


func _info_changed(_had_info: bool) -> void:
	pass


func _apply_active(_index: int) -> void:
	pass
