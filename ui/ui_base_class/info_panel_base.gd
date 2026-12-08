extends Container

# NOTE FUTURE ME: BBCode auto-closing was removed from the registries (bb_code_utils.gd
# is deleted; `description` strings are now stored RAW, exactly as the author wrote them).
# This info panel is being rewritten with a new UI design, so the new version MUST handle
# unbalanced BBCode itself: render every description through a RichTextLabel (one label per
# description) so a missing [/color] cannot bleed into other rows. Do not re-add a string-level
# close_bbcode helper in the registries or the shipped shell.


func show_info(info: _DCKitNS.UI.Signature.SignatureInfo) -> void:
	_DCKitNS.not_implemented("show_info")


func set_focus(_info: _DCKitNS.UI.Signature.SpecInfo, _label: String) -> void:
	pass


func set_active(index: int) -> void:
	_DCKitNS.not_implemented("set_active")
