class_name _DCKitNS
extends RefCounted

const Core = preload("./core/_namespace.gd")
const Analyzer = preload("./core/analyzer/_namespace.gd")
const Executor = preload("./core/executor/_namespace.gd")

const Registries = preload("./core/registries/_namespace.gd")

const UI = preload("./ui/_namespace.gd")

const Keywords = preload("./public_classes/helper_class/keywords.gd")
const Literal = preload("./public_classes/helper_class/literal.gd")
const Utils = preload("./utils/utils.gd")


static func error(where: String, reason: String) -> void:
	Utils.error(where, reason)


static func warn(where: String, reason: String) -> void:
	Utils.warn(where, reason)


static func not_implemented(function_name: String) -> void:
	push_warning("'%s' is not implemented." % function_name)
