extends RefCounted


static func error(where: String, reason: String) -> void:
	push_error("%s: %s" % [where, reason])


static func warn(where: String, reason: String) -> void:
	push_warning("%s: %s" % [where, reason])
