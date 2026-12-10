# float_part.gd — float parsing and part hint, shared by the type engine and the Float type.
# Leaf file: it must not depend on the engine (the engine preloads it).
extends "./inbuilt/inbuilt_base.gd"


static func extract(val: DCResult) -> Variant:
	var r := val.value

	if r == null:
		return null

	if r is float:
		return r

	if r is int:
		return float(r)

	if r is String:
		var s := (r as String).strip_edges()
		var special = _DCKitNS.Registries.Spec.parse_special(s)
		if special != null:
			return special
		if s.is_valid_float():
			return float(s)
		return null

	return null


static func part_hint(
	p_name: String,
	p_desc: String = "",
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	return (
		_DCKitNS
		.Registries
		.ConstructorDef
		.PartHint
		.new(p_name, "<float>", p_desc)
		.validate(_DCKitNS.Registries.ConstructorDef.PartHint.float_validator())
		.accepts([TYPE_FLOAT, TYPE_INT, TYPE_STRING])
	)
