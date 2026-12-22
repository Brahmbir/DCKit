extends RefCounted

var enabled := false
var roots: Array[ProfilerNode] = []

var _stack: Array[ProfilerNode] = []


func begin(command: String) -> void:
	var node := ProfilerNode.new()
	node.name = command
	node.start_us = Time.get_ticks_usec()

	if _stack.is_empty():
		roots.append(node)
	else:
		_stack.back().children.append(node)

	_stack.push_back(node)


func end() -> void:
	if _stack.is_empty():
		return
	var node: ProfilerNode = _stack.pop_back()
	node.end_us = Time.get_ticks_usec()


func reset() -> void:
	roots.clear()
	_stack.clear()


func report() -> String:
	if roots.is_empty():
		return "No profiling data."
	var out: PackedStringArray = []
	var total := 0.0
	for r in roots:
		_print(r, "", true, out)
		total += r.total_ms()
	out.append("\nTotal: %.3f ms" % total)
	return "\n".join(out)


func _print(node: ProfilerNode, prefix: String, last: bool, out: PackedStringArray) -> void:
	var branch := "" if prefix.is_empty() else ("└── " if last else "├── ")
	out.append(prefix + branch + "%s (%.3f ms)" % [node.name, node.total_ms()])

	var next_prefix := prefix
	if not prefix.is_empty():
		next_prefix += "    " if last else "│   "

	for i in node.children.size():
		_print(node.children[i], next_prefix, i == node.children.size() - 1, out)


class ProfilerNode:
	var name: String
	var start_us: int
	var end_us: int
	var children: Array[ProfilerNode] = []


	func total_ms() -> float:
		return float(end_us - start_us) / 1000.0


	func self_ms() -> float:
		var child := 0.0
		for c in children:
			child += c.total_ms()
		return total_ms() - child
