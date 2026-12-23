## The semantic stage: lex -> parse -> check against the registries, returning diagnostics, the AST and the
## cursor's scope. Every registry is optional; leave one out to skip the checks that need it.
extends RefCounted

const Lexer := _DCKitNS.Analyzer.Lexer
const Parser := _DCKitNS.Analyzer.Parser
const Nodes := _DCKitNS.Analyzer.Nodes
const Diagnostic := DCAnalysisResult.Diagnostic
const Scope := DCAnalysisResult.Scope

const Spec := _DCKitNS.Registries.Spec
const Registry := preload("../registries/registry_base.gd")

const MAX_DIAGNOSTICS := DCAnalysisResult.MAX_DIAGNOSTICS
const Keywords := _DCKitNS.Keywords
const FAR := 1 << 30
## Longer input is refused before lexing, which bounds the cost of one analysis.
var MAX_INPUT_LENGTH: int = _DCKitSetting.get_max_input_length()

# Maximum nested argument / fallback depth allowed for one command tree.
var max_depth: int = _DCKitSetting.get_max_argument_depth()

# Provided at init — all optional; omit to skip that category of semantic check.
var _cmd_reg = null # CommandRegistry — .has(name), .get_definition(name), .get_names()
var _type_reg = null # TypeRegistry — .has(name), .get_definition(name), .get_names()
var _var_store = null # variable store      — .has(name), .get_keys(), .keys_version

var _near_vars := { } # undefined name -> suggestion
var _near_version := -1


func _init(cmd_reg = null, type_reg = null, var_store = null) -> void:
	_cmd_reg = cmd_reg
	_type_reg = type_reg
	_var_store = var_store


#region PUBLIC
## lex -> parse -> semantic. Every stage recovers, so the AST and the scope are always usable.
func analyze(input: String, cursor_pos := -1) -> DCAnalysisResult:
	if input.length() > MAX_INPUT_LENGTH:
		return DCAnalysisResult.failed(
			"Input is %d characters; the limit is %d." % [input.length(), MAX_INPUT_LENGTH],
		)
	var result := DCAnalysisResult.new()
	if cursor_pos < 0:
		cursor_pos = input.length()

	var lexer := Lexer.new()
	result.tokens = lexer.lex(input)

	var parser := Parser.new()
	parser.max_depth = max_depth
	result.ast = parser.parse_chain(result.tokens, input)

	var found := _merge(lexer.diagnostics, parser.diagnostics)
	for cmd in result.ast:
		_check_node(cmd, found)
	result.diagnostics = _finish(found, input.length())
	result.scope = scope_at(result.ast, cursor_pos)
	return result


## Where the cursor sits, derived from the AST. Slots are 0-based everywhere:
## COMMAND arg_index is -1 on the name, CONSTRUCTOR part_index / ARRAY_ITEM index / DICT_* index
## name the slot under the cursor (a finished item moves the cursor to the next slot).
func scope_at(ast: Array, cursor: int) -> Scope:
	for cmd in ast:
		var limit: int = cmd.semi_pos if cmd.semi_pos >= 0 else FAR
		if cursor <= limit:
			return _command_scope(cmd, cursor)
	var s := Scope.new()
	s.kind = Scope.Kind.COMMAND
	return s
#endregion


#region RESULT
# Lexer and parser both report unclosed brackets/strings at the same span; keep the first.
func _merge(lexed: Array, parsed: Array) -> Array:
	var out: Array = lexed.duplicate()
	var seen := { }
	for d in lexed:
		seen[Vector2i(d.position, d.length)] = true
	for d in parsed:
		if not seen.has(Vector2i(d.position, d.length)):
			out.append(d)
	return out


func _finish(found: Array, input_len: int) -> Array:
	var order := { }
	for i in found.size():
		order[found[i]] = i
	found.sort_custom(
		func(a, b) -> bool:
			if a.position != b.position:
				return a.position < b.position
			return order[a] < order[b],
	)
	if found.size() > MAX_DIAGNOSTICS:
		var hidden := found.size() - MAX_DIAGNOSTICS
		found.resize(MAX_DIAGNOSTICS)
		found.append(
			Diagnostic.new(
				"%d more problem(s) not shown." % hidden,
				input_len,
				0,
				Diagnostic.Severity.HINT,
				Diagnostic.Source.SEMANTIC,
			),
		)
	return found
