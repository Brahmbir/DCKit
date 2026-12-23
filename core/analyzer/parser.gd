## Turns the lexer's tokens into commands (an AST) and reports syntax problems in `diagnostics`.
extends RefCounted

const Nodes := _DCKitNS.Analyzer.Nodes
const Names := _DCKitNS.Analyzer.Names
const Token := _DCKitNS.Analyzer.Token
const TT := Token.Type
const Role := Token.Role
const Keywords := _DCKitNS.Keywords
const Diagnostic := DCAnalysisResult.Diagnostic

# Nodes stay reachable as Parser.<Name> for the executor / analyzer / autocomplete.
const AstNode := Nodes.AstNode
const NullNode := Nodes.NullNode
const Link := Nodes.Link
const FloatConstNode := Nodes.FloatConstNode
const CommandNode := Nodes.CommandNode
const GroupNode := Nodes.GroupNode
const StringNode := Nodes.StringNode
const TemplateNode := Nodes.TemplateNode
const VariableNode := Nodes.VariableNode
const TypeNode := Nodes.TypeNode
const ArrayNode := Nodes.ArrayNode
const DictEntry := Nodes.DictEntry
const DictNode := Nodes.DictNode
const ErrorNode := Nodes.ErrorNode

const _VALUE_START := {
	TT.WORD: true,
	TT.NUMBER: true,
	TT.STRING: true,
	TT.QUOTE_OPEN: true,
	TT.DOLLAR: true,
	TT.LPAREN: true,
	TT.LBRACKET: true,
	TT.LCURLY: true,
}

## How many brackets may nest before the rest of that construct is skipped with a "too deep" error.
var max_depth := 32
## Problems found by the last parse_chain() call.
var diagnostics: Array = []

var _t: Array = []
var _p := 0
var _src := ""
var _closers: Array[int] = [] # closing token type of every open bracketed context
var _comma_ok: Array[bool] = [] # does ',' belong to that context
var _closer_count := { }
var _last_err := -1
var _unwind_at := -1
var _unwind_text := ""


#region PUBLIC
## Never fails: always returns the commands it could recognise, problems go to `diagnostics`.
## Recovery model: every context knows its own closing token; on trouble the parser reports
## once, skips only what it must, and resumes at the nearest token an enclosing context owns.
func parse_chain(tokens: Array, source := "") -> Array:
	_t = _with_end(tokens)
	_src = source
	_p = 0
	_closers = []
	_comma_ok = []
	_closer_count = { }
	_last_err = -1
	_unwind_at = -1
	_unwind_text = ""
	diagnostics = []

	var out: Array = []
	var link := Link.ALWAYS
	var dangling: Token = null # a '&&' / '||' still waiting for its right-hand command
	var fresh := true # no command since the last separator
	while _peek().type != TT.END:
		var t := _peek()
		match t.type:
			TT.COMMENT:
				_next()
			TT.SEMI:
				_report_dangling(dangling)
				dangling = null
				link = Link.ALWAYS
				fresh = true
				_next()
			TT.AND, TT.OR:
				if fresh:
					_error("Expected a command before '%s'." % _text(t), t.start, t.end - t.start) \
							.with_hint("Write: first_command %s second_command" % _text(t))
				else:
					dangling = t
				link = Link.AND if t.type == TT.AND else Link.OR
				fresh = true
				_next()
			_:
				var cmd := _parse_command(null)
				cmd.link = link
				link = Link.ALWAYS
				dangling = null
				fresh = false
				if _is_sep(_peek().type):
					cmd.semi_pos = _peek().start
				out.append(cmd)
	_report_dangling(dangling)
	return out


func _report_dangling(op: Token) -> void:
	if op != null:
		_error("Expected a command after '%s'." % _text(op), op.start, op.end - op.start)


func _is_sep(type: int) -> bool:
	return type == TT.SEMI or type == TT.AND or type == TT.OR
#endregion


