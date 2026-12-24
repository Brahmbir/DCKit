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


var _sessions := 0


## Starts a profiling session and returns its root node. Sessions can nest or overlap:
## profiling stays on until the last one ends, and each session reports only its own subtree.
func start_session(label: String) -> ProfilerNode:
	if _sessions == 0:
		reset()
	_sessions += 1
	enabled = true
	begin(label)
	return _stack.back()


## Ends a session and returns its report. `skip_root` leaves out the session's own line.
func end_session(session: ProfilerNode, skip_root := false) -> String:
	session.end_us = Time.get_ticks_usec()
	_stack.erase(session)
	var text := _report_of(session, skip_root)
	_sessions = maxi(_sessions - 1, 0)
	if _sessions == 0:
		enabled = false
		reset()
	return text


func _report_of(node: ProfilerNode, skip_root: bool) -> String:
	var out: PackedStringArray = []
	var total := 0.0
	if skip_root:
		if node.children.is_empty():
			return "No profiling data."
		for child in node.children:
			_print(child, "", true, out)
			total += child.total_ms()
	else:
		_print(node, "", true, out)
		total = node.total_ms()
	out.append("\nTotal: %.3f ms" % total)
	return "\n".join(out)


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