#endregion


#region SEMANTIC
func _check_node(node, out: Array) -> void:
	if node == null:
		return
	if not node.bad:
		if node is Nodes.VariableNode:
			_check_variable(node, out)
		elif node is Nodes.CommandNode:
			_check_command(node, out)
		elif node is Nodes.TypeNode:
			_check_type(node, out)
	for child in node.children():
		_check_node(child, out)


func _check_variable(node: Nodes.VariableNode, out: Array) -> void:
	if node.is_silent or _var_store == null or _var_store.has(node.name):
		return
	var span := maxi(node.end_pos - node.start_pos, 1)
	var d := _diag(
		"'$%s' is not defined." % node.name,
		node.start_pos,
		span,
		Diagnostic.Severity.WARNING,
	)
	var near := _closest_var(node.name)
	if not near.is_empty():
		d.with_hint("Did you mean '$%s'?" % near)
		if not node.braced:
			d.with_fix(
				"Change to '$%s'" % near,
				node.start_pos,
				node.start_pos + node.name.length() + 1,
				"$" + near,
			)
	else:
		d.with_hint("Use $%s? or ${%s:fallback} if it may be missing." % [node.name, node.name])
	out.append(d)


func _check_command(node: Nodes.CommandNode, out: Array) -> void:
	if _cmd_reg == null:
		return
	var span := node.name.length()
	if not _cmd_reg.has(node.name):
		var d := _diag(
			"Unknown command '%s'." % node.name,
			node.name_pos,
			span,
			Diagnostic.Severity.ERROR,
		)
		var near: String = _cmd_reg.get_closest(node.name)
		if not near.is_empty():
			d.with_hint("Did you mean '%s'?" % near) \
					.with_fix("Change to '%s'" % near, node.name_pos, node.name_pos + span, near)
		out.append(d)
		return
	# Argument count is intentionally not validated — handlers are variadic by design.
	var def: DCDefinition = _cmd_reg.get_definition(node.name)
	if def != null and def.deprecated:
		var msg := "'%s' is deprecated." % def.name
		if not (def.name == node.name):
			msg = "Command '%s' (invoked as '%s') is deprecated." % [def.name, node.name]
		if not def.deprecated_message.is_empty():
			msg += " " + def.deprecated_message
		out.append(_diag(msg, node.name_pos, span, Diagnostic.Severity.WARNING))
	if def == null:
		return
	var contract = _cmd_reg.contract_of(node.name)
	if contract == null:
		return
	for i in node.args.size():
		_check_spec(node.args[i], contract.rule_at(i), out)


func _check_type(node: Nodes.TypeNode, out: Array) -> void:
	if _type_reg == null:
		return
	var span := node.type_name.length()
	if not _type_reg.has(node.type_name):
		var d := _diag(
			"Unknown type '%s'." % node.type_name,
			node.type_pos,
			span,
			Diagnostic.Severity.ERROR,
		)
		var near: String = _type_reg.get_closest(node.type_name)
		if not near.is_empty():
			d.with_hint("Did you mean '%s'?" % near) \
					.with_fix("Change to '%s'" % near, node.type_pos, node.type_pos + span, near)
		out.append(d)
		return
	var def = _type_reg.get_definition(node.type_name)
	var count: int = node.parts.size()
	if def.signatures.is_empty():
		return
	var accepted: Array = []
	var first_errors: Array = []
	var viable := false
	for sig in def.signatures:
		var n: int = sig.parts.size()
		if sig.accepts_arity(count):
			var errors: Array = []
			for i in count if n > 0 else 0:
				_check_spec(node.parts[i], sig.parts[mini(i, n - 1)].spec, errors)
			if errors.is_empty():
				return # some signature of this arity accepts the literals
			if not viable:
				first_errors = errors
				viable = true
		elif not accepted.has(n):
			accepted.append(n)
	if viable:
		out.append_array(first_errors)
		return
	accepted.sort()
	out.append(
		_diag(
			"'%s' has no signature for %d part(s)." % [node.type_name, count],
			node.type_pos,
			span,
			Diagnostic.Severity.WARNING,
		) \
				.with_hint("Accepted part counts: %s." % ", ".join(accepted.map(str))),
	)