#region COMMANDS
func _parse_command(open: Token) -> CommandNode:
	var t := _peek()
	var cmd: CommandNode
	if t.type == TT.WORD or t.type == TT.NUMBER:
		_next()
		cmd = CommandNode.new(t.value, t.start)
		var err := Names.command_name_error(t.value)
		if err.is_empty():
			t.role = Role.COMMAND
		else:
			cmd.bad = true
			t.role = Role.ERROR
			_error(err[1], t.start + err[0], 1).with_hint(Names.COMMAND_HINT)
	else:
		cmd = CommandNode.new("", t.start)
		cmd.bad = true
		cmd.end_pos = t.start
		var stray := _bad_command_start(t, open)
		if stray != null:
			cmd.args.append(stray)

	while true:
		var a := _peek()
		if a.type == TT.END or _is_stop(a.type):
			break
		var before := _p
		if a.type == TT.COMMENT:
			_next()
		elif _starts_value(a.type):
			cmd.args.append(_parse_value())
		else:
			_unexpected(a)
		if _p == before:
			_next()
	if not cmd.args.is_empty():
		cmd.end_pos = maxi(cmd.end_pos, cmd.args.back().end_pos)
	return cmd


func _bad_command_start(t: Token, open: Token) -> AstNode:
	if open != null and (t.type == TT.END or _is_stop(t.type)):
		_error("Expected a command name after '('.", open.start, 1)
		return null
	match t.type:
		TT.DOLLAR:
			_error("Command name cannot be a variable. Use a static name.", t.start, 1)
			return _parse_value()
		TT.STRING, TT.QUOTE_OPEN:
			_error("Command name cannot be a string.", t.start, 1)
			return _parse_value()
		TT.LPAREN, TT.LBRACKET, TT.LCURLY:
			_error("Expected a command name, found '%s'." % _text(t), t.start, 1)
			return _parse_value()
		_:
			_unexpected(t, "Expected a command name, found '%s'.")
			return null
#endregion


#region VALUES
func _parse_value() -> AstNode:
	var t := _peek()
	var node: AstNode
	match t.type:
		TT.WORD:
			var nx := _peek_next()
			if nx.type == TT.LPAREN and nx.glued:
				node = _parse_type()
			elif t.value == Keywords.NULL:
				var tok := _next()
				node = NullNode.new(tok.start, tok.end)
			else:
				node = _literal()
		TT.NUMBER:
			var special: Variant = Keywords.float_of(t.value) # inf and nan are numbers too
			if special != null:
				var tok := _next()
				node = FloatConstNode.new(special, tok.start, tok.end)
			else:
				node = _literal()
		TT.STRING:
			node = _literal()
		TT.QUOTE_OPEN:
			node = _parse_template()
		TT.DOLLAR:
			node = _parse_variable()
		TT.LPAREN:
			node = _parse_nested()
		TT.LBRACKET:
			node = _parse_array()
		TT.LCURLY:
			node = _parse_dict()
		_:
			return ErrorNode.new(t.start, t.start, true)
	_check_glued(node)
	return node


func _literal() -> StringNode:
	var t := _next()
	var node := StringNode.new(t.value, t.type == TT.STRING, t.start, t.end)
	if t.type == TT.STRING:
		match _text(t).left(1):
			"^":
				node.cast = TYPE_NODE_PATH
			"&":
				node.cast = TYPE_STRING_NAME
	return node


func _parse_nested() -> AstNode:
	if _too_deep():
		return _skip_too_deep()
	var open := _next()
	_push(TT.RPAREN, false)
	var group := _parse_group(open)
	var close := _close_or_report(open.start, 1, "'('", TT.RPAREN, ")")
	_pop(TT.RPAREN)
	group.start_pos = open.start
	group.open = close == null
	group.end_pos = close.end if close != null else _peek().start # open: where the closer would go
	return group


