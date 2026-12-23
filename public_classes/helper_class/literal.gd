## Reads typed text as a value. In a (ctx) handler: ctx.Literal.read_int(text).
## Every text-to-number and text-to-bool conversion goes through here.
## Numbers: 12, -1.5, 1e3, 0x1F, 0b101, 0o17 (sign first). inf / nan only as floats.
## Readers return null when the text is not that type or does not fit. Quoting is the caller's concern.
extends RefCounted

const _Keywords := preload("./keywords.gd")
const _BASES := { "0x": "0123456789abcdef", "0b": "01", "0o": "01234567" }
const _INT_MAX := 9223372036854775807
const _TRUE_WORDS := ["true"] # "yes", "on"]
const _FALSE_WORDS := ["false"] # "no", "off"]

const NAMED_COLORS := {
	"black": Color.BLACK,
	"white": Color.WHITE,
	"red": Color.RED,
	"green": Color.GREEN,
	"blue": Color.BLUE,
	"yellow": Color.YELLOW,
	"cyan": Color.CYAN,
	"magenta": Color.MAGENTA,
	"gray": Color.GRAY,
	"orange": Color.ORANGE,
	"purple": Color.PURPLE,
	"pink": Color.PINK,
	"lime": Color.LIME,
	"teal": Color.TEAL,
	"brown": Color.BROWN,
	"olive": Color(0.5, 0.5, 0.0),
	"navy": Color(0.0, 0.0, 0.5),
	"maroon": Color(0.5, 0.0, 0.0),
	"silver": Color(0.75, 0.75, 0.75),
	"gold": Color(1.0, 0.84, 0.0),
	"transparent": Color.TRANSPARENT,
}


## A value of `type` (TYPE_INT, TYPE_FLOAT, TYPE_BOOL; TYPE_NIL infers). null when it can't be read.
static func read(text: String, type: int) -> Variant:
	match type:
		TYPE_NIL:
			return infer(text)
		TYPE_INT:
			return read_int(text)
		TYPE_FLOAT:
			return read_float(text)
		TYPE_BOOL:
			return read_bool(text)
	return null


## The natural type of the text: int, float or bool, else the text unchanged. inf / nan stay text.
static func infer(text: String) -> Variant:
	var s := text.strip_edges()
	if _is_integer(s):
		var n: Variant = read_int(s)
		return text if n == null else n # out of range stays text instead of clamping
	if s.is_valid_float():
		return s.to_float()
	var truth: Variant = read_bool(s)
	return text if truth == null else truth


## An integer. "2.0" and "1e3" are whole numbers; "2.9" is refused, never truncated.
static func read_int(text: String) -> Variant:
	var s := text.strip_edges()
	if _is_integer(s):
		return _digits_to_int(s)
	if s.is_valid_float():
		var f := s.to_float()
		if float_fits(f) and f == floorf(f):
			return int(f)
	return null


static func read_float(text: String) -> Variant:
	var s := text.strip_edges()
	var word: Variant = _Keywords.float_of(s.to_lower())
	if word != null:
		return word
	if not _prefix_of(s).is_empty():
		var n: Variant = _digits_to_int(s)
		return null if n == null else float(n)
	return s.to_float() if s.is_valid_float() else null


## An int for whole-number text, a float for other numbers, null otherwise.
static func read_number(text: String) -> Variant:
	return read_int(text) if _is_integer(text.strip_edges()) else read_float(text)


## The bool rule for Bool(), bool params and conditions.
## Numbers: zero (and nan) is false. Text: true / false (any case), a number, or "" (false).
## null for any other text or type, so params refuse it. Conditions also read no / off as false.
static func to_bool(value: Variant) -> Variant:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0 and not is_nan(value)
	if not (value is String or value is StringName):
		return null
	var text := String(value).strip_edges()
	if text.is_empty():
		return false
	var n: Variant = read_float(text)
	if n != null:
		return to_bool(n)
	var word := text.to_lower()
	if word in _TRUE_WORDS:
		return true
	if word in _FALSE_WORDS:
		return false
	return null


## Strictly the words true / false.
static func read_bool(text: String) -> Variant:
	return _Keywords.bool_of(text.strip_edges().to_lower())


## "#hex" or a color name; null otherwise.
static func read_color(text: String) -> Variant:
	var s := text.strip_edges()
	if s.begins_with("#"):
		return Color.html(s) if Color.html_is_valid(s) else null
	return NAMED_COLORS.get(s.to_lower())


## True when the text is written as an integer but does not fit in 64 bits.
static func is_out_of_range(text: String) -> bool:
	var s := text.strip_edges()
	return _is_integer(s) and _digits_to_int(s) == null


## int(f) is undefined for NaN, inf and anything outside 64 bits.
static func float_fits(f: float) -> bool:
	return is_finite(f) and f >= -9223372036854775808.0 and f < 9223372036854775808.0


static func _prefix_of(s: String) -> String:
	var prefix := s.trim_prefix("+" if s.begins_with("+") else "-").left(2).to_lower()
	return prefix if _BASES.has(prefix) else ""


static func _is_integer(s: String) -> bool:
	return s.is_valid_int() or not _prefix_of(s).is_empty() and _is_digits(s)


static func _is_digits(s: String) -> bool:
	var body := s.substr(2 if s[0] != "+" and s[0] != "-" else 3).to_lower()
	var digits: String = _BASES[_prefix_of(s)]
	if body.is_empty():
		return false
	for ch in body:
		if not digits.contains(ch):
			return false
	return true


# Per base: the smallest int divided by the base, rounded towards zero.
const _MIN_BEFORE_SHIFT := {
	2: -4611686018427387904,
	8: -1152921504606846976,
	10: -922337203685477580,
	16: -576460752303423488,
}


# Accumulates as a negative number, so that the smallest int fits too. null on overflow.
static func _digits_to_int(s: String) -> Variant:
	var negative := s.begins_with("-")
	var body := s.substr(1) if negative or s.begins_with("+") else s
	var digits := "0123456789"
	var prefix := _prefix_of(s)
	if not prefix.is_empty():
		digits = _BASES[prefix]
		body = body.substr(2)
	var base := digits.length()
	var value := 0
	var lowest := -_INT_MAX - 1
	for ch in body.to_lower():
		var d := digits.find(ch)
		# The first test keeps `value * base` from overflowing.
		if value < _MIN_BEFORE_SHIFT[base] or value * base < lowest + d:
			return null
		value = value * base - d
	if negative:
		return value
	return null if value == lowest else -value
