## Turns one command line into tokens. Never throws: anything it cannot read becomes a token plus an
## entry in `diagnostics`, so the parser always gets a complete list ending in END.
extends RefCounted

## What the lexer is currently inside; it decides which characters end a bare word.
enum Mode {
	CODE,
	TEMPLATE,
	BRACE,
	ARRAY,
	DICT,
	PAREN,
}

const Token := _DCKitNS.Analyzer.Token
const TokenType := Token.Type
const Role := Token.Role
const Diagnostic := DCAnalysisResult.Diagnostic
const Keywords := _DCKitNS.Keywords

const C_DQUOTE := KEY_QUOTEDBL
const C_SQUOTE := KEY_APOSTROPHE
const C_BACKTICK := KEY_QUOTELEFT
const C_HASH := KEY_NUMBERSIGN
const C_DOLLAR := KEY_DOLLAR
const C_AMP := KEY_AMPERSAND
const C_PIPE := KEY_BAR
const C_LPAREN := KEY_PARENLEFT
const C_RPAREN := KEY_PARENRIGHT
const C_COMMA := KEY_COMMA
const C_DOT := KEY_PERIOD
const C_COLON := KEY_COLON
const C_SEMI := KEY_SEMICOLON
const C_QMARK := KEY_QUESTION
const C_LBRACKET := KEY_BRACKETLEFT
const C_RBRACKET := KEY_BRACKETRIGHT
const C_BACKSLASH := KEY_BACKSLASH
const C_LBRACE := KEY_BRACELEFT
const C_RBRACE := KEY_BRACERIGHT
const C_PREFIX_PATH := 0x5e # '^'
const C_PREFIX_RAW := 0x72 # 'r'
const C_PREFIX_TEMPLATE := 0x74 # 't'
const WS_CHARS := " \t\n\r"
const ASCII_LIMIT := 128 # codes at or above this are always plain word / text content

# Per-ASCII-code flags. Non-ASCII has none: it is always plain word / text content.
const F_WS := 1
const F_END := 2 # always terminates a bare word
const F_IDS := 4 # variable-name start
const F_IDC := 8 # variable-name continuation
const F_MAYBE := 16 # terminates a bare word only in some modes (: ] })
const F_DIGIT := 32
const F_NUM := 64 # can start a number: digit + - . and the first letter of inf / nan

# Past this many unclosed constructs the input is junk: the problem is still reported, but the quick fix
# (which would insert that many closers, and take quadratic time to build) is skipped.
const MAX_FIX_DEPTH := 32
# The escapes besides the quote and dollar ones, which stand for themselves (Token.ESCAPES).
const _ESCAPED := { "n": "\n", "t": "\t", "r": "\r" }

const _ROLE := {
	TokenType.NUMBER: Role.NUMBER,
	TokenType.STRING: Role.STRING,
	TokenType.QUOTE_OPEN: Role.STRING,
	TokenType.TEXT: Role.STRING,
	TokenType.QUOTE_CLOSE: Role.STRING,
	TokenType.DOLLAR: Role.VAR_SIGIL,
	TokenType.LBRACE: Role.VAR_SIGIL,
	TokenType.RBRACE: Role.VAR_SIGIL,
	TokenType.QMARK: Role.VAR_SIGIL,
	TokenType.COLON: Role.VAR_SIGIL,
	TokenType.NAME: Role.VAR_NAME,
	TokenType.COMMENT: Role.COMMENT,
	TokenType.LPAREN: Role.PUNCT,
	TokenType.RPAREN: Role.PUNCT,
	TokenType.COMMA: Role.PUNCT,
	TokenType.SEMI: Role.PUNCT,
	TokenType.LBRACKET: Role.PUNCT,
	TokenType.RBRACKET: Role.PUNCT,
	TokenType.LCURLY: Role.PUNCT,
	TokenType.RCURLY: Role.PUNCT,
	TokenType.AND: Role.PUNCT,
	TokenType.OR: Role.PUNCT,
}

# Mode.TEMPLATE is closed by the quote that opened it (see _closers_from).
const _CLOSER := { Mode.BRACE: "}", Mode.ARRAY: "]", Mode.DICT: "}", Mode.PAREN: ")" }

static var _cls: PackedByteArray = _build_cls()
static var _role_of: PackedInt32Array = _build_roles()
static var _number: RegEx = _build_number()

## Results of the last lex() call.
var tokens: Array = []
var diagnostics: Array = []

