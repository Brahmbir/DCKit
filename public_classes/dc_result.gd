## What a command hands back: success or failure, data, and text for the console.
##
## [b]Making one[/b]
## [codeblock]
## DCResult.ok(42)               # success with data (the console prints it)
## DCResult.ok(42, "Answer: 42") # data for scripts, different text for the console
## DCResult.say("Saved.")        # success, text only, nothing to hand back
## DCResult.fail("No such file") # failure, error text only
## [/codeblock]
## [b]value[/b] is for scripts and variables ([code]$x = some_command[/code]); [b]message[/b] is for people
## and may use BBCode. The console prints the message if there is one, otherwise the value, never both.
## A command that returns a large value and wants a quiet log leaves the message empty or short.
##
## Log files strip valid style tags from messages, keep links, images and tables as plain text, and leave
## unknown bracket text such as [code][net][/code] as typed. A command echo is written exactly as typed.
class_name DCResult
extends RefCounted

const _NULL_TEXT := preload("./helper_class/keywords.gd").NULL

## True when the command succeeded.
var success: bool
## The data handed to scripts and variables. Null on failure and after [method say].
var value: Variant
## Display text for the console and log. On failure, the error text.
var message: String

var _has_value := true
var _literal := false
var _source := ""
var _quoted := false
var _text := "" # bare source text


#region Making results
## Success with data and optional display text. [code]ok(null)[/code] is a real null value.
## The display text is shown as BBCode: wrap any user-supplied text in it with [method escape].
static func ok(p_value: Variant = null, p_message := "") -> DCResult:
	return _make(true, p_value, p_message)


## Success with text only: nothing to hand back, and [method has_value] is false.
## The text is shown as BBCode: wrap any user-supplied text in it with [method escape].
static func say(p_message: String) -> DCResult:
	var r := _make(true, null, p_message)
	r._has_value = false
	return r


## Failure. Scripts see no value, only the error text.
static func fail(p_message := "") -> DCResult:
	return _make(false, null, p_message)


# Executor only: a bare word the parser kept as a string.
static func _from_literal(s: String) -> DCResult:
	var r := _make(true, s, "")
	r._literal = true
	r._quoted = true
	return r


## Makes text safe to put in a BBCode message: "[" is shown literally instead of starting a tag.
## Failure messages and values are escaped for you; call this on user text inside ok() / say() messages and log messages.
static func escape(text: String) -> String:
	return text.replace("[", "[lb]")


static func _make(p_success: bool, p_value: Variant, p_message: String) -> DCResult:
	var r := DCResult.new()
	r.success = p_success
	r.value = p_value
	r.message = p_message
	return r
#endregion


#region Reading results
## False only for results made with [method say].
func has_value() -> bool:
	return _has_value


## True for a bare word kept as a string by the parser.
func is_literal() -> bool:
	return _literal


## The value as a string: "" for null, a string as itself, anything else as var_to_str().
func value_text() -> String:
	if not _text.is_empty():
		return _text
	if value == null:
		return ""
	if value is String:
		return value
	return var_to_str(value)


## Whether the result counts as true in conditions. A failure, null, 0, 0.0 and the strings "", "false"
## and "0" are false; everything else, including empty arrays and dictionaries, is true.
func is_truthy() -> bool:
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


## The message, prefixed on failure with the command that produced it. Use this to embed or display errors.
func full_message() -> String:
	if success or _source.is_empty():
		return message
	return "%s: %s" % [_source, message]


## What the console and log show: the error on failure, else the message, else the value
## (BBCode-escaped; a real null prints as the null keyword).
func display_text() -> String:
	if not success:
		return escape(full_message())
	if not message.is_empty():
		return message
	if _has_value and value == null:
		return _NULL_TEXT
	return value_text().replace("[", "[lb]")
#endregion


func _to_string() -> String:
	if success:
		return "OK | %s | %s" % [var_to_str(value), message]
	return "FAIL | %s" % full_message()


# Executor only. First stamp wins, so a failure bubbling up through outer commands keeps its origin.
func _stamp(p_source: String) -> void:
	if not success and _source.is_empty():
		_source = p_source
