extends RefCounted

const ConstructorDef := preload("./constructor_registry/constructor_def.gd")
const CommandRegistry := preload("./command_registry/command_registry.gd")
const ConstructorRegistry := preload("./constructor_registry/constructor_registry.gd")

const Spec := preload("./spec.gd")


const FLOAT_CONSTS := { "INF": INF, "NAN": NAN }


# "inf", "-INF", "nan" (any case, optional sign). null when it is not one of the CONSTS.
static func parse_special(s: String) -> Variant:
	var t := s.strip_edges().to_upper()
	var neg := t.begins_with("-")
	if neg or t.begins_with("+"):
		t = t.substr(1)
	if not FLOAT_CONSTS.has(t):
		return null
	return -FLOAT_CONSTS[t] if neg else FLOAT_CONSTS[t]


# Why extract() returned null for a value that looks numeric: "" when it is not a range problem.
static func range_error(val: DCResult) -> String:
	var r = val.value
	if r is String:
		var s := (r as String).strip_edges()
		if s.is_valid_int():
			return "" if int_string_fits(s) else "is outside the integer range"
		if s.is_valid_float():
			r = float(s)
	if r is float:
		if is_nan(r):
			return "is not a number (NaN)"
		if is_inf(r):
			return "is infinite"
		if not float_fits(r):
			return "is outside the integer range"
	return ""

# Internal
# int(float) is undefined outside the 64-bit range and for NaN/inf, so those must not get that far.
static func float_fits(f: float) -> bool:
	return is_finite(f) and f >= -9223372036854775808.0 and f < 9223372036854775808.0


# Digits-only compare against the 64-bit limits (String.to_int would clamp silently).
static func int_string_fits(s: String) -> bool:
	var neg := s.begins_with("-")
	var digits := s.lstrip("+-").lstrip("0")
	if digits.length() != 19:
		return digits.length() < 19
	return digits <= ("9223372036854775808" if neg else "9223372036854775807")
