extends RefCounted

# Emitted by update() after storing fresh context — consumers (e.g. the
# completion popup) re-call get_completions() to pull the new list.
signal autocomplete_need_update

enum Mode {
	NONE,
	BARE,
	VARIABLE,
	STRING,
	TEMPLATE,
}

const Spec := preload("./registries/spec.gd")
const Nodes := _DCKitNS.Analyzer.Nodes
const TT := _DCKitNS.Analyzer.Token.Type
const ScopeKind := DCAnalysisResult.Scope.Kind

const Keywords := _DCKitNS.Keywords
const _CONSTS := [Keywords.NULL, Keywords.INF_WORD, Keywords.NEG_INF, Keywords.NAN_WORD]
const _BOOL_ITEMS := { Keywords.TRUE: "", Keywords.FALSE: "" }
const _FLOAT_ITEMS := { Keywords.INF_WORD: "", Keywords.NEG_INF: "", Keywords.NAN_WORD: "" }
const _NULL_ITEMS := { Keywords.NULL: "" }
# Characters that end a bare word or open a collection: text holding one must be quoted.
const _UNSAFE_CHARS := [
	KEY_QUOTEDBL,
	KEY_NUMBERSIGN,
	KEY_DOLLAR,
	KEY_APOSTROPHE,
	KEY_PARENLEFT,
	KEY_PARENRIGHT,
	KEY_COMMA,
	KEY_SEMICOLON,
	KEY_BRACKETLEFT,
	KEY_BRACKETRIGHT,
	KEY_QUOTELEFT,
	KEY_BRACELEFT,
	KEY_BRACERIGHT,
]

const MAX_ITEMS := 100
const CACHE_LIMIT := 64

var _cmd_reg
var _type_reg
var _var_store

# Most recent context — set via update(), consumed by get_completions().
var _result = null # DCAnalysisResult
var _input := ""
var _cursor_pos := 0

# Candidate lists of 0-argument providers. Valid while the cursor stays in one slot:
# moving to another argument / item / key (or back) recomputes them.
var _cache := { }
var _slot_id := ""


func _init(cmd_reg, type_reg, var_store) -> void:
	_cmd_reg = cmd_reg
	_type_reg = type_reg
	_var_store = var_store


## Drops cached candidate lists (a slot change already does).
func invalidate() -> void:
	_cache.clear()


# Called by the view controller on every analysis/scope update.
# Stores context only — computation happens lazily in get_completions().
func update(result, input: String, cursor_pos: int) -> void:
	if result == _result and input == _input and cursor_pos == _cursor_pos:
		return
	_result = result
	_input = input
	_cursor_pos = cursor_pos
	autocomplete_need_update.emit()


# Returns { start: int, items: Array[CompletionItem] } for the most recently
# stored context. `start` is where the chosen item should be spliced in —
# replace input[start:cursor_pos] with item.insert.
func get_completions() -> Dictionary:
	var cur := clampi(_cursor_pos, 0, _input.length())
	if _result == null:
		return { start = cur, end = cur, items = [] }

	var scope: DCAnalysisResult.Scope = _result.scope
	var slot_id := str(
		[
			scope.kind,
			scope.name,
			scope.type_name,
			scope.arg_index,
			scope.part_index,
			scope.index,
			scope.key,
			scope.path,
		]
	)
	if slot_id != _slot_id:
		_slot_id = slot_id
		_cache.clear()
	var loc := _locate(_result.tokens, cur)
	loc.in_dict = scope.kind == ScopeKind.DICT_KEY or scope.kind == ScopeKind.DICT_VALUE

	# Variables can appear in any slot — decided by what is typed, not by the scope.
	if loc.mode == Mode.VARIABLE:
		return {
			start = loc.start,
			end = cur + loc.suffix.length(),
			items = _variable_items(loc, cur),
		}

	var in_text: bool = loc.mode == Mode.STRING or loc.mode == Mode.TEMPLATE
	var items: Array = []
	match scope.kind:
		ScopeKind.COMMAND:
			if scope.arg_index == -1:
				if not in_text:
					items = _command_items(loc.prefix)
			else:
				items = _param_items(scope, loc)
				if not in_text and _slot_spec(scope).is_empty():
					items.append_array(_type_items(loc.prefix))
				if not in_text:
					items.append_array(_matching_variable_items(scope, loc))
		ScopeKind.TYPE:
			var hosted = _hosted_part_items(scope, loc)
			if hosted != null:
				items = hosted
			else:
				items = _part_items(scope, loc)
				if not in_text and _slot_spec(scope).is_empty():
					items.append_array(_type_items(loc.prefix))
		ScopeKind.ARRAY_ITEM, ScopeKind.DICT_KEY, ScopeKind.DICT_VALUE:
			items = _collection_items(scope, loc, cur)
	return {
		start = loc.start,
		end = cur + loc.suffix.length(),
		items = _unique(_close_types(items, cur, loc)),
	}