# Commands inside '( )', joined by ';', '&&', '||' like at the top level. One command and no
# separator stays a plain CommandNode; anything else becomes a GroupNode.
func _parse_group(open: Token) -> AstNode:
	var cmds: Array = []
	var link := Link.ALWAYS
	var dangling: Token = null
	var fresh := true
	var sep_seen := false
	while true:
		var t := _peek()
		if t.type == TT.END or (_is_stop(t.type) and not _is_sep(t.type)):
			break
		match t.type:
			TT.COMMENT:
				_next()
			TT.SEMI:
				_report_dangling(dangling)
				dangling = null
				link = Link.ALWAYS
				fresh = true
				sep_seen = true
				_next()
			TT.AND, TT.OR:
				if fresh:
					_error("Expected a command before '%s'." % _text(t), t.start, t.end - t.start) \
							.with_hint("Write: first_command %s second_command" % _text(t))
				else:
					dangling = t
				link = Link.AND if t.type == TT.AND else Link.OR
				fresh = true
				sep_seen = true
				_next()
			_:
				var cmd := _parse_command(open if cmds.is_empty() else null)
				cmd.link = link
				link = Link.ALWAYS
				dangling = null
				fresh = false
				if _is_sep(_peek().type):
					cmd.semi_pos = _peek().start
				cmds.append(cmd)
	_report_dangling(dangling)
	if cmds.is_empty():
		return _parse_command(open) # reports "Expected a command name after '('"
	if not sep_seen and cmds.size() == 1:
		return cmds[0]
	var group := GroupNode.new()
	group.commands = cmds
	return group


func _parse_type() -> AstNode:
	if _too_deep():
		return _skip_too_deep()
	var name_t := _next()
	var open := _next()
	var node := TypeNode.new(name_t.value, name_t.start)
	var err := Names.type_name_error(name_t.value)
	if err.is_empty():
		name_t.role = Role.CTOR_TYPE
	else:
		node.bad = true
		name_t.role = Role.ERROR
		_error(err[1], name_t.start + err[0], 1)
	var close := _parse_list(
		open.start,
		1,
		"'('",
		TT.RPAREN,
		")",
		func():
			node.parts.append(_parse_value()),
	)
	node.open = close == null
	node.end_pos = close.end if close != null else _peek().start
	return node


func _parse_array() -> AstNode:
	if _too_deep():
		return _skip_too_deep()
	var open := _next()
	var node := ArrayNode.new(open.start)
	var close := _parse_list(
		open.start,
		1,
		"'['",
		TT.RBRACKET,
		"]",
		func():
			node.items.append(_parse_value()),
	)
	node.open = close == null
	node.end_pos = close.end if close != null else _peek().start
	return node


func _parse_template() -> AstNode:
	var open := _next()
	var node := TemplateNode.new(open.start)
	var closed := false
	var interpolates := false
	while true:
		var t := _peek()
		if t.type == TT.TEXT:
			_next()
			node.segments.append(StringNode.new(t.value, true, t.start, t.end))
		elif t.type == TT.DOLLAR:
			interpolates = true
			node.segments.append(_parse_variable())
		elif t.type == TT.QUOTE_CLOSE:
			node.end_pos = _next().end
			closed = true
			break
		else:
			break
	if not closed:
		node.open = true
		var at := _peek()
		node.end_pos = at.start
		var d := _error("Unterminated string. Expected closing '%s'." % open.value, open.end - 1, 1) \
				.with_related(at.start, 0, "input ends here")
		if _is_sep(at.type):
			d.with_hint(
				"'%s' always ends the command, even inside ${...}. Quote it to use it as text."
				% _text(at)
			)
		else:
			d.with_fix("Add closing '%s'" % open.value, at.start, at.start, open.value)
	if interpolates:
		return node
	var text := ""
	for s in node.segments:
		text += s.value
	var plain := StringNode.new(text, true, node.start_pos, node.end_pos)
	plain.open = node.open
	return plain
#endregion


