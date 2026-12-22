class_name DCAnalysisResult
extends RefCounted

## The most diagnostics one analysis (or one lexer pass) keeps.
const MAX_DIAGNOSTICS := 100

const Spec := preload("./helper_class/spec_base.gd")

var tokens: Array = []
var ast: Array = []
var diagnostics: Array = []
var scope: Scope


func _init() -> void:
	scope = Scope.new()


## An analysis that failed before it started (e.g. the console is disabled): [method ok] is false and one
## error diagnostic carries [param message].
static func failed(message: String) -> DCAnalysisResult:
	var r := DCAnalysisResult.new()
	r.diagnostics.append(
		Diagnostic.new(message, 0, 0, Diagnostic.Severity.ERROR, Diagnostic.Source.SEMANTIC)
	)
	return r


func ok() -> bool:
	for d in diagnostics:
		if d.severity == Diagnostic.Severity.ERROR:
			return false
	return true


func has_warnings() -> bool:
	for d in diagnostics:
		if d.severity == Diagnostic.Severity.WARNING:
			return true
	return false


class Diagnostic:
	enum Severity {
		HINT,
		WARNING,
		ERROR,
	}
	enum Source {
		LEXER,
		PARSER,
		SEMANTIC,
	}

	var message: String
	var position: int
	var length: int = 1
	var severity: int = Severity.ERROR
	var source: int = Source.LEXER
	var hint: String = ""
	var related_pos: int = -1
	var related_len: int = 0
	var related_message: String = ""
	var fixes: Array = [] # Array[Fix]


	func with_hint(text: String) -> Diagnostic:
		hint = text
		return self


	func with_related(pos: int, len: int, text: String) -> Diagnostic:
		related_pos = pos
		related_len = len
		related_message = text
		return self


	func with_fix(title: String, start: int, end: int, text: String) -> Diagnostic:
		fixes.append(Fix.new(title, [{ start = start, end = end, text = text }]))
		return self


	func to_ui_dict() -> Dictionary:
		return {
			"message": message,
			"position": position,
			"length": length,
			"severity": severity,
			"source": source,
			"severity_name": Severity.keys()[severity],
			"source_name": Source.keys()[source],
			"range_text": "Pos %d • Len %d" % [position, length],
			"hint": hint,
			"related_pos": related_pos,
			"related_len": related_len,
			"related_message": related_message,
			"has_fix": not fixes.is_empty(),
			"actions": fixes.map(
				func(f):
					return { "title": f.title },
			),
		}


	func _init(msg: String, pos: int, len := 1, sev := Severity.ERROR, src := Source.LEXER) -> void:
		message = msg
		position = pos
		length = len
		severity = sev
		source = src


	func _to_string() -> String:
		return "[%s/%s pos=%d] %s" % [
			Severity.keys()[severity],
			Source.keys()[source],
			position,
			message,
		]


## Replace source[start:end] with text, for every edit in `edits` (apply back to front).
class Fix:
	var title: String
	var edits: Array # [{ start: int, end: int, text: String }]


	func _init(p_title: String, p_edits: Array) -> void:
		title = p_title
		edits = p_edits


class Scope:
	enum Kind {
		EMPTY,
		COMMAND,
		TYPE,
		ARRAY_ITEM,
		DICT_KEY,
		DICT_VALUE,
	}

	var kind: int = Kind.EMPTY
	# COMMAND: "" = cursor at name position
	var name: String = ""
	# COMMAND: -1 = at name, 0+ = Nth arg slot
	var arg_index: int = -1
	# TYPE: the type being constructed
	var type_name: String = ""
	# TYPE: 0-based part index
	var part_index: int = 0
	# ARRAY_ITEM / DICT_KEY / DICT_VALUE: the COMMAND or TYPE scope whose argument slot holds
	# the collection, and the keys (String) / indexes (int) leading from that slot to this collection.
	var owner: Scope = null
	var path: Array = []
	# ARRAY_ITEM / DICT_*: 0-based item / entry slot under the cursor
	var index: int = -1
	# DICT_VALUE: key of the entry being edited. DICT_*: keys already present elsewhere in the dictionary.
	var key: String = ""
	var used_keys: Array = []
	# TYPE: the scope whose argument slot holds this type call, and the path from that slot to it
	# (null when the call is not inside a slot, e.g. at the top level of a script).
	var host: Scope = null
	var host_path: Array = []
	# The AST node this scope is about (CommandNode / TypeNode / ArrayNode / DictNode), or null.
	var node = null
	# → DCDefinition |  DCType | null (collections: the owner's)
	var _active_ref: WeakRef = WeakRef.new()


	## The definition or type under the cursor (a DCDefinition or DCType), or null when there is none.
	func get_active() -> Object:
		return _active_ref.get_ref()


	## The hint of the parameter (or the spec of the type part) the cursor is in ({} for the name or an extra argument).
	func slot_spec() -> Dictionary:
		var o: Scope = owner if owner != null else self
		var def = o.get_active()
		if def == null:
			return { }
		if o.kind == Kind.COMMAND:
			var i := o.param_index()
			return def.params[i].read_hint().duplicate(true) if i >= 0 and i < def.params.size() else { }
		for sig in def.signatures:
			if o.part_index < sig.parts.size() and not sig.parts[o.part_index].spec.is_empty():
				return sig.parts[o.part_index].spec
		return { }


	## The spec of the slot a TYPE call sits in, e.g. the parameter that receives Array(...). {} when none.
	func host_spec() -> Dictionary:
		if host == null:
			return { }
		var def = host.get_active()
		if (
			host.kind == Kind.TYPE and def != null
			and (def.name == "Dictionary" or def.name == "TypedDictionary")
		):
			return host.host_spec() # Dictionary(...) merges its parts, so they fill the same slot
		return Spec.at(host.slot_spec(), host_path)


	## The spec of the collection under the cursor.
	func focus_spec() -> Dictionary:
		return Spec.at(slot_spec(), path)


	## What the cursor is filling: the item / value spec inside a collection, else focus_spec().
	func target_spec() -> Dictionary:
		var s := focus_spec()
		match kind:
			Kind.ARRAY_ITEM:
				return s.get("items", { })
			Kind.DICT_VALUE:
				return Spec.at(s, [key])
		return s


	## The parameter the cursor is on. For a command this is arg_index, except that a rest
	## parameter owns every argument after it, so those map back onto it. -1 = the name.
	func param_index() -> int:
		if kind != Kind.COMMAND or arg_index < 0:
			return arg_index
		var def = get_active()
		if def != null and not def.params.is_empty() and arg_index >= def.params.size():
			if def.params.back().is_rest:
				return def.params.size() - 1
		return arg_index


	func _to_string() -> String:
		match kind:
			Kind.COMMAND:
				return "COMMAND(name='%s' arg=%d)" % [name, arg_index]
			Kind.TYPE:
				return "TYPE(type='%s' part=%d)" % [type_name, part_index]
			Kind.ARRAY_ITEM:
				return "ARRAY_ITEM(index=%d path=%s in %s)" % [index, path, owner]
			Kind.DICT_KEY:
				return "DICT_KEY(key='%s' index=%d used=%s path=%s in %s)" % [
					key,
					index,
					used_keys,
					path,
					owner,
				]
			Kind.DICT_VALUE:
				return "DICT_VALUE(key='%s' index=%d used=%s path=%s in %s)" % [
					key,
					index,
					used_keys,
					path,
					owner,
				]
			_:
				return "EMPTY"