#region WHAT IS UNDER THE CURSOR
# { start, prefix, suffix, mode }: the text typed before the cursor in the token it touches.
# Everything comes from the token list, so strings, paths and variables need no character scanning.
func _locate(tokens: Array, cur: int) -> Dictionary:
	var out := {
		start = cur,
		prefix = "",
		suffix = "",
		mode = Mode.NONE,
		in_dict = false,
		quote = "",
		raw = false,
	}
	var i := -1
	for k in tokens.size():
		if tokens[k].start < cur:
			i = k
		else:
			break
	if i < 0:
		return out
	var t = tokens[i]
	if cur > t.end:
		return out

	var limit: int = t.end
	match t.type:
		TT.WORD, TT.NUMBER:
			out.start = t.start
			out.mode = Mode.BARE
		TT.NAME:
			var s: int = t.start
			if i >= 2 and tokens[i - 1].type == TT.LBRACE and tokens[i - 2].type == TT.DOLLAR:
				s = tokens[i - 2].start
			elif i >= 1 and tokens[i - 1].type == TT.DOLLAR:
				s = tokens[i - 1].start
			out.start = s
			out.mode = Mode.VARIABLE
		TT.DOLLAR:
			out.start = t.start
			out.mode = Mode.VARIABLE
		TT.LBRACE:
			if i >= 1 and tokens[i - 1].type == TT.DOLLAR:
				out.start = tokens[i - 1].start
				out.mode = Mode.VARIABLE
		TT.TEXT:
			out.start = t.start
			out.mode = Mode.TEMPLATE
		TT.QUOTE_OPEN:
			out.mode = Mode.TEMPLATE
		TT.STRING:
			var raw: bool = t.is_raw(_input) # r"..." keeps the prefix in the token
			var quote_at: int = t.start + (1 if raw else 0)
			var closed: bool = t.end - quote_at >= 2 and _input[t.end - 1] == _input[quote_at]
			if cur > quote_at and not (closed and cur == t.end):
				out.start = quote_at + 1
				out.mode = Mode.STRING
				out.quote = _input[quote_at]
				out.raw = raw
				limit = t.end - 1 if closed else t.end
	if out.mode == Mode.NONE and t.type == TT.RBRACE:
		var depth := 0
		for k in i + 1:
			if tokens[k].type == TT.QUOTE_OPEN:
				depth += 1
			elif tokens[k].type == TT.QUOTE_CLOSE:
				depth -= 1
		if depth > 0:
			out.mode = Mode.TEMPLATE
	if out.mode == Mode.TEMPLATE:
		out.quote = _open_quote(tokens, i)
	out.prefix = _input.substr(out.start, cur - out.start)
	if out.mode != Mode.NONE and limit > cur:
		out.suffix = _input.substr(cur, limit - cur)
	return out


# The quote character of the template the token at `i` sits in: the nearest QUOTE_OPEN that is still open.
func _open_quote(tokens: Array, i: int) -> String:
	var depth := 0
	for k in range(i, -1, -1):
		match tokens[k].type:
			TT.QUOTE_CLOSE:
				depth += 1
			TT.QUOTE_OPEN:
				if depth == 0:
					return tokens[k].value
				depth -= 1
	return ""
#endregion