#region VARIABLES
func _parse_variable() -> AstNode:
	var dollar := _next()
	var node := VariableNode.new("", false, dollar.start)
	node.end_pos = dollar.end
	var t := _peek()
	if t.type == TT.LBRACE and t.glued:
		return _parse_braced(node, dollar)
	if t.type == TT.NAME and t.glued:
		_next()
		node.name = t.value
		node.end_pos = t.end
		return node
	dollar.role = Role.ERROR # the lexer already explained why
	return ErrorNode.new(dollar.start, dollar.end)


func _parse_braced(node: VariableNode, dollar: Token) -> AstNode:
	if _too_deep():
		dollar.role = Role.ERROR
		return _skip_too_deep(dollar.start)
	_next() # '{'
	node.braced = true
	_push(TT.RBRACE, false)

	var name_t := _peek()
	if name_t.type == TT.NAME:
		_next()
		node.name = name_t.value
		node.end_pos = name_t.end
		node.bad = name_t.role == Role.ERROR
	else:
		node.bad = true # empty name: reported by the lexer
	_modifier(node)

	var close: Token = null
	var r := _peek()
	if r.type == TT.RBRACE:
		close = _next()
	else:
		if r.type != TT.END and not _is_stop(r.type):
			_error("Expected '}' to close '${'.", r.start, maxi(r.end - r.start, 1)) \
					.with_hint(
				"A variable takes one modifier: ${name?fallback} or ${name:fallback}."
			)
			close = _recover_to(TT.RBRACE)
		if close == null:
			close = _close_or_report(dollar.start, 2, "'${'", TT.RBRACE, "}")
	_pop(TT.RBRACE)
	node.open = close == null
	node.end_pos = close.end if close != null else _peek().start
	return node


# The only modifiers, and only inside braces:
#   ${name?}          "" when the variable is missing
#   ${name?fallback}  the fallback when the variable is missing (null and "" are kept as they are)
#   ${name:}          "" when the variable is missing, null or empty
#   ${name:fallback}  the fallback when the variable is missing, null or empty
func _modifier(node: VariableNode) -> void:
	var t := _peek()
	match t.type:
		TT.QMARK:
			_next()
			node.modifier = "?"
			node.is_silent = true
			node.end_pos = t.end
			if _starts_value(_peek().type):
				var v := _peek()
				var lead := String(v.value).left(1) if v.type == TT.WORD and v.glued else ""
				if lead == ":" or lead == "?": # ${x?:b} and ${x??b}
					_error("'?%s' is not an operator." % lead, t.start, 2) \
							.with_hint("Use ${%s:fallback} (missing, null or empty) or ${%s?fallback} (missing only)."
					% [node.name, node.name]) \
							.with_fix("Use '%s'" % lead, t.start, v.start + 1, lead)
				node.fallback = _parse_value()
				node.end_pos = node.fallback.end_pos
		TT.COLON:
			_next()
			node.modifier = ":"
			node.is_silent = true
			node.end_pos = t.end
			if _starts_value(_peek().type):
				node.fallback = _parse_value()
				node.end_pos = node.fallback.end_pos
#endregion


#region COLLECTIONS
func _parse_dict() -> AstNode:
	if _too_deep():
		return _skip_too_deep()
	var open := _next()
	var node := DictNode.new(open.start)
	var seen := { }
	var close := _parse_list(
		open.start,
		1,
		"'{'",
		TT.RCURLY,
		"}",
		func():
			var e := _parse_entry()
			node.entries.append(e)
			if (
				(e.key is StringNode or e.key is NullNode or e.key is FloatConstNode)
				and not e.key.bad
			):
				var k: Variant = null
				if e.key is StringNode:
					k = e.key.literal()
				elif e.key is FloatConstNode:
					k = e.key.value
				if seen.has(k):
					var first: DictEntry = seen[k]
					_warn(
						"Duplicate key '%s'." % [k],
						e.key.start_pos,
						maxi(e.key.end_pos - e.key.start_pos, 1),
					) \
							.with_related(
						first.key.start_pos,
						maxi(first.key.end_pos - first.key.start_pos, 1),
						"first defined here",
					)
				else:
					seen[k] = e,
	)
	node.open = close == null
	node.end_pos = close.end if close != null else _peek().start
	return node


