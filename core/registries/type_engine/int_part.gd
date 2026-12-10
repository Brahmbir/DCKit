# int_part.gd — int parsing and part hint, shared by the type engine and the Int type.
# Leaf file: it must not depend on the engine (the engine preloads it).
extends "./inbuilt/inbuilt_base.gd"


static func extract(val: DCResult) -> Variant:
	var r := val.value

	if r == null:
		return null
	if r is int:
		return r
	if r is float:
		if not _DCKitNS.Registries.Spec.float_fits(r):
			return null
		return int(r)
	if r is String:
		var s := (r as String).strip_edges()
		# Direct integer string
		if s.is_valid_int():
			if not _DCKitNS.Registries.Spec.int_string_fits(s):
				return null
			return int(s)
		# float string: "3.0", "2.0"
		if s.is_valid_float():
			var f := float(s)
			if not _DCKitNS.Registries.Spec.float_fits(f):
				return null
			return int(f)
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
		.new(p_name, "<int>", p_desc)
		.validate(validator())
		.accepts([TYPE_INT, TYPE_FLOAT, TYPE_STRING])
	)


static func validator() -> Callable:
	return func(value: String) -> String:
		if value.is_empty() or value.begins_with("$"):
			return ""
		if value.is_valid_int() or value.is_valid_float():
			return ""
		return "'%s' is not a number." % value