#region SOURCES
func _command_items(prefix: String) -> Array:
	var out: Array = []
	for def in _cmd_reg.get_matching(prefix, MAX_ITEMS):
		out.append(CompletionItem.new(def.name, CompletionItem.Kind.COMMAND, def.description))
	for alias in _cmd_reg.get_alias_matches(prefix, MAX_ITEMS - out.size()):
		out.append(
			CompletionItem.new(
				alias.alias,
				CompletionItem.Kind.COMMAND_ALIAS,
				alias.def.description,
			)
		)
	return out


# A constructor name is inserted with its brackets and the caret between them, unless a '(' already follows.
func _close_types(items: Array, cur: int, loc: Dictionary) -> Array:
	var tail := _input.substr(cur)
	if tail.begins_with("(") or tail.substr(loc.suffix.length()).begins_with("("):
		return items
	for i in items:
		if i.kind == CompletionItem.Kind.TYPE:
			i.insert += "()"
			i.caret = i.insert.length() - 1
	return items


func _type_items(prefix: String) -> Array:
	var out: Array = []
	for def in _type_reg.get_prefixed(prefix, MAX_ITEMS):
		out.append(CompletionItem.new(def.name, CompletionItem.Kind.TYPE, def.description))
	return out


# The one constructor a typed slot accepts, if what is typed leads to it.
func _type_named(type_name: String, prefix: String) -> Array:
	var def = _type_reg.get_definition(type_name)
	if def == null or def.name != type_name or not type_name.to_lower().begins_with(
			prefix.to_lower()
		):
		return []
	return [CompletionItem.new(def.name, CompletionItem.Kind.TYPE, def.description)]


# $name  ${name}  — the closing brace is only added when none follows the cursor.
func _variable_items(loc: Dictionary, cur: int) -> Array:
	var braced: bool = loc.prefix.begins_with("${")
	var rest: String = loc.prefix.substr(2 if braced else 1).lstrip(" \t")
	var nxt := _input.substr(cur + loc.suffix.length()).lstrip(" \t").left(1)
	var close := "}" if braced and not nxt in ["}", ":", "?"] else ""
	var sigil := "${" if braced else "$"
	var names := { }
	for key in _var_store.get_keys():
		names[str(key)] = ""
	var out: Array = []
	for key in _rank(names, rest):
		var text: String = sigil + key + close
		var item := CompletionItem.new(text, CompletionItem.Kind.VARIABLE, "", text)
		item.hint = _var_store.type_label(key)
		out.append(item)
	return out


# Plain text in an argument slot ("max") also offers variables with a similar name (same ranking as $).
# Two stages: stored type fits the parameter, then live/deferred ones. Picking one inserts ${name}.
func _matching_variable_items(scope, loc: Dictionary) -> Array:
	var out: Array = []
	#if loc.prefix.is_empty():
	#	return out
	var def = scope.get_active()
	var idx: int = scope.param_index()
	var type := -1
	if def != null and idx >= 0 and idx < def.params.size():
		var t = def.params[idx].hint.get("type")
		if t is int:
			type = t
	# Nothing typed yet: only offer variables where the parameter has a type to match them against.
	if loc.prefix.is_empty() and type <= TYPE_NIL:
		return out
	var stages: Array = [{ }, { }]
	for key in _var_store.get_keys():
		var stage: int = _var_store.type_stage(str(key), type)
		if stage >= 0:
			stages[stage][str(key)] = ""
	for names in stages:
		for key in _rank(names, loc.prefix):
			var text := "${%s}" % key
			var item := CompletionItem.new(text, CompletionItem.Kind.VARIABLE, "", text)
			item.hint = _var_store.type_label(key)
			out.append(item)
	return out


func _param_items(scope, loc: Dictionary) -> Array:
	var def = scope.get_active()
	if def == null or def.params.is_empty():
		return []
	var idx: int = scope.param_index() # a rest parameter owns every later argument
	if idx < 0 or idx >= def.params.size():
		return []
	return _spec_items(
		def.params[idx].read_hint(),
		loc,
		"arg",
		scope.arg_index,
		"p:%s:%d" % [def.name, idx],
	)