# The spec rules on what is already known while typing: literals. Variables and nested commands are
# skipped here and checked at run time.
func _check_spec(n, spec: Dictionary, out: Array) -> void:
	if spec.is_empty() or n == null or n.bad:
		return
	var span := maxi(n.end_pos - n.start_pos, 1)
	var wants_array := spec.has("items")
	var wants_dict := spec.has("fields")
	if (wants_array and (n is Nodes.StringNode or n is Nodes.NullNode or n is Nodes.DictNode)) \
			or (
		wants_dict and (n is Nodes.StringNode or n is Nodes.NullNode or n is Nodes.ArrayNode)
	):
		out.append(
			_diag(
				"Expected %s here." % ("an array" if wants_array else "a dictionary"),
				n.start_pos,
				span,
				Diagnostic.Severity.ERROR,
			)
		)
		return
	var slot_type: int = spec.get("type", TYPE_NIL)
	if (
		(n is Nodes.ArrayNode and not wants_array and _wants_scalar(slot_type, spec))
		or (n is Nodes.DictNode and not wants_dict and _wants_scalar(slot_type, spec))
	):
		out.append(
			_diag(
				"Expected %s, got %s."
				% [type_string(slot_type), "an array" if n is Nodes.ArrayNode else "a dictionary"],
				n.start_pos,
				span,
				Diagnostic.Severity.ERROR,
			)
		)
		return
	var list_items = null # the elements when the value is written as a list
	if n is Nodes.ArrayNode:
		list_items = n.items
	elif n is Nodes.TypeNode:
		list_items = _check_type_arg(n, spec, out)
		if list_items == null:
			return
	if list_items != null:
		var count: int = list_items.size()
		if spec.has("min") and count < spec["min"]:
			out.append(
				_diag(
					"Needs at least %d item(s) (found %d)." % [spec["min"], count],
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				)
			)
		if spec.has("max") and count > spec["max"]:
			out.append(
				_diag(
					"Takes at most %d item(s) (found %d)." % [spec["max"], count],
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				)
			)
		for item in list_items:
			_check_spec(item, spec.get("items", { }), out)
	elif n is Nodes.DictNode:
		var fields: Dictionary = spec.get("fields", { })
		for e in n.entries:
			if e.key.bad:
				continue
			if not (e.key is Nodes.StringNode):
				var any = fields.get("*")
				if any != null:
					_check_spec(e.value, any, out)
				elif not fields.is_empty():
					out.append(
						_diag(
							"Only the declared keys are allowed here.",
							e.key.start_pos,
							maxi(e.key.end_pos - e.key.start_pos, 1),
							Diagnostic.Severity.ERROR,
						),
					)
				continue
			var key: String = e.key.value
			var field = Spec.field_of(fields, key)
			if field == null:
				if not fields.is_empty():
					var names: Array = fields.keys()
					var near := Registry.closest(key, names)
					var d := _diag(
						"Unknown key '%s'." % key,
						e.key.start_pos,
						maxi(e.key.end_pos - e.key.start_pos, 1),
						Diagnostic.Severity.ERROR,
					)
					if not near.is_empty():
						d.with_hint("Did you mean '%s'?" % near).with_fix(
							"Change to '%s'" % near,
							e.key.start_pos,
							e.key.end_pos,
							near,
						)
					out.append(d)
			else:
				_check_spec(e.value, field, out)
		if spec.has("max") and n.entries.size() > spec["max"]:
			out.append(
				_diag(
					"Takes at most %d key(s) (found %d)." % [spec["max"], n.entries.size()],
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				)
			)
	elif n is Nodes.StringNode and n.cast != TYPE_NIL:
		var cast_err := Spec.check(n.literal(), spec) # same check as at run time
		if not cast_err.is_empty():
			out.append(
				_diag(
					cast_err[0].to_upper() + cast_err.substr(1),
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				),
			)
	elif n is Nodes.StringNode:
		if spec.has("enum"):
			var names: Array = spec["enum"].keys().map(str)
			var typed := Spec.coerce(n.value, spec)
			if not Spec.accepts(typed, spec["enum"]):
				var d := _diag(
					"Expected one of: %s." % ", ".join(PackedStringArray(names)),
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				)
				var near := Registry.closest(n.value, names)
				if not near.is_empty():
					d.with_hint("Did you mean '%s'?" % near).with_fix(
						"Change to '%s'" % near,
						n.start_pos,
						n.end_pos,
						near,
					)
				out.append(d)
			return # a valid enum name is fully checked; the int rules below would reject it
		var rules := { }
		for k in ["type", "min", "max"]:
			if spec.has(k):
				rules[k] = spec[k]
		var value: Variant = n.value
		if not n.quoted and rules.get("type", TYPE_NIL) == TYPE_INT:
			value = _DCKitNS.Literal.infer(n.value)
		var err := Spec.check(value, rules)

		if not err.is_empty():
			out.append(
				_diag(
					err[0].to_upper() + err.substr(1),
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				)
			)
	elif n is Nodes.NullNode:
		var t: int = spec.get("type", TYPE_NIL)
		if spec.has("enum"):
			out.append(
				_diag(
					"Expected one of: %s."
					% ", ".join(PackedStringArray(spec["enum"].keys().map(str))),
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				)
			)
		elif t != TYPE_NIL and t != TYPE_OBJECT and t != TYPE_STRING: # untyped slots accept null
			out.append(
				_diag(
					"Expected %s, got null." % type_string(t),
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				) \
						.with_hint("Write \"%s\" in quotes to pass the text." % Keywords.NULL) \
						.with_fix("Quote it", n.start_pos, n.end_pos, "\"%s\"" % Keywords.NULL),
			)
	elif n is Nodes.FloatConstNode:
		var limits := { }
		for k in ["min", "max"]:
			if spec.has(k):
				limits[k] = spec[k]
		var limit_error := Spec.check(n.value, limits)
		if not limit_error.is_empty() and spec.get("type", TYPE_NIL) != TYPE_INT:
			out.append(
				_diag(
					limit_error[0].to_upper() + limit_error.substr(1),
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				)
			)
		if spec.get("type", TYPE_NIL) == TYPE_INT: # an integer cannot hold inf or nan
			out.append(
				_diag(
					"Expected int, got %s." % Keywords.float_word(n.value),
					n.start_pos,
					span,
					Diagnostic.Severity.ERROR,
				) \
						.with_hint("inf and nan are floats; integers cannot hold them."),
			)


