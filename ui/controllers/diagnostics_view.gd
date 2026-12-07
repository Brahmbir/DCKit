extends RefCounted
## Holds the current diagnostics and notifies listeners only when they change.

signal diagnostics_changed(diagnostics)

var diagnostics: Array = []


func update(new_diagnostics: Array) -> void:
	if _same_diagnostics(diagnostics, new_diagnostics):
		return
	diagnostics = new_diagnostics
	diagnostics_changed.emit(diagnostics)


func _same_diagnostics(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false

	for i in a.size():
		var x = a[i]
		var y = b[i]

		if x.message != y.message:
			return false
		if x.position != y.position:
			return false
		if x.length != y.length:
			return false
		if x.severity != y.severity:
			return false
		if x.hint != y.hint:
			return false
		if x.related_pos != y.related_pos:
			return false
		if x.fixes.size() != y.fixes.size():
			return false
		if not x.fixes.is_empty() and x.fixes[0].edits != y.fixes[0].edits:
			return false

	return true