# Array(...) / Packed*Array(...) / KeyValue(...) written where a parameter (or item) spec describes
# the elements: the parts are suggested like the items of an array literal in the same place.
# Returns null when the type call is not in such a slot, so the type's own parts apply.
func _hosted_part_items(scope, loc: Dictionary):
	var host: Dictionary = scope.host_spec()
	var def = scope.get_active()
	if host.is_empty() or def == null:
		return null
	var rt: int = def.return_type
	var parts: Array = scope.node.parts if scope.node != null else []
	if host.has("items") and (rt == TYPE_ARRAY or Spec.PACKED_ITEMS.has(rt)):
		var item: Dictionary = host["items"]
		if host.has("completions") and not item.has("completions"):
			item = DCHint.merge(item, { "completions": host["completions"] }) # a suggestion on an array is per item
		var first := 1 if def.name == "TypedArray" else 0 # TypedArray(type, elements...)
		if scope.part_index < first:
			return null # the type name: the part's own suggestions apply
		var exclude: Array = []
		var slot := "h:%s:%s" % [scope.type_name, scope.host_path]
		return _value_items(item, loc, "item", scope.part_index - first, slot, exclude)
	if host.has("fields") and def.name == "KeyValue":
		var fields: Dictionary = host["fields"]
		if scope.part_index == 0:
			var names := { }
			for k in fields:
				if k != "*":
					names[k.trim_suffix("!").trim_suffix("?")] = fields[k].get("desc", "")
			return _suggested(names, loc, "key", 0, "hk:%s" % [scope.host_path], [], fields)
		var key: String = parts[0].value if parts[0] is Nodes.StringNode else ""
		return _value_items(
			_field_spec(host, key),
			loc,
			"value",
			key,
			"hv:%s:%s" % [scope.host_path, key],
			[],
		)
	return null


func _part_items(scope, loc: Dictionary) -> Array:
	var def = scope.get_active()
	if def == null:
		return []
	var out: Array = []
	for n in def.signatures.size():
		var sig = def.signatures[n]
		if scope.part_index < sig.parts.size():
			out.append_array(
				_spec_items(
					sig.parts[scope.part_index].spec,
					loc,
					"arg",
					scope.part_index,
					"c:%s:%d:%d" % [def.name, n, scope.part_index],
				)
			)
	return out


#region PROVIDERS
var _warned := { }


# What a hint offers for one value: its `completions`, else what its type implies (bool, constructor types).
# The names of a closed set arrive here as completions (see Spec.hint_of).
func _spec_items(
	spec: Dictionary,
	loc: Dictionary,
	kind: String,
	position,
	slot: String,
	exclude: Array = [],
) -> Array:
	if spec.has("completions"):
		return _suggested(spec["completions"], loc, kind, position, slot, exclude)
	return _typed_items(spec.get("type"), loc)


## `completions` is an Array of values (label = insert_variant), a Dictionary { label: insert_variant }, or a
## Callable returning either. A Dictionary value may be an entry { insert_variant, quotes } instead;
## `quotes` true / false forces or forbids quoting a String.
## A String is inserted as a string (quoted when a bare word would split or change meaning);
## null, bool, int, float, inf, nan and registered types (Vector3 ...) are inserted as source text:
##   func()                  candidates, computed once while the cursor stays in the slot and ranked here
##   func(kind, position)    same, told which slot (kind: "arg" | "item" | "value" | "key")
##   returns a Callable      live: func(prefix, suffix), called on every change, its order is final
func _suggested(source, loc, kind, position, slot, exclude, ident = source) -> Array:
	if source is Callable:
		if not source.is_valid():
			return []
	elif not (source is Array or source is Dictionary):
		return []

	# Once per slot: a static list is normalised, a main callback is called with (kind, position).
	var key := "%s|%s|%s" % [slot, kind, position]
	if not _cache.has(key) or not is_same(_cache[key][0], ident): # a redefined parameter is picked up
		if _cache.size() >= CACHE_LIMIT:
			_cache.clear()
		var made = _call(source, [kind, position]) if source is Callable else source
		_cache[key] = [ident, made if made is Callable else _normalize(made)]
	var cached = _cache[key][1]

	var names: Array
	var variants: Dictionary
	if cached is Callable: # a live callback: every change, its result is shown as it is
		variants = _normalize(_call(cached, [loc.prefix, loc.suffix]))
		names = variants.keys()
	else:
		variants = cached
		names = _rank(variants, loc.prefix)
	var out: Array = []
	for label in names:
		var entry: Array = variants[label] # [insert_variant, quotes]
		if exclude.has(label) or exclude.has(entry[0]):
			continue
		out.append(
			CompletionItem.new(
				label,
				CompletionItem.Kind.VALUE,
				"",
				_variant_insert(entry[0], loc, entry[1]),
			)
		)
	return out


