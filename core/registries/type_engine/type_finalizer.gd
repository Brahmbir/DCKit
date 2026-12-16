# type_finalizer.gd — fills in what the author left out when a type is registered: the hints and
# parsing of parts that are only named (number, integer, constant, of). Signatures stay the single
# source of truth; the info-panel hints are generated from them here.
extends RefCounted

const _Base = preload("./inbuilt/inbuilt_base.gd")
const _Convert = preload("./type_convert.gd")
const DCFloat = preload("./float_part.gd")
const DCInt = preload("./int_part.gd")


## Fills in hints and parsing for parts the author only named (number, integer, constant, of).
static func finalize(def: DCType, resolver: Callable) -> void:
	var names: Array = def.constants.keys()
	names.sort()
	for s: DCType.Signature in def.signatures:
		for p: DCType.Part in s.parts:
			_finalize_part(p, names, resolver)


static func _finalize_part(p: DCType.Part, const_names: Array, resolver: Callable) -> void:
	match p.kind:
		DCType.Part.Kind.NUMBER:
			_copy_hint(p, DCFloat.part_hint(p.name, p.description))
		DCType.Part.Kind.INTEGER:
			_copy_hint(p, DCInt.part_hint(p.name, p.description))
		DCType.Part.Kind.CONSTANT:
			_copy_hint(p, _Base.const_part(const_names))
		DCType.Part.Kind.OF:
			if not p.accepts_set:
				var target := _Convert.target_of(p, resolver)
				p.accepted_types = _Convert.accepted_types(target) if target >= 0 else []


static func _copy_hint(p: DCType.Part, h: DCType.Part) -> void:
	p.type_hint = h.type_hint
	if p.description.is_empty():
		p.description = h.description
	p.accepted_types = h.accepted_types
	p.spec = h.spec
