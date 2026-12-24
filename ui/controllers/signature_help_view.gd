extends RefCounted
## Builds the signature-help data for the active scope and notifies listeners
## only when the definition or the active slot changes.

signal definition_changed(info: _DCKitNS.UI.Signature.SignatureInfo) # null = nothing active
signal active_changed(index: int)
signal focus_changed(info: _DCKitNS.UI.Signature.SpecInfo, label: String) # info null = not inside a collection

const SUGGESTIONS_SHOWN := 12 # names listed in the info panel; the popup offers them all

var current_info: _DCKitNS.UI.Signature.SignatureInfo = null
var current_index: int = -1

# Single-entry cache: the cursor stays on one definition for many keystrokes.
var _cached_def = null
var _cached_info: _DCKitNS.UI.Signature.SignatureInfo = null
var _focus_key := [] # what focus_changed was last emitted for


func update(scope: DCAnalysisResult.Scope) -> void:
	var def = null
	if scope != null:
		def = scope.get_active()
	if def == null:
		_clear()
		return

	# Inside an array / dictionary the panel stays on the parameter that holds it.
	var o: DCAnalysisResult.Scope = scope.owner if scope.owner != null else scope
	var index: int
	match o.kind:
		DCAnalysisResult.Scope.Kind.COMMAND:
			index = o.param_index()
		DCAnalysisResult.Scope.Kind.TYPE:
			index = o.part_index
		_:
			_clear()
			return

	if def != _cached_def:
		_cached_def = def
		_cached_info = _build_info(def, o.kind)
	if _cached_info == null:
		_clear()
		return

	if current_info != _cached_info:
		_focus_key = []
		current_info = _cached_info
		current_index = index
		definition_changed.emit(current_info)
		active_changed.emit(index)
	elif index != current_index:
		current_index = index
		active_changed.emit(index)
	_update_focus(scope)


func _build_info(def, kind: DCAnalysisResult.Scope.Kind) -> _DCKitNS.UI.Signature.SignatureInfo:
	match kind:
		DCAnalysisResult.Scope.Kind.COMMAND:
			var c := _DCKitNS.UI.Signature.CommandInfo.new()
			c.title = def.name
			c.description = def.description
			c.aliases = PackedStringArray(def.aliases)
			c.deprecated = def.deprecated
			c.deprecated_message = def.deprecated_message
			c.log_mode_name = DCDefinition.LogMode.keys()[def.log_mode]
			for i in def.params.size():
				var p: DCDefinition.Param = def.params[i]
				var pi := _DCKitNS.UI.Signature.ParamInfo.new()
				pi.index = i
				pi.name = p.name
				pi.description = p.description
				var hint := p.read_hint()
				pi.has_suggestions = hint.has("completions")
				pi.spec = _spec_info(hint)
				pi.is_rest = p.is_rest
				c.params.append(pi)
			return c
		DCAnalysisResult.Scope.Kind.TYPE:
			var k := _DCKitNS.UI.Signature.TypeInfo.new()
			k.title = def.name
			k.description = def.description
			k.aliases = def.aliases
			for sig in def.signatures:
				var si := _DCKitNS.UI.Signature.TypeSignatureInfo.new()
				si.description = sig.description
				si.usage = sig.usage(def.name)
				si._sig = sig
				for p in sig.parts:
					var pt := _DCKitNS.UI.Signature.PartInfo.new()
					pt.name = p.name
					pt.type_hint = p.type_hint
					pt.description = p.description
					pt.accepted_types = p.accepted_types_label()
					pt.spec = _spec_info(p.spec)
					si.parts.append(pt)
				k.signatures.append(si)
			return k
		_:
			_DCKitNS.warn(
				"SignatureHelpView._build_info()",
				"scope kind %s is not implemented" % kind,
			)
			return null


func _update_focus(scope: DCAnalysisResult.Scope) -> void:
	var label := ""
	match scope.kind:
		DCAnalysisResult.Scope.Kind.ARRAY_ITEM:
			label = "item %d" % (maxi(scope.index, 0) + 1)
		DCAnalysisResult.Scope.Kind.DICT_KEY:
			label = "key"
		DCAnalysisResult.Scope.Kind.DICT_VALUE:
			label = "value of '%s'" % scope.key
	var key := []
	if not label.is_empty():
		key = [label, scope.target_spec(), scope.used_keys.duplicate()]
	if key == _focus_key:
		return
	_focus_key = key
	var info: _DCKitNS.UI.Signature.SpecInfo = null
	if not label.is_empty():
		info = _spec_info(scope.target_spec())
		if scope.kind == DCAnalysisResult.Scope.Kind.DICT_KEY:
			info.used = PackedStringArray(scope.used_keys.map(str))
	focus_changed.emit(info, label)


func _spec_info(spec: Dictionary, depth := 0) -> _DCKitNS.UI.Signature.SpecInfo:
	var s := _DCKitNS.UI.Signature.SpecInfo.new()
	s.desc = spec.get("desc", "")
	if spec.has("type"):
		s.type = type_string(spec["type"])
	elif spec.has("fields"):
		s.type = "Dictionary"
	elif spec.has("items"):
		s.type = "Array"
	s.suggestions = _static_names(spec.get("completions"))
	if depth < _DCKitSetting.get_signature_help_depth():
		if spec.has("items"):
			s.item = _spec_info(spec["items"], depth + 1)
		for k: String in spec.get("fields", { }):
			var f := _DCKitNS.UI.Signature.FieldInfo.new()
			f.name = k
			f.spec = _spec_info(spec["fields"][k], depth + 1)
			s.fields.append(f)
	return s


# The first names of a static completions list (an Array of values or a { label: insert } Dictionary).
# A Callable offers nothing to show without being called, so it shows nothing.
func _static_names(source: Variant) -> PackedStringArray:
	var names: Array = []
	if source is Dictionary:
		names = source.keys()
	elif source is Array:
		names = source
	var out := PackedStringArray()
	for n in names.slice(0, SUGGESTIONS_SHOWN):
		out.append(str(n))
	return out


func _clear() -> void:
	_cached_def = null
	if current_info == null:
		return
	current_info = null
	current_index = -1
	_focus_key = []
	definition_changed.emit(null)