# Passes only as many arguments as the callback declares.
func _call(fn: Callable, args: Array):
	return fn.callv(args.slice(0, mini(fn.get_argument_count(), args.size())))


func _warn_once(msg: String) -> void:
	if _warned.has(msg):
		return
	_warned[msg] = true
	_DCKitNS.warn("AutoComplete._warn_once()", msg)


# { label: [insert_variant, quotes] }; quotes is null (decide from the text), true or false.
# An unsupported value is skipped.
func _normalize(raw) -> Dictionary:
	var out := { }
	if raw is Dictionary:
		for k in raw:
			var v = raw[k]
			if v is Dictionary: # { insert_variant, quotes }, either may be left out
				_add_candidate(out, k, v.get("insert_variant", k), v.get("quotes"))
			else:
				_add_candidate(out, k, v)
	elif raw is Array or raw is PackedStringArray:
		for v in raw:
			_add_candidate(out, v, v)
	else:
		_warn_once(
			"completions callback returned %s; expected an Array or Dictionary (it must not await)."
			% type_string(typeof(raw))
		)
	return out


func _add_candidate(
	out: Dictionary,
	label_of: Variant,
	variant: Variant,
	quotes: Variant = null,
) -> void:
	var label: String = (
		label_of
		if label_of is String
		else (str(label_of)
			if label_of is StringName
			else _source_of(label_of))
	)
	if (
		label.is_empty()
		or not (variant is String or variant is StringName or _source_of(variant) != "")
	):
		_warn_once("A suggestion of type %s is not supported." % type_string(typeof(variant)))
		return
	out[label] = [variant, quotes if quotes is bool else null]


# Prefix first (exact case, then any case), then substring, then subsequence. Provider order is the tie-break.
func _rank(cands: Dictionary, prefix: String) -> Array:
	if prefix.is_empty():
		return cands.keys()
	var p := prefix.to_lower()
	var b0: Array = []
	var b1: Array = []
	var b2: Array = []
	var b3: Array = []
	for label in cands:
		var l: String = label.to_lower()
		if label.begins_with(prefix):
			b0.append(label)
		elif l.begins_with(p):
			b1.append(label)
		elif p.length() >= 2 and l.contains(p): # one character would match almost everything
			b2.append(label)
		elif p.length() >= 3 and _subsequence(p, l): # fuzzy only once the prefix is long enough not to match everything
			b3.append(label)
	return b0 + b1 + b2 + b3


func _subsequence(needle: String, hay: String) -> bool:
	var j := 0
	for i in hay.length():
		if j < needle.length() and hay[i] == needle[j]:
			j += 1
	return j == needle.length()


#region COLLECTIONS
# The spec of the collection under the cursor is found by walking the parameter's spec along scope.path.
# A completion on an array spec applies to its items.
func _collection_items(scope, loc: Dictionary, cur: int) -> Array:
	var spec := _collection_spec(scope)
	match scope.kind:
		ScopeKind.ARRAY_ITEM:
			var item: Dictionary = spec.get("items", { })
			if spec.has("completions") and not item.has("completions"):
				item = DCHint.merge(item, { "completions": spec["completions"] }) # a suggestion on an array is per item
			var exclude: Array = []
			return _value_items(item, loc, "item", scope.index, "i:%s" % [scope.path], exclude)
		ScopeKind.DICT_VALUE:
			return _value_items(
				_field_spec(spec, scope.key),
				loc,
				"value",
				scope.key,
				"f:%s:%s" % [scope.path, scope.key],
				[],
			)
		_:
			var keys := _key_items(spec.get("fields", { }), scope, loc, cur)
			if spec.has("completions"): # on a dictionary, completions are the keys (for open maps)
				keys.append_array(_open_keys(spec["completions"], scope, loc, cur))
			return keys


