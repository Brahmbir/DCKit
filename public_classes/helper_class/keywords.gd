# keywords.gd
# The bare words the command language reads as values instead of text, in one place. The lexer,
# parser, autocomplete, analyzer and the type writer all take them from here.
extends RefCounted

const TRUE := "true"
const FALSE := "false"
const NULL := "null"
const INF_WORD := "inf"
const NEG_INF := "-inf"
const NAN_WORD := "nan"

## Words that lex as plain words but are values (inf, -inf and nan lex as numbers).
const WORDS := [TRUE, FALSE, NULL]
const BOOLS := [TRUE, FALSE]
const FLOATS := [INF_WORD, NEG_INF, NAN_WORD]
## Every keyword: text equal to one of these must be quoted to stay text.
const ALL := [TRUE, FALSE, NULL, INF_WORD, NEG_INF, NAN_WORD]


## true / false for the words, null for anything else.
static func bool_of(text: String) -> Variant:
	match text:
		TRUE:
			return true
		FALSE:
			return false
	return null


## The float a word stands for: inf, -inf, +inf, nan (sign included); null for anything else.
static func float_of(text: String) -> Variant:
	match text.lstrip("+-"):
		INF_WORD:
			return -INF if text.begins_with("-") else INF
		NAN_WORD:
			return NAN
	return null


## "nan", "inf" or "-inf" for a float without digits, "" for an ordinary number.
static func float_word(f: float) -> String:
	if is_nan(f):
		return NAN_WORD
	if is_inf(f):
		return INF_WORD if f > 0.0 else NEG_INF
	return ""