# True when the slot holds a single value of a type that no list or dictionary can be.
func _wants_scalar(t: int, spec: Dictionary) -> bool:
	if spec.has("enum"):
		return true
	return (
		t != TYPE_NIL and t != TYPE_OBJECT and t != TYPE_ARRAY
		and t != TYPE_DICTIONARY and not Spec.PACKED_ITEMS.has(t)
	)


func _closest_var(word: String) -> String:
	if _near_version != _var_store.keys_version or _near_vars.size() > 256:
		_near_vars.clear()
		_near_version = _var_store.keys_version
	if not _near_vars.has(word):
		_near_vars[word] = Registry.closest(word, _var_store.get_keys())
	return _near_vars[word]


# A type call such as Vector2(1, 2) given where a spec expects a value. Reports a type that cannot
# fit the slot. Returns the parts when they are the elements of a list the spec describes (Array and
# the packed arrays), so they are checked like an array literal; null when there is nothing more to check.
func _check_type_arg(n: Nodes.TypeNode, spec: Dictionary, out: Array) -> Variant:
	if _type_reg == null or not _type_reg.has(n.type_name):
		return null # an unknown type is reported by _check_type
	var def = _type_reg.get_definition(n.type_name)
	var want: int = spec.get("type", TYPE_NIL)
	if want != TYPE_NIL and not _type_fits(def.return_type, want):
		out.append(
			_diag(
				"Expected %s, but %s(...) gives %s."
				% [type_string(want), def.name, type_string(def.return_type)],
				n.start_pos,
				maxi(n.end_pos - n.start_pos, 1),
				Diagnostic.Severity.ERROR,
			)
		)
		return null
	if (
		spec.has("items")
		and (def.return_type == TYPE_ARRAY or Spec.PACKED_ITEMS.has(def.return_type))
	):
		if def.name != "TypedArray":
			return n.parts
		# TypedArray(type, elements...): the first part names the element type, the rest are elements.
		var held: int = spec["items"].get("type", TYPE_NIL)
		if not n.parts.is_empty() and n.parts[0] is Nodes.StringNode and held != TYPE_NIL:
			var given: int = Spec.type_from_text(n.parts[0].value)
			if given > TYPE_NIL and not _type_fits(given, held):
				out.append(
					_diag(
						"Expected an array of %s, but this holds %s."
						% [type_string(held), type_string(given)],
						n.parts[0].start_pos,
						maxi(n.parts[0].end_pos - n.parts[0].start_pos, 1),
						Diagnostic.Severity.ERROR,
					)
				)
		return n.parts.slice(1)
	if (
		spec.has("fields") and def.name == "KeyValue"
		and n.parts.size() == 2 and n.parts[0] is Nodes.StringNode
	):
		var key: Nodes.StringNode = n.parts[0]
		var field = Spec.field_of(spec["fields"], key.value)
		if field != null:
			_check_spec(n.parts[1], field, out)
		elif not spec["fields"].is_empty() and not key.bad:
			out.append(
				_diag(
					"Unknown key '%s'." % key.value,
					key.start_pos,
					maxi(key.end_pos - key.start_pos, 1),
					Diagnostic.Severity.ERROR,
				)
			)
	elif spec.has("fields") and (def.name == "Dictionary" or def.name == "TypedDictionary"):
		var first := 2 if def.name == "TypedDictionary" else 0 # TypedDictionary(key_type, value_type, ...)
		for i in range(first, n.parts.size()): # each remaining part is a dictionary merged into the result
			_check_spec(n.parts[i], spec, out)
	return null