var _s := ""
var _last_end := -1
var _template_quote := -1 # -1 when no quote starts a template
var _n := 0
var _i := 0
var _modes: Array[int] = []
var _opens: Array[int] = [] # source offset of the construct that pushed each mode


static func _build_cls() -> PackedByteArray:
	var t := PackedByteArray()
	t.resize(ASCII_LIMIT)
	for ch in WS_CHARS:
		t[ch.unicode_at(0)] = F_WS | F_END
	for c in [C_HASH, C_DQUOTE, C_SQUOTE, C_BACKTICK, C_DOLLAR, C_LPAREN, C_RPAREN, C_COMMA, C_SEMI]:
		t[c] |= F_END
	for c in [C_COLON, C_RBRACKET, C_RBRACE, C_AMP, C_PIPE]:
		t[c] |= F_MAYBE
	for c in range(KEY_A, KEY_Z + 1):
		t[c] |= F_IDS | F_IDC
		t[char(c).to_lower().unicode_at(0)] |= F_IDS | F_IDC
	t[KEY_UNDERSCORE] |= F_IDS | F_IDC
	for c in range(KEY_0, KEY_9 + 1):
		t[c] |= F_IDC | F_DIGIT | F_NUM
	for c in [KEY_PLUS, KEY_MINUS, C_DOT]:
		t[c] |= F_NUM
	for word in [Keywords.INF_WORD, Keywords.NAN_WORD]:
		t[word.unicode_at(0)] |= F_NUM
	return t


static func _build_roles() -> PackedInt32Array:
	var t := PackedInt32Array()
	t.resize(TokenType.size())
	for type in _ROLE:
		t[type] = _ROLE[type]
	return t


static func _build_number() -> RegEx:
	var r := RegEx.new()
	r.compile(
		"^[+-]?(?:%s|%s|0[xX][0-9a-fA-F]+|0[bB][01]+|(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][+-]?\\d+)?)$"
		% [Keywords.INF_WORD, Keywords.NAN_WORD]
	)
	return r


func _init() -> void:
	_template_quote = _DCKitSetting.get_template_quote_char()


#region PUBLIC
## Never fails. Returns the token list (always ends with END); problems land in `diagnostics`.
func lex(text: String) -> Array:
	_s = text
	_n = text.length()
	_i = 0
	tokens = []
	diagnostics = []
	_last_end = -1
	_modes = [Mode.CODE]
	_opens = [0]

	while _i < _n:
		if _modes.back() == Mode.TEMPLATE:
			_step_template()
		else:
			_step_code()

	for k in range(1, _modes.size()):
		if _modes[k] != Mode.PAREN: # the parser owns unclosed '('
			_unclosed(k, _n, 0, "input ends here")
	_push(TokenType.END, _n, _n)
	return tokens
#endregion


#region CODE / BRACE / ARRAY / DICT / PAREN MODES
func _step_code() -> void:
	_skip_ws()
	if _i >= _n:
		return

	var c := _s.unicode_at(_i)
	match c:
		C_HASH: # put in QUOTE to use `#` like "#ffffff"
			_push(TokenType.COMMENT, _i, _n, _s.substr(_i + 1))
			_i = _n
		C_LPAREN:
			_open(TokenType.LPAREN, Mode.PAREN)
		C_RPAREN:
			if not _close(c):
				_punct(TokenType.RPAREN)
		C_COMMA:
			_punct(TokenType.COMMA)
		C_SEMI:
			_punct(TokenType.SEMI)
		C_AMP, C_PIPE:
			# Only the doubled form is an operator: a single '&' or '|' is ordinary text (a=1&b=2).
			if _i + 1 < _n and _s.unicode_at(_i + 1) == c:
				_push(TokenType.AND if c == C_AMP else TokenType.OR, _i, _i + 2)
				_i += 2
			elif _starts_prefixed_string(c):
				_lex_quoted()
			else:
				_lex_word()
		C_LBRACKET:
			_open(TokenType.LBRACKET, Mode.ARRAY)
		C_LBRACE:
			_open(TokenType.LCURLY, Mode.DICT)
		C_RBRACKET, C_RBRACE:
			if not _close(c):
				_lex_word()
		C_COLON:
			if _modes.back() == Mode.DICT:
				_punct(TokenType.COLON)
				tokens.back().role = Role.PUNCT
			else:
				_lex_word()
		C_DQUOTE, C_SQUOTE, C_BACKTICK:
			_lex_quoted()
		C_DOLLAR:
			_lex_variable()
		_:
			if _starts_prefixed_string(c):
				_lex_quoted()
			else:
				_lex_word()