func _value_items(
	spec: Dictionary,
	loc: Dictionary,
	kind: String,
	position,
	slot: String,
	exclude: Array,
) -> Array:
	var items := _spec_items(spec, loc, kind, position, slot, exclude)
	var in_text: bool = loc.mode == Mode.STRING or loc.mode == Mode.TEMPLATE
	var concrete: bool = spec.get("type", TYPE_NIL) != TYPE_NIL
	if (
		items.is_empty() and not spec.has("completions") and not concrete and not in_text \
				and not spec.has("items")
		and not spec.has("fields")
	):
		return _type_items(loc.prefix) # nothing known about the value: offer constructor types
	return items


func _key_items(fields: Dictionary, scope, loc: Dictionary, cur: int) -> Array:
	var cands := { }
	var optional := { }
	for k in fields:
		var key: String = str(k)
		if key == "*":
			continue
		var is_req := key.ends_with("!") # "hp!" required; "name" and "name?" optional
		var name := key.trim_suffix("!").trim_suffix("?")
		if scope.used_keys.has(name):
			continue
		var f: Dictionary = fields[k]
		var parts: Array = ["required" if is_req else "optional"]
		var t = f.get("type")
		if t is int and t != TYPE_NIL:
			parts.append(type_string(t))
		(cands if is_req else optional)[name] = " · ".join(parts)
	cands.merge(optional) # required keys first
	var in_text: bool = loc.mode == Mode.STRING or loc.mode == Mode.TEMPLATE
	var out: Array = []
	for name in _rank(cands, loc.prefix):
		var insert: String = _value_insert(name, loc)
		if not in_text and not _colon_follows(cur):
			insert += ": "
		out.append(CompletionItem.new(name, CompletionItem.Kind.KEY, cands[name], insert))
	return out


func _open_keys(source, scope, loc: Dictionary, cur: int) -> Array:
	var in_text: bool = loc.mode == Mode.STRING or loc.mode == Mode.TEMPLATE
	var out: Array = []
	for i in _suggested(source, loc, "key", scope.index, "k:%s" % [scope.path], scope.used_keys):
		var insert: String = i.insert if in_text or _colon_follows(cur) else i.insert + ": "
		out.append(CompletionItem.new(i.label, CompletionItem.Kind.KEY, i.detail, insert))
	return out


func _colon_follows(cur: int) -> bool:
	var j := cur
	while j < _input.length() and (_input[j] == " " or _input[j] == "\t"):
		j += 1
	return j < _input.length() and _input[j] == ":"


# What a type alone implies: true / false for bool, inf / -inf / nan for float, null for untyped slots,
# the constructor for a constructor type.
func _typed_items(type, loc: Dictionary) -> Array:
	if not type is int:
		return []
	if type == TYPE_BOOL:
		var out: Array = []
		for label in _rank(_BOOL_ITEMS, loc.prefix):
			out.append(
				CompletionItem.new(label, CompletionItem.Kind.VALUE, "", _value_insert(label, loc))
			)
		return out
	var in_text: bool = loc.mode == Mode.STRING or loc.mode == Mode.TEMPLATE
	if type == TYPE_FLOAT:
		var consts: Array = []
		for label in _rank(_FLOAT_ITEMS, loc.prefix):
			consts.append(
				CompletionItem.new(
					label,
					CompletionItem.Kind.VALUE,
					"float",
					_value_insert(label, loc, true),
				)
			)
		if in_text:
			return consts
		return consts + _type_named("float", loc.prefix)
	# Untyped and object slots accept null. Only offered once something is typed: it would
	# otherwise crowd every empty slot, and inside text it would be the plain string "null".
	var nulls: Array = []
	if (type == TYPE_NIL or type == TYPE_OBJECT) and not in_text and not loc.prefix.is_empty():
		for label in _rank(_NULL_ITEMS, loc.prefix):
			nulls.append(CompletionItem.new(label, CompletionItem.Kind.VALUE, "", label))
	if in_text or type == TYPE_NIL:
		return nulls
	var wanted := type_string(type)
	return nulls + _type_named(wanted, loc.prefix)