# Whether a value of type `have` can stand where `want` is expected (the runtime converts these).
static func _type_fits(have: int, want: int) -> bool:
	if have == want or want == TYPE_STRING or want == TYPE_STRING_NAME or have == TYPE_NIL:
		return true
	match want:
		TYPE_INT, TYPE_FLOAT:
			return have == TYPE_INT or have == TYPE_FLOAT
		TYPE_NODE_PATH:
			return have == TYPE_STRING or have == TYPE_STRING_NAME
		TYPE_ARRAY:
			return Spec.PACKED_ITEMS.has(have)
	return Spec.PACKED_ITEMS.has(want) and have == TYPE_ARRAY


# A diagnostic from this stage
func _diag(msg: String, pos: int, len: int, sev: int) -> Diagnostic:
	return Diagnostic.new(msg, pos, len, sev, Diagnostic.Source.SEMANTIC)
#endregion


#region SCOPE
func _command_scope(cmd: Nodes.CommandNode, c: int) -> Scope:
	var s := Scope.new()
	s.kind = Scope.Kind.COMMAND
	s.node = cmd
	if c <= cmd.name_pos + cmd.name.length():
		s.name = "" if c < cmd.name_pos else cmd.name
		s.arg_index = -1
	else:
		s.name = cmd.name
		s.arg_index = _slot(cmd.args, c)
		_bind_command(s)
		var inner := _dive(cmd.args, c, s, [])
		if inner != null:
			return inner
	_bind_command(s)
	return s


# Same rule as scope_at(): the first command whose terminator is not yet behind the cursor.
func _group_scope(group: Nodes.GroupNode, c: int) -> Scope:
	for cmd in group.commands:
		var limit: int = cmd.semi_pos if cmd.semi_pos >= 0 else FAR
		if c <= limit:
			return _command_scope(cmd, c)
	var s := Scope.new() # after a trailing ';': a fresh command
	s.kind = Scope.Kind.COMMAND
	return s


func _type_scope(node: Nodes.TypeNode, c: int, host: Scope = null, host_path: Array = []) -> Scope:
	var s := Scope.new()
	s.kind = Scope.Kind.TYPE
	s.node = node
	s.host = host
	s.host_path = host_path
	s.type_name = node.type_name
	s.part_index = _slot(node.parts, c)
	_bind_type(s)
	var inner := _dive(node.parts, c, s, [])
	return inner if inner != null else s


