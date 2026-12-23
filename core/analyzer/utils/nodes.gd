## The syntax tree the parser builds and the analyzer and executor walk. Every node keeps its exact
## source span, and a missing piece of the source becomes an ErrorNode so the tree stays whole.
extends RefCounted

## How a command is joined to the one before it in a chain.
enum Link {
	ALWAYS, # first command, or after ';'
	AND, # after '&&': only if the last command that ran succeeded
	OR, # after '||': only if the last command that ran failed
}


## Every node: exact source span [start_pos, end_pos) and two recovery flags.
class AstNode:
	var start_pos := -1
	var end_pos := -1
	var open := false # closing token missing in the source
	var bad := false # already has an error; later passes should not pile on


	func children() -> Array:
		return []


## The bare keyword `null`: a real null value, not text. Quoted "null" stays a StringNode.
class NullNode extends AstNode:
	func _init(p_start := -1, p_end := -1) -> void:
		start_pos = p_start
		end_pos = p_end


## The bare keywords `inf`, `-inf` and `nan` (lowercase): real float values. Quoted 'inf' stays a
## StringNode, and a bare INF / NAN is plain text (a constructor constant name).
class FloatConstNode extends AstNode:
	var value: float


	func _init(p_value: float, p_start := -1, p_end := -1) -> void:
		value = p_value
		start_pos = p_start
		end_pos = p_end


## One command and its arguments. `link` says how it follows the previous command.
class CommandNode extends AstNode:
	var link: int = Link.ALWAYS
	var name: String
	var name_pos: int
	var args: Array = []
	var semi_pos := -1 # offset of the ';', '&&' or '||' that ended this command (top level or inside a group)


	func _init(p_name: String, p_start: int) -> void:
		name = p_name
		start_pos = p_start
		name_pos = p_start
		end_pos = p_start + p_name.length()


	func children() -> Array:
		return args


## `( a ; b && c )`: several commands in brackets. Each has its own `link`; the value is the last
## command that ran. A plain `( a b )` stays a CommandNode.
class GroupNode extends AstNode:
	var commands: Array = [] # CommandNode


	func children() -> Array:
		return commands


## A literal text value; `quoted` is true when it was written in quotes.
class StringNode extends AstNode:
	var value: String
	var quoted: bool
	var cast := TYPE_NIL # NodePath / StringName for ^"..." / &"..."


	func _init(p_value: String, p_quoted := false, p_start := -1, p_end := -1) -> void:
		value = p_value
		quoted = p_quoted
		start_pos = p_start
		end_pos = p_end if p_end != -1 else p_start + p_value.length()


	## The runtime value: bare text gets its natural type, quoted text stays text.
	func literal() -> Variant:
		match cast:
			TYPE_NODE_PATH:
				return NodePath(value)
			TYPE_STRING_NAME:
				return StringName(value)
		return value if quoted else _DCKitNS.Literal.infer(value)


## "text ${var} text" — only when it interpolates; plain "text" collapses to StringNode.
class TemplateNode extends AstNode:
	var segments: Array = [] # StringNode | VariableNode


	func _init(p_start: int) -> void:
		start_pos = p_start


	func children() -> Array:
		return segments


## `$name` or `${name}`. `modifier` is "", "?" (silent) or ":" (followed by `fallback`).
class VariableNode extends AstNode:
	var name: String
	var is_silent: bool # '?' or ':fallback' — a missing variable is not an error
	var fallback: AstNode = null # AstNode | null (only after ':')
	var modifier := "" # "", "?" or ":"
	var braced := false


	func _init(p_name: String, p_silent := false, p_start := -1) -> void:
		name = p_name
		is_silent = p_silent
		start_pos = p_start
		end_pos = p_start + p_name.length() + 1


	func children() -> Array:
		return [] if fallback == null else [fallback]


## A constructor call such as `Vector2(1, 2)`; `parts` are its arguments.
class TypeNode extends AstNode:
	var type_name: String
	var type_pos: int
	var parts: Array = []


	func _init(p_type: String, p_start: int) -> void:
		type_name = p_type
		type_pos = p_start
		start_pos = p_start


	func children() -> Array:
		return parts


## `[a, b, c]`
class ArrayNode extends AstNode:
	var items: Array = []


	func _init(p_start: int) -> void:
		start_pos = p_start


	func children() -> Array:
		return items


## One `key: value` pair of a DictNode; `colon_pos` stays -1 while the colon is missing.
class DictEntry extends AstNode:
	var key: AstNode
	var value: AstNode
	var colon_pos := -1


	func _init(p_start: int) -> void:
		start_pos = p_start


	func children() -> Array:
		var out: Array = []
		for c in [key, value]:
			if c != null:
				out.append(c)
		return out


## `{key: value, ...}`
class DictNode extends AstNode:
	var entries: Array = [] # DictEntry


	func _init(p_start: int) -> void:
		start_pos = p_start


	func children() -> Array:
		return entries


## Placeholder so the tree stays whole: `missing` = zero-width (a value that is absent),
## otherwise it covers source that could not be understood.
class ErrorNode extends AstNode:
	var missing := false


	func _init(p_start: int, p_end: int, p_missing := false) -> void:
		start_pos = p_start
		end_pos = p_end
		missing = p_missing
		bad = true