func _parse_entry() -> DictEntry:
	var e := DictEntry.new(_peek().start)
	e.key = _parse_key()
	e.end_pos = e.key.end_pos

	var t := _peek()
	if t.type == TT.COLON:
		_next()
		e.colon_pos = t.start
		if _starts_value(_peek().type):
			e.value = _parse_value()
		else:
			_error("Expected a value after ':'.", t.start, 1)
			e.value = ErrorNode.new(t.end, t.end, true)
			e.end_pos = _peek().start # the entry stays open until the next ',' or closer
	else:
		var k_len := maxi(e.key.end_pos - e.key.start_pos, 1)
		_error("Expected ':' after the key.", e.key.start_pos, k_len) \
				.with_hint("Write {key: value}.") \
				.with_fix("Add ':'", e.key.end_pos, e.key.end_pos, ":")
		e.value = (
			_parse_value()
			if _starts_value(t.type)
			else ErrorNode.new(e.key.end_pos, e.key.end_pos, true)
		)
	e.end_pos = maxi(e.end_pos, e.value.end_pos)
	return e


func _parse_key() -> AstNode:
	var t := _peek()
	match t.type:
		TT.WORD, TT.NUMBER, TT.STRING:
			if t.type != TT.STRING:
				var nx := _peek_next()
				if (
					t.value == Keywords.NULL or Keywords.float_of(t.value) != null
					or (t.type == TT.WORD and nx.type == TT.LPAREN and nx.glued)
				):
					return _parse_value()
			# numbers, true and false keep their value colour
			if t.type == TT.STRING or (t.type == TT.WORD and not Keywords.WORDS.has(t.value)):
				t.role = Role.KEY
			return _literal()
		TT.QUOTE_OPEN:
			var k := _parse_template()
			if k is TemplateNode:
				k.bad = true
				_error(
					"Dictionary keys must be literal text.",
					k.start_pos,
					maxi(k.end_pos - k.start_pos, 1),
				) \
						.with_hint("Variables can be values: {name: ${x}}.")
			return k
		TT.COLON:
			_error("Expected a key before ':'.", t.start, 1)
			return ErrorNode.new(t.start, t.start, true)
		TT.DOLLAR:
			var v := _parse_value()
			v.bad = true
			_error(
				"Variables are not supported as dictionary keys.",
				v.start_pos,
				maxi(v.end_pos - v.start_pos, 1),
			).with_hint("Use it as a value: {name: ${x}}.")
			return v
		_:
			var v := _parse_value()
			v.bad = true
			_error(
				"Dictionary keys must be a word, number, string, null or Type().",
				v.start_pos,
				maxi(v.end_pos - v.start_pos, 1),
			)
			return v


# Shared by constructors, arrays and dictionaries. Returns the closing token, or null.
func _parse_list(
	open_at: int,
	open_len: int,
	open_text: String,
	closer: int,
	close_text: String,
	item: Callable,
) -> Token:
	_push(closer, true)
	var expect_value := true
	while true:
		var t := _peek()
		if t.type == closer or t.type == TT.END:
			break
		if t.type == TT.COMMA:
			if expect_value:
				_error("Expected a value before ','.", t.start, 1)
			_next()
			expect_value = true
			continue
		if _is_stop(t.type):
			break
		var before := _p
		if _starts_value(t.type) or (closer == TT.RCURLY and t.type == TT.COLON):
			item.call()
			expect_value = false
			var n := _peek()
			if n.type == TT.COLON:
				_error("Unexpected ':' after the value.", n.start, 1) \
						.with_hint("Quote values that contain ':', e.g. \"res://x\".")
				_skip_glued_run()
			elif (
				n.type != TT.COMMA and n.type != closer
				and n.type != TT.END and not _is_stop(n.type)
			):
				_error(
					"Expected ',' or '%s' after the item." % close_text,
					n.start,
					maxi(n.end - n.start, 1),
				) \
						.with_hint("Separate items with commas.")
		else:
			_unexpected(t)
		if _p == before:
			_next()
	var close := _close_or_report(open_at, open_len, open_text, closer, close_text)
	_pop(closer)
	return close
