extends RefCounted


class SpecInfo:
	var type := ""
	var rules := "" # "0..10 · unique"
	var desc := ""
	var choices: PackedStringArray = []
	var used: PackedStringArray = [] # dictionary keys already written (key slots only)
	var item: SpecInfo = null
	var fields: Array[FieldInfo] = []


	func has_content() -> bool:
		return type != "" or rules != "" or not choices.is_empty() or not fields.is_empty()


class FieldInfo:
	var name := ""
	var required := false
	var spec: SpecInfo


class SignatureInfo:
	var type := ""
	var title := ""
	var description := ""


class ParamInfo:
	var index := 0
	var name := ""
	var description := ""
	var has_suggestions := false
	var is_rest := false
	var spec: SpecInfo = null


class CommandInfo extends SignatureInfo:
	var params: Array[ParamInfo] = []
	var aliases: PackedStringArray = []
	var deprecated := false
	var deprecated_message := ""
	var log_mode_name := "NORMAL"


	func _init() -> void:
		type = "command"


class PartInfo:
	var name := ""
	var type_hint := ""
	var description := ""
	var accepted_types := ""
	var spec: SpecInfo = null


class TypeSignatureInfo:
	var description := ""
	var usage := ""
	var parts: Array[PartInfo] = []
	var _sig # the definition's TypeSignature, kept for matches_count


	func matches_count(index: int) -> int:
		return _sig.matches_count(index)


class ConstructorInfo extends SignatureInfo:
	var signatures: Array[TypeSignatureInfo] = []
	var aliases: PackedStringArray = []


	func _init() -> void:
		type = "constructor"
