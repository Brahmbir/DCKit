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
		if not _DCKitNS.Literal.float_fits(r):
			return null
		return int(r)
	if r is String:
		var n: Variant = _DCKitNS.Literal.read_int(r)
		if n != null:
			return n
		# Int(2.9) is an explicit conversion, so it truncates.
		var number: Variant = _DCKitNS.Literal.read_float(r)
		if number != null and _DCKitNS.Literal.float_fits(number):
			return int(number)
		return null

	return null


static func part_hint(p_name: String, p_desc: String = "") -> DCType.Part:
	return (DCType.Part.new(p_name, "<int>", p_desc).accepts([TYPE_INT, TYPE_FLOAT, TYPE_STRING]))