#endregion


#region RECOVERY
const _PAIRS := {
	TT.LPAREN: TT.RPAREN,
	TT.LBRACKET: TT.RBRACKET,
	TT.LCURLY: TT.RCURLY,
	TT.LBRACE: TT.RBRACE,
}


func _push(closer: int, comma: bool) -> void:
	_closers.append(closer)
	_comma_ok.append(comma)
	_closer_count[closer] = _closer_count.get(closer, 0) + 1


func _pop(closer: int) -> void:
	_closers.pop_back()
	_comma_ok.pop_back()
	_closer_count[closer] -= 1


# A token some open context is waiting for: inner contexts must stop and leave it alone.
func _is_stop(type: int) -> bool:
	if _is_sep(type) or _closer_count.get(type, 0) > 0:
		return true
	return type == TT.COMMA and not _comma_ok.is_empty() and _comma_ok.back()


# Insertion recovery: pretend the closer was there, report once at the opener.
func _close_or_report(
	open_at: int,
	open_len: int,
	open_text: String,
	closer: int,
	close_text: String,
) -> Token:
	var t := _peek()
	if t.type == closer:
		_unwind_at = -1
		return _next()
	if _unwind_at != t.start:
		_unwind_at = t.start
		_unwind_text = ""
	_unwind_text += close_text
	var found := "input ends here" if t.type == TT.END else "found '%s' here" % _text(t)
	var d := _error("Unclosed %s. Expected '%s'." % [open_text, close_text], open_at, open_len) \
			.with_related(t.start, 0 if t.type == TT.END else t.end - t.start, found) \
			.with_fix("Add closing '%s'" % _unwind_text, t.start, t.start, _unwind_text)
	if _is_sep(t.type):
		d.with_hint(
			"'%s' always ends the command, even inside brackets. Quote it to use it as text."
			% _text(t)
		)
	return null


# The parser stops only at END and never bounds-checks, so a list that is empty or lacks END (the Lexer
# never produces one) would crash or loop forever. Complete it instead.
func _with_end(tokens: Array) -> Array:
	if not tokens.is_empty() and tokens.back().type == TT.END:
		return tokens
	var at: int = tokens.back().end if not tokens.is_empty() else 0
	var out := tokens.duplicate()
	out.append(Token.new(TT.END, at, at))
	return out


# Skips junk up to `target` (consumed, returned) or until an enclosing context takes over.
func _recover_to(target: int) -> Token:
	while true:
		var t := _peek()
		if t.type == target:
			return _next()
		if t.type == TT.END or _is_stop(t.type):
			return null
		t.role = Role.ERROR
		_next()
	return null


func _skip_glued_run() -> void:
	var t := _peek()
	t.role = Role.ERROR
	_next()
	while _peek().glued and _peek().type != TT.END and not _is_stop(_peek().type):
		_peek().role = Role.ERROR
		_next()


func _too_deep() -> bool:
	return _closers.size() >= max_depth


