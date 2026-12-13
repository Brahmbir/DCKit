## What a command hands back.
##
## [b]value[/b] is the data: what scripts, variables and nested commands receive
## ([code]$x = some_command[/code]). It can be any Variant, including large strings, arrays and
## dictionaries.
## [br][b]message[/b] is the display text: what the console prints on success when it is not empty.
## It is written by the command author and may use BBCode.
##
## The console prints [code]message[/code] if there is one, otherwise the text form of
## [code]value[/code]. It never prints both. A command that wants its data visible puts it in the
## message too (formatted however suits it); a command that returns a large value and wants a quiet
## log leaves the message short or empty.
##
## Log file: valid style tags in a message are stripped; links, images and tables are kept in a
## plain text form; unknown bracket text such as [code][net][/code] is left as typed. A command
## echo is always written exactly as typed.
##
## Failures use [code]message[/code] only (see [method fail]).
class_name DCResult
extends RefCounted

const Keywords := preload("./helper_class/keywords.gd")

## Console text for a real null (done() has no value and prints nothing).
const NULL_TEXT := Keywords.NULL

var success: bool

## The data handed to scripts and variables. Not printed when [member message] is set.
var value: Variant

## Display text for the console and log. Overrides printing [member value]. May contain BBCode.
var message: String

var literal: bool

## False only for results made with done(): the command succeeded and has nothing to hand back.
var has_value := true
var _source := ""


## Success with no value (a message-only command). ok(null) stays a real null value.
static func done(msg := "") -> DCResult:
	var r := _make(true, null, msg)
	r.has_value = false
	return r


static func ok(v: Variant = null, msg := "") -> DCResult:
	return _make(true, v, msg)


static func fail(msg := "") -> DCResult:
	return _make(false, null, msg)


static func from_literal(s: String) -> DCResult:
	var r := _make(true, s, "")
	r.literal = true
	return r


static func _make(p_success: bool, v: Variant, msg: String) -> DCResult:
	var r := DCResult.new()
	r.success = p_success
	r.value = v
	r.message = msg
	return r


func _to_string() -> String:
	return "OK | %s" % var_to_str(value) if success else "FAIL | %s" % message


func text() -> String:
	if value == null:
		return ""
	if value is String:
		return value
	return var_to_str(value)


func truthy() -> bool:
	if not success:
		return false
	match typeof(value):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return value
		TYPE_INT, TYPE_FLOAT:
			return value != 0
		TYPE_STRING:
			return not (value.strip_edges().to_lower() in ["", "false", "0"])
	return true


## Failure text including the command that produced it. Use this when embedding or displaying.
func full_message() -> String:
	if success or _source.is_empty():
		return message
	return "%s: %s" % [_source, message]


func log_text() -> String:
	if not success:
		return full_message()
	if not message.is_empty():
		return message
	if has_value and value == null:
		return NULL_TEXT
	return text().replace("[", "[lb]")


## Executor only. First stamp wins, so a failure bubbling up through outer commands keeps its origin.
func _stamp(p_source: String) -> void:
	if not success and _source.is_empty():
		_source = p_source