func _collection_spec(scope) -> Dictionary:
	return scope.focus_spec()


func _slot_spec(owner) -> Dictionary:
	return owner.slot_spec() if owner != null else { }


func _field_spec(spec: Dictionary, key: String) -> Dictionary:
	var fields: Dictionary = spec.get("fields", { })
	if fields.has(key):
		return fields[key]
	if fields.has(key + "?"):
		return fields[key + "?"]
	if fields.has(key + "!"):
		return fields[key + "!"]
	return fields.get("*", { })
#endregion


#region INSERT TEXT
# What gets spliced in for a value: quoted when a bare word would split or change meaning,
# escaped when the cursor is already inside a string.
func _value_insert(
	text: String,
	loc: Dictionary,
	consts_ok := false,
	quotes: Variant = null,
) -> String:
	match loc.mode:
		Mode.STRING:
			return text if loc.raw else _escape(text, loc.quote)
		Mode.TEMPLATE:
			return _escape(text, loc.quote).replace("${", "\\${")
	var quote: bool = quotes if quotes is bool else not _is_bare(text, loc.in_dict, consts_ok)
	var q := _plain_quote()
	return q + _escape(text, q) + q if quote else text


# `text` with backslashes and the given quote character escaped.
func _escape(text: String, quote: String) -> String:
	return text.replace("\\", "\\\\").replace(quote, "\\" + quote)


# The quote that writes a plain (non-interpolating) string: single quotes unless those start templates.
func _plain_quote() -> String:
	return '"' if _DCKitSetting.get_template_quote_char() == KEY_APOSTROPHE else "'"


func _is_bare(text: String, in_dict: bool, consts_ok := false) -> bool:
	if text.is_empty() or (not consts_ok and text in _CONSTS):
		return false
	if text.contains("&&") or text.contains("||"):
		return false
	for i in text.length():
		var c := text.unicode_at(i)
		if (c <= KEY_SPACE or c in _UNSAFE_CHARS or (in_dict and c == KEY_COLON)):
			return false
	return true


# A String is a string value; anything else is source text, never quoted (inside a string it is escaped).
func _variant_insert(v: Variant, loc: Dictionary, quotes: Variant = null) -> String:
	if v is String or v is StringName:
		return _value_insert(String(v), loc, false, quotes)
	var src := _source_of(v)
	return _value_insert(src, loc) if loc.mode == Mode.STRING or loc.mode == Mode.TEMPLATE else src


# The command-language spelling of a value, "" when there is none.
func _source_of(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return Keywords.NULL
		TYPE_BOOL, TYPE_INT:
			return str(v)
		TYPE_FLOAT:
			var word := Keywords.float_word(v)
			return word if not word.is_empty() else var_to_str(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return ""
	# Everything else is written by the type registry as the constructor that builds it
	# (Vector2(1.0, 0.0), Array(1, 2), Dictionary(KeyValue(a, 1)) ...); "" when it has no written form.
	return _type_reg.format(v) if _type_reg != null else ""


func _unique(items: Array) -> Array:
	var seen := { }
	var out: Array = []
	for item in items:
		if seen.has(item.label):
			continue
		seen[item.label] = true
		out.append(item)
		if out.size() >= MAX_ITEMS:
			break
	return out
#endregion


class CompletionItem:
	enum Kind {
		COMMAND,
		COMMAND_ALIAS,
		TYPE,
		VARIABLE,
		VALUE,
		KEY,
	}

	var label: String # shown in the list
	var kind: int
	var detail: String = "" # tooltip text; not shown for now (draw-layer bug)
	var insert: String # spliced in place of input[start:cursor]
	var hint := "" # short dim-style note shown after the label (variables: inferred type)
	var caret := -1 # offset inside `insert` for the caret afterwards; -1 = after it


	func _init(p_label: String, p_kind: int, p_detail: String = "", p_insert: String = "") -> void:
		label = p_label
		kind = p_kind
		detail = p_detail
		insert = p_insert if not p_insert.is_empty() else p_label