func _skip_too_deep(from := -1) -> AstNode:
	var start := _peek().start if from < 0 else from
	_error("Nesting is too deep (the limit is %d levels)." % max_depth, start, 1 if from < 0 else 2)
	var stack: Array[int] = []
	while _peek().type != TT.END and not _is_sep(_peek().type):
		var ty := _peek().type
		if _PAIRS.has(ty):
			stack.append(_PAIRS[ty])
		elif _PAIRS.values().has(ty):
			if not stack.is_empty() and stack.back() == ty:
				stack.pop_back()
			elif _is_stop(ty):
				break # enclosing context's closer: leave it
			elif stack.is_empty():
				_peek().role = Role.ERROR
				_next()
				break
		_peek().role = Role.ERROR
		_next()
		if stack.is_empty():
			break
	return ErrorNode.new(start, _prev_end())


func _unexpected(t: Token, template := "Unexpected '%s'.") -> void:
	var text := _text(t)
	match t.type:
		TT.COMMA:
			_error("Unexpected ','. Commas only separate items inside (), [] and {}.", t.start, 1) \
					.with_hint("Remove it, or quote the text: 'a,b'.")
		TT.RPAREN, TT.RBRACKET, TT.RCURLY, TT.RBRACE:
			_error("Unmatched '%s'." % text, t.start, 1)
		_:
			_error(template % text, t.start, maxi(t.end - t.start, 1))
	t.role = Role.ERROR
	_next()


func _check_glued(node: AstNode) -> void:
	var n := _peek()
	if not n.glued or not _starts_value(n.type):
		return
	if node.bad and node is ErrorNode:
		return
	var span := maxi(n.end - n.start, 1)
	if (
		node is VariableNode and not node.braced and n.type == TT.WORD
		and String(n.value).left(1) in ["?", "!", ":"]
	):
		var lead := String(n.value).left(1)
		var d := _error(
			"A variable modifier needs braces ('$%s%s')." % [node.name, lead],
			n.start,
			span,
		) \
				.with_hint(
			"Write ${%s?} for optional, or ${%s:fallback} for a default." % [node.name, node.name]
		)
		if n.value == "?":
			d.with_fix("Add braces", node.start_pos, n.end, "${%s?}" % node.name)
		elif (lead == ":" or lead == "?") and String(n.value).length() > 1:
			d.with_fix("Add braces", node.start_pos, n.end, "${%s%s}" % [node.name, n.value])
	elif node is VariableNode and node.modifier.is_empty():
		var d := _error("Text directly after '$%s'." % node.name, n.start, span) \
				.with_hint("Join text with a string: \"${%s}...\"." % node.name)
		if (n.type == TT.WORD or n.type == TT.NUMBER) and not _src.is_empty():
			var joined := "\"${%s}%s\"" % [node.name, n.value.replace("\\", "\\\\")]
			d.with_fix("Join into one string", node.start_pos, n.end, joined)
	else:
		_error("Expected a space before '%s'." % _text(n), n.start, span) \
				.with_hint(
			"Separate arguments with spaces. To join text, use a double-quoted string."
		)
#endregion


#region HELPERS
func _peek() -> Token:
	return _t[_p]


func _peek_next() -> Token:
	return _t[_p + 1] if _p + 1 < _t.size() else _t.back()


func _next() -> Token:
	var t: Token = _t[_p]
	if _p < _t.size() - 1:
		_p += 1
	return t


func _prev_end() -> int:
	return _t[_p - 1].end if _p > 0 else 0


func _starts_value(type: int) -> bool:
	return _VALUE_START.has(type)


func _text(t: Token) -> String:
	return _src.substr(t.start, t.end - t.start) if not _src.is_empty() else t.value


# Cascade guard: one report per source position.
func _error(msg: String, pos: int, len: int) -> Diagnostic:
	var d := Diagnostic.new(msg, pos, len, Diagnostic.Severity.ERROR, Diagnostic.Source.PARSER)
	if pos != _last_err:
		diagnostics.append(d)
		_last_err = pos
	return d


func _warn(msg: String, pos: int, len: int) -> Diagnostic:
	var d := Diagnostic.new(msg, pos, len, Diagnostic.Severity.WARNING, Diagnostic.Source.PARSER)
	diagnostics.append(d)
	return d
#endregion