func _lex_word() -> void:
	var start := _i
	_i += 1 # callers guarantee the first char belongs to the word; this also guarantees progress
	while _i < _n:
		var c := _s.unicode_at(_i)
		if c < ASCII_LIMIT:
			var f := _cls[c]
			if (f & F_END) != 0 or ((f & F_MAYBE) != 0 and _stops(c)):
				break
		_i += 1
	var raw := _s.substr(start, _i - start)
	_push(TokenType.NUMBER if _is_number(raw) else TokenType.WORD, start, _i, raw)
	if Keywords.WORDS.has(raw):
		tokens.back().role = Role.NUMBER # true / false / null are painted like numbers (as inf / nan are)


func _stops(c: int) -> bool:
	match c:
		C_AMP, C_PIPE:
			return _i + 1 < _n and _s.unicode_at(_i + 1) == c # '&&' / '||' end a word
		C_COLON:
			return _modes.back() == Mode.DICT
		C_RBRACKET:
			return _modes.has(Mode.ARRAY)
		_:
			return _modes.has(Mode.DICT) or _modes.has(Mode.BRACE)


func _is_number(raw: String) -> bool:
	if not _has(raw.unicode_at(0), F_NUM):
		return false
	return _number.search(raw) != null


# True when `c` is a string prefix directly followed by a quote: r"..." t"..." ^"..." &"...".
func _starts_prefixed_string(c: int) -> bool:
	if c not in [C_PREFIX_RAW, C_PREFIX_TEMPLATE, C_PREFIX_PATH, C_AMP]:
		return false
	if _i + 1 >= _n:
		return false
	var q := _s.unicode_at(_i + 1)
	return q == C_DQUOTE or q == C_SQUOTE or q == C_BACKTICK


# A quoted string, with an optional prefix letter right before the quote:
#   r"..."  raw       no escapes, no ${...}; ends at the first matching quote
#   t"..."  template  escapes and ${...}
#   ^"..."  NodePath  escapes only
#   &"..."  StringName  escapes only
#   "..."   a template when the quote is the template quote (setting), else plain: escapes only
func _lex_quoted() -> void:
	var start := _i
	var c := _s.unicode_at(_i)
	var raw := false
	var template := false
	if c == C_PREFIX_RAW or c == C_PREFIX_TEMPLATE:
		raw = c == C_PREFIX_RAW
		template = not raw
		_i += 1
		c = _s.unicode_at(_i)
	elif c == C_PREFIX_PATH or c == C_AMP:
		_i += 1
		c = _s.unicode_at(_i)
	else:
		template = c == _template_quote
	if template:
		_push(TokenType.QUOTE_OPEN, start, _i + 1, char(c))
		_modes.push_back(Mode.TEMPLATE)
		_opens.push_back(_i) # the quote itself: it also tells which character closes the template
		_i += 1
	else:
		_lex_string(start, raw)


# `_i` is on the opening quote; `start` is where the token begins (the prefix letter, if any).
func _lex_string(start: int, raw: bool) -> void:
	var quote_at := _i
	var quote := _s.unicode_at(_i)
	_i += 1
	var body := ""
	var run := _i
	while _i < _n:
		var c := _s.unicode_at(_i)
		if c == C_BACKSLASH and _i + 1 < _n and not raw:
			body += _s.substr(run, _i - run) + _unescape(_s[_i + 1])
			_i += 2
			run = _i
		elif c == quote:
			body += _s.substr(run, _i - run)
			_i += 1
			_push(TokenType.STRING, start, _i, body)
			return
		else:
			_i += 1
	body += _s.substr(run, _i - run)
	_push(TokenType.STRING, start, _n, body)
	var q := char(quote)
	_diag("Unterminated string. Expected closing quote (%s)." % q, quote_at, 1) \
			.with_related(_n, 0, "input ends here") \
			.with_fix("Add closing %s" % q, _n, _n, q)
#endregion


#region NESTING
func _open(type: int, mode: int) -> void:
	_modes.push_back(mode)
	_opens.push_back(_i)
	_punct(type)


