## One lexed token: its kind, its source span, its decoded text and how the highlighter paints it.
extends RefCounted

## Kinds of token the lexer produces.
enum Type {
	WORD,
	NUMBER,
	STRING, # plain "..." (escapes decoded) or raw r"..." (verbatim); the token includes any prefix
	QUOTE_OPEN, # starts a template: the template quote (setting) or t"..."; value is the quote character
	TEXT, # literal run inside a template (decoded)
	QUOTE_CLOSE,
	DOLLAR,
	LBRACE,
	NAME, # variable name
	QMARK,
	COLON,
	RBRACE,
	LBRACKET,
	RBRACKET,
	LCURLY, # '{' opening a dictionary
	RCURLY,
	LPAREN,
	RPAREN,
	COMMA,
	SEMI,
	AND, # '&&': run the next command only if the previous one succeeded
	OR, # '||': run the next command only if the previous one failed
	COMMENT,
	END,
}

## What the highlighter paints. Lexer presets what it knows; the parser overrides WORD roles.
enum Role {
	NONE,
	COMMAND,
	CTOR_TYPE,
	STRING,
	NUMBER,
	VAR_SIGIL,
	VAR_NAME,
	COMMENT,
	PUNCT,
	KEY, # dictionary key (set by the parser)
	ERROR,
	ESCAPE, # a consumed escape sequence inside a string (\n, \\, \", ...)
}

## Characters after a backslash that the lexer consumes (keep in sync with Lexer._unescape).
const ESCAPES := "ntr\\\"'`$"

var type: int
var start: int
var end: int # exclusive, source offset
var value: String # decoded content (string body, variable name, word text)
var glued: bool # no whitespace between the previous token and this one
var role: int = Role.NONE


func _init(p_type: int, p_start: int, p_end: int, p_value := "", p_glued := false) -> void:
	type = p_type
	start = p_start
	end = p_end
	value = p_value
	glued = p_glued


## True for a raw string token, r"...": its text is verbatim, so it has no escape sequences.
## `text` is the source the token was lexed from (the prefix letter is part of the token).
func is_raw(text: String) -> bool:
	return type == Type.STRING and text[start] == "r"


func _to_string() -> String:
	return "%s%s[%d,%d)%s" % [
		"~" if glued else "",
		str(Type.find_key(type)),
		start,
		end,
		(" '%s'" % value) if not value.is_empty() else "",
	]