func _array_scope(node: Nodes.ArrayNode, c: int, owner: Scope, path: Array) -> Scope:
	var idx := _slot(node.items, c)
	var inner := _dive(node.items, c, owner, path + [idx])
	if inner != null:
		return inner
	var s := Scope.new()
	s.kind = Scope.Kind.ARRAY_ITEM
	s.node = node
	s.owner = owner
	s.path = path
	s.index = idx
	s._active_ref = owner._active_ref
	return s


func _dict_scope(node: Nodes.DictNode, c: int, owner: Scope, path: Array) -> Scope:
	var idx := _slot(node.entries, c)
	var s := Scope.new()
	s.node = node
	s.owner = owner
	s.path = path
	s.index = idx
	s._active_ref = owner._active_ref
	s.kind = Scope.Kind.DICT_KEY
	for i in node.entries.size():
		var e: Nodes.DictEntry = node.entries[i]
		if i != idx and e.key is Nodes.StringNode and not e.key.bad:
			s.used_keys.append(e.key.value)
	if idx < node.entries.size():
		var e: Nodes.DictEntry = node.entries[idx]
		s.key = e.key.value if e.key is Nodes.StringNode else ""
		var in_value := e.colon_pos >= 0 and c > e.colon_pos
		var inner := _dive([e.value if in_value else e.key], c, owner, path + [s.key])
		if inner != null:
			return inner
		s.kind = Scope.Kind.DICT_VALUE if in_value else Scope.Kind.DICT_KEY
	else:
		s.key = ""
	return s


# The deepest scope among `children` that contains the cursor, or null.
func _dive(children: Array, c: int, owner: Scope, path: Array) -> Scope:
	for ch in children:
		var s := _enter(ch, c, owner, path)
		if s != null:
			return s
	return null


func _enter(node, c: int, owner: Scope, path: Array) -> Scope:
	if node is Nodes.CommandNode: # nested command
		return _command_scope(node, c) if c > node.start_pos and _before_end(node, c) else null
	if node is Nodes.GroupNode: # nested ( a ; b )
		return _group_scope(node, c) if c > node.start_pos and _before_end(node, c) else null
	if node is Nodes.TypeNode:
		var after_paren: bool = c > node.type_pos + node.type_name.length()
		return _type_scope(node, c, owner, path) if after_paren and _before_end(node, c) else null
	if node is Nodes.ArrayNode:
		return _array_scope(node, c, owner, path) if c > node.start_pos and _before_end(node, c) else null
	if node is Nodes.DictNode:
		return _dict_scope(node, c, owner, path) if c > node.start_pos and _before_end(node, c) else null
	if node is Nodes.VariableNode or node is Nodes.TemplateNode:
		return _dive(node.children(), c, owner, path) # fallback commands, ${...} inside strings
	return null


# Closed nodes end with their closer, so the cursor must be before it; open ones extend to the stop token.
func _before_end(node, c: int) -> bool:
	return c <= node.end_pos if node.open else c < node.end_pos


# Number of finished children before the cursor = the slot it is in.
func _slot(children: Array, c: int) -> int:
	var i := 0
	for ch in children:
		if c > ch.end_pos or (c == ch.end_pos and _is_finished(ch)):
			i += 1
		else:
			break
	return i


func _is_finished(n) -> bool:
	if n.open:
		return false
	return (
		n is Nodes.CommandNode or n is Nodes.GroupNode or n is Nodes.TypeNode \
				or n is Nodes.ArrayNode
		or n is Nodes.DictNode or n is Nodes.TemplateNode or (n is Nodes.VariableNode and n.braced)
	)


func _bind_command(s: Scope) -> void:
	if _cmd_reg != null and not s.name.is_empty():
		var def = _cmd_reg.get_definition(s.name)
		if def != null:
			s._active_ref = weakref(def)


func _bind_type(s: Scope) -> void:
	if _type_reg != null and not s.type_name.is_empty():
		var def = _type_reg.get_definition(s.type_name)
		if def != null:
			s._active_ref = weakref(def)
#endregion
