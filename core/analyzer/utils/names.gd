## Name rules shared by the parser and the command registry. Every check returns [] when the name is
## valid, else [char_index, message], so a caller can underline the exact character.
extends RefCounted

const Lexer := _DCKitNS.Analyzer.Lexer
const COMMAND_HINT := "Command names use letters, digits and '_', with '.' between segments (e.g. player.heal)."


## [] when valid, else [char_index, message]. Same rule the command registry enforces.
static func command_name_error(name: String) -> Array:
	if name.is_empty():
		return [0, "A command name cannot be empty."]
	var segment_start := true
	for i in name.length():
		var c := name.unicode_at(i)
		if c == Lexer.C_DOT:
			if segment_start:
				return [i, "A command name cannot have an empty segment (leading or double '.')."]
			segment_start = true
		elif segment_start:
			if not _is_start(c):
				if Lexer.is_digit(c):
					return [i, "A command name segment cannot start with a digit."]
				return [i, "Invalid character '%s' in command name '%s'." % [name[i], name]]
			segment_start = false
		elif not _is_char(c):
			return [i, "Invalid character '%s' in command name '%s'." % [name[i], name]]
	if segment_start:
		return [name.length() - 1, "A command name cannot end with a '.'."]
	return []


## [] when valid, else [char_index, message].
static func type_name_error(name: String) -> Array:
	if name.is_empty():
		return [0, "A type name cannot be empty."]
	var dot := name.find(".")
	if dot >= 0:
		return [dot, "Constructor type '%s' cannot be a dotted name." % name]
	for i in name.length():
		var c := name.unicode_at(i)
		if not (_is_start(c) or (i > 0 and _is_char(c))):
			if i == 0 and Lexer.is_digit(c):
				return [i, "A type name cannot start with a digit."]
			return [i, "Invalid character '%s' in type name '%s'." % [name[i], name]]
	return []


static func _is_start(c: int) -> bool:
	return Lexer.is_ident_start(c)


static func _is_char(c: int) -> bool:
	return Lexer.is_ident_char(c)