# Closes the nearest matching construct. Anything still open above it is reported and
# discarded, so one stray bracket does not swallow the rest of the line.
func _close(c: int) -> bool:
	var k := -1
	for j in range(_modes.size() - 1, 0, -1):
		var m := _modes[j]
		if m == Mode.TEMPLATE:
			break # never close across a string boundary
		if (c == C_RBRACKET and m == Mode.ARRAY) \
				or (c == C_RPAREN and m == Mode.PAREN) \
				or (c == C_RBRACE and (m == Mode.DICT or m == Mode.BRACE)):
			k = j
			break
	if k < 0:
		return false

	for j in range(k + 1, _modes.size()):
		if _modes[j] != Mode.PAREN:
			_unclosed(j, _i, 1, "found '%s' here" % char(c))

	var type: int
	match _modes[k]:
		Mode.ARRAY:
			type = TokenType.RBRACKET
		Mode.PAREN:
			type = TokenType.RPAREN
		Mode.DICT:
			type = TokenType.RCURLY
		_:
			type = TokenType.RBRACE
	_modes.resize(k)
	_opens.resize(k)
	_punct(type)
	return true


func _unclosed(k: int, at: int, rel_len: int, rel_msg: String) -> void:
	if diagnostics.size() >= DCAnalysisResult.MAX_DIAGNOSTICS:
		return
	var open_at := _opens[k]

	var d: Diagnostic
	match _modes[k]:
		Mode.TEMPLATE:
			d = _diag("Unterminated string. Expected closing '%s'." % _s[open_at], open_at, 1)
		Mode.BRACE:
			d = _diag("Unclosed '${'. Expected '}'.", open_at, 2)
		Mode.ARRAY:
			d = _diag("Unclosed '['. Expected ']'.", open_at, 1)
		_:
			d = _diag("Unclosed '{'. Expected '}'.", open_at, 1)

	d.with_related(at, rel_len, rel_msg)
	if _modes.size() - k <= MAX_FIX_DEPTH:
		var closers := _closers_from(k)
		d.with_fix("Add closing '%s'" % closers, at, at, closers)


# Closing text, innermost first, for every open construct from `k` up to the top.
func _closers_from(k: int) -> String:
	var out := ""
	for j in range(_modes.size() - 1, k - 1, -1):
		out += _s[_opens[j]] if _modes[j] == Mode.TEMPLATE else _CLOSER[_modes[j]]
	return out
#endregion


#region VARIABLES
func _lex_variable() -> void:
	var start := _i
	_punct(TokenType.DOLLAR)
	if _i < _n and _s.unicode_at(_i) == C_LBRACE:
		_lex_braced(start)
	else:
		_lex_compact(start)


# $name (modifiers only exist inside braces: ${name?} ${name:fallback})
func _lex_compact(start: int) -> void:
	var c := _s.unicode_at(_i) if _i < _n else -1
	if not _has(c, F_IDS):
		if _has(c, F_DIGIT):
			var end := _i
			while end < _n and _has(_s.unicode_at(end), F_IDC):
				end += 1
			_diag(
				"Numbered variables ($1, $2 ...) are reserved for script arguments.",
				start,
				end - start,
			)
			_i = end
			return
		_diag("Expected a variable name after '$'.", start, 1) \
				.with_hint("To write a literal '$', put it in quotes: '$'.") \
				.with_fix("Quote the '$'", start, start + 1, "'$'")
		return
	var name_start := _i
	while _i < _n and _has(_s.unicode_at(_i), F_IDC):
		_i += 1
	_push(TokenType.NAME, name_start, _i, _s.substr(name_start, _i - name_start))


# ${name}  ${name!}  ${name?}  ${name:fallback}   (whitespace allowed inside)
func _lex_braced(start: int) -> void:
	_push(TokenType.LBRACE, _i, _i + 1)
	_i += 1
	_modes.push_back(Mode.BRACE)
	_opens.push_back(start)
	_skip_ws()

	var name_start := _i
	while _i < _n:
		var c := _s.unicode_at(_i)
		if (
			_has(c, F_END) or c == C_RBRACE or c == C_COLON
			or c == C_QMARK or c == C_DOT or c == C_LBRACKET
		):
			break
		_i += 1
	var name := _s.substr(name_start, _i - name_start)

	if name.is_empty():
		_diag("Empty variable name in '${...}'.", start, maxi(_i - start, 2)) \
				.with_hint("Write a name between the braces, e.g. ${name}.")
	else:
		_push(TokenType.NAME, name_start, _i, name)
		var bad := _first_invalid_name_char(name)
		if bad >= 0:
			tokens.back().role = Role.ERROR
			var ch := name[bad]
			var msg := "Numbered variables ($1, $2 ...) are reserved for script arguments."
			if ch == "!":
				msg = "'!' is not a modifier."
			elif not (bad == 0 and ch.is_valid_int()):
				msg = "Invalid character '%s' in variable name '%s'." % [ch, name]
			_diag(msg, name_start + bad, 1) \
					.with_hint(
				"Names use letters, digits and '_'. Use ${name?} for optional or ${name:fallback} for a default."
			)
	_skip_ws()
	if _i < _n and (_s.unicode_at(_i) == C_DOT or _s.unicode_at(_i) == C_LBRACKET):
		var path_start := _i # reserved: ${name.key} and ${name[0]}
		while _i < _n and not (_s.unicode_at(_i) in [C_RBRACE, C_COLON, C_QMARK]):
			_i += 1
		_diag("Reaching inside a variable is not supported yet.", path_start, _i - path_start) \
				.with_hint("Read the whole variable with ${%s}." % name)
	_modifier()


func _modifier() -> void:
	if _i >= _n:
		return
	match _s.unicode_at(_i):
		C_QMARK:
			_punct(TokenType.QMARK)
		C_COLON:
			_punct(TokenType.COLON)


func _first_invalid_name_char(name: String) -> int:
	for i in name.length():
		var c := name.unicode_at(i)
		var ok := _has(c, F_IDS if i == 0 else F_IDC)
		if not ok:
			return i
	return -1
#endregion


#region TEMPLATE MODE
# Text until '"' or '${'. Only the braced form interpolates; '\$' escapes a dollar.
func _step_template() -> void:
	var quote := _s.unicode_at(_opens.back()) # the quote that opened this template
	var start := _i
	var body := ""
	var run := _i
	var stop := 0 # 0 = end of input, 1 = closing quote, 2 = '${'
	while _i < _n:
		var c := _s.unicode_at(_i)
		if c == quote:
			stop = 1
			break
		if c == C_BACKSLASH and _i + 1 < _n:
			body += _s.substr(run, _i - run) + _unescape(_s[_i + 1])
			_i += 2
			run = _i
		elif c == C_DOLLAR:
			var nxt := _s.unicode_at(_i + 1) if _i + 1 < _n else -1
			if nxt == C_LBRACE:
				stop = 2
				break
			if _has(nxt, F_IDS):
				_hint_bare_dollar(_i)
			_i += 1
		else:
			_i += 1
	body += _s.substr(run, _i - run)

	if _i > start:
		_push(TokenType.TEXT, start, _i, body)

	match stop:
		1:
			_modes.pop_back()
			_opens.pop_back()
			_punct(TokenType.QUOTE_CLOSE)
		2:
			_lex_variable()


func _hint_bare_dollar(at: int) -> void:
	var e := at + 1
	while e < _n and _has(_s.unicode_at(e), F_IDC):
		e += 1
	var name := _s.substr(at + 1, e - at - 1)
	_diag("'$%s' is not interpolated inside a string." % name, at, e - at, Diagnostic.Severity.HINT) \
			.with_hint("Use ${%s} to insert the variable, or '\\$' for a literal dollar." % name) \
			.with_fix("Change to ${%s}" % name, at, e, "${%s}" % name)
#endregion


#region HELPERS
## True when the character code can start a variable or command name.
static func is_ident_start(c: int) -> bool:
	return _has(c, F_IDS)


## True when the character code can continue a variable or command name.
static func is_ident_char(c: int) -> bool:
	return _has(c, F_IDC)


static func is_digit(c: int) -> bool:
	return _has(c, F_DIGIT)


static func _has(c: int, flag: int) -> bool:
	if c < ASCII_LIMIT:
		return c >= 0 and (_cls[c] & flag) != 0
	# Past ASCII only identifier characters are classified, by Godot's Unicode rules.
	if flag & F_IDC:
		return ("_" + char(c)).is_valid_unicode_identifier()
	return flag & F_IDS != 0 and char(c).is_valid_unicode_identifier()


func _push(type: int, start: int, end: int, value := "") -> void:
	var t := Token.new(type, start, end, value, start == _last_end)
	t.role = _role_of[type]
	tokens.append(t)
	_last_end = end


func _punct(type: int) -> void:
	_push(type, _i, _i + 1)
	_i += 1


func _skip_ws() -> void:
	while _i < _n and _has(_s.unicode_at(_i), F_WS):
		_i += 1


# Known escapes are consumed. Anything else keeps its backslash ("C:\\path" stays as typed).
func _unescape(c: String) -> String:
	if _ESCAPED.has(c):
		return _ESCAPED[c]
	return c if Token.ESCAPES.contains(c) else "\\" + c


func _diag(msg: String, pos: int, len: int, sev := Diagnostic.Severity.ERROR) -> Diagnostic:
	var d := Diagnostic.new(msg, pos, len, sev, Diagnostic.Source.LEXER)
	diagnostics.append(d)
	return d
#endregion
