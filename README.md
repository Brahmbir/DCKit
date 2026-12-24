<div align="center">

<img src="https://brahmbir.github.io/DCKitDocs/logos/icon.svg" width="120" height="120" alt="DCKit logo" />

<h1>DCKit</h1>

<p><strong>A modular developer console framework for Godot 4</strong></p>

[![GDScript](https://img.shields.io/badge/GDScript-Godot%204-0b39e4?style=flat-square&logoColor=white)](https://godotengine.org)
[![License](https://img.shields.io/badge/License-MIT-26dbc2?style=flat-square)](LICENSE)
[![Status](https://img.shields.io/badge/Status-Release%20candidate-fa3c91?style=flat-square)]()

</div>

---

DCKit is an in-game developer console: a command language, typed arguments and constructors, variables, autocomplete, syntax highlighting, scripts and profiling. Register your own functions as commands, and turn off the modules you don't need.

## Requirements

- Godot Engine 4.5 or later.

## Installation

1. Copy the `dckit/` folder to `res://addons/dckit/`.
2. Open **Project → Project Settings → Plugins** and enable **DCKit**.

Enabling the plugin adds the **`DCKit`** autoload singleton.

## Quick Start

### Open and close the console

The console has no built-in open key. Call these from your own input handling:

```gdscript
DCKit.toggle_console()   # e.g. bind to ` or F1
DCKit.show_console()
DCKit.hide_console()
DCKit.is_console_open()  # bool
DCKit.console_visibility_changed.connect(func(is_open: bool): get_tree().paused = is_open)
```

### Register a command

`register_method()` takes a **named method**. Types and defaults are read from its signature, so arguments are validated, converted and autocompleted. Lambdas and methods taking an `Object` are refused.

```gdscript
enum Mode { WALK, RUN }

func _ready() -> void:
	DCKit.register_method("player.heal", heal, "Heals the player.")
	DCKit.register_method("player.mode", set_mode, "Sets the movement mode.")


func heal(amount: float = 10.0) -> String:
	return "healed %s" % amount


func set_mode(mode: Mode) -> String:
	return "mode %s" % Mode.keys()[mode]
```

```
player.heal 25
player.mode RUN
```

### Full control: `DCDefinition`

Use a `(ctx: DCContext) -> DCResult` handler for aliases, variable argument counts or `Object` handling. Always check `success` on each argument.

```gdscript
func _on_warp(ctx: DCContext) -> DCResult:
	if ctx.arg_count() != 1:
		return DCResult.fail("Usage: player.warp <position>")
	var pos: DCResult = await ctx.arg(0)
	if not pos.success:
		return pos
	if not pos.value is Vector3:
		return DCResult.fail("Position must be a Vector3.")
	return DCResult.ok(pos.value, "warped")


DCKit.register_definition(
	DCDefinition.new("player.warp", _on_warp, "Teleports the player.", ["position"]).alias("warp"))
```

### Group commands in a module

```gdscript
class CheatModule extends DCModule:
	func get_module_id() -> String:
		return "cheats"

	func get_command_definitions() -> Array[DCDefinition]:
		return [DCDefinition.new("cheat.god", _god, "God mode.")]

	func _god(_ctx: DCContext) -> DCResult:
		return DCResult.say("god mode on")


DCKit.register_module(CheatModule.new())
```

### Custom types

```gdscript
var span := DCType.new("Span", "A minimum and maximum.").returns(TYPE_VECTOR2)
span.signature("Min, max",
	[DCType.Part.number("min"), DCType.Part.number("max")],
	func(a, b): return Vector2(a, b))
DCKit.register_type(span)   # then: echo Span(1, 5)
```

### Run a command from code

```gdscript
var result := await DCKit.run("player.heal 5")
if not result.success:
	push_warning(result.message)
```

Only one `run()` can be active at a time. Inside a `ctx` handler, use `await ctx.run_nested("...")`.

### Variables

```gdscript
DCKit.set_var("difficulty", "hard")
await DCKit.get_var("difficulty", "normal")  # default if unset or failing
DCKit.has_var("difficulty")
DCKit.delete_var("difficulty")
```

### Logging

```gdscript
DCKit.log_info("Loaded")
DCKit.log_warn("Low memory")
DCKit.log_error("Save failed")
```

Log text is BBCode. Wrap untrusted text in `DCResult.escape()`.

## Syntax

```
player.heal 25                        # words are arguments
echo "quoted text"                    # also r"raw"
echo Vector3(1, 0, 2)                 # typed constructor
echo [1, 2] ; echo {a: 1}             # array, dictionary
echo (math.add 1 (math.mul 2 3))      # nested command
var.set hp 80
echo $hp                              # variable
echo ${mp?}                           # optional: empty if unset
echo ${mp:50}                         # default if unset, null or empty
echo t"hp is ${hp}"                   # template string
echo a ; echo b                       # always run next
echo a && echo b                      # run if previous succeeded
echo a || echo c                      # run if previous failed
```

- `?` and `:` need braces: `${x?}`, `${x:8}`.
- Template strings only expand `${name}`.
- `#` starts a comment, even inside an unquoted word. Quote colors: `"#ff0000"`.

## Built-in commands

| Module  | Commands                                                                                                                                  |
| ------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| Core    | `help` `list_cmd` `clear` `profile` `var.set` `var.setd` `var.get` `var.exists` `var.list` `var.delete` `var.try_delete`                  |
| Utility | `echo` `wait` `abort` `time` `type_of`                                                                                                    |
| Logic   | `if` `not` `and` `or` `try` `repeat` `while` `cmp.eq` `cmp.neq` `cmp.gt` `cmp.gte` `cmp.lt` `cmp.lte` `cmp.in` `cmp.contains` `cmp.empty` |
| Math    | `math.add` `sub` `mul` `div` `mod` `abs` `min` `max` `clamp` `round` `floor` `ceil` `sqrt` `pow` (all prefixed `math.`)                   |
| String  | `str.upper` `lower` `trim` `len` `contains` `starts_with` `ends_with` `replace` `split` `join` `slice` (all prefixed `str.`)              |
| Batch   | `bat`                                                                                                                                     |
| System  | `sys.info` `perf` `tree` `orphans`                                                                                                        |

Run `help <command>` for usage.

## Scripts

`bat <file>` runs a text file line by line and stops at the first failure. Lines starting with `#` are comments. Files live in `res://batch_file` by default, `.txt` is optional, and paths outside that folder are refused unless `batch_allow_outside_root` is on.

## Console shortcuts

| Key                                                | Action              |
| -------------------------------------------------- | ------------------- |
| `Ctrl+Space` (`Option+Space` on macOS)             | Toggle autocomplete |
| `Ctrl+Shift+Space` (`Option+Shift+Space` on macOS) | Toggle info panel   |
| `Tab`                                              | Accept suggestion   |

## Configuration

Settings are under `addons/DCKit/` in **Project Settings**: console mode (dock or window), scaling, modules, execution limits, logging, history and batch folder. At runtime, use `DCKit.get_ui_config()`.

## Release builds

The console is disabled in release exports unless `export/enable_in_release` is on. Calls to `DCKit` then fail or do nothing, so check `DCKit.has_backend()` if needed. The `dckit_include` and `dckit_exclude` export feature tags override the setting.

## Documentation

- Docs: https://brahmbir.github.io/DCKitDocs/
- Sample project: [DCKitDemo](https://github.com/Brahmbir/DCKitDemo)

## Feedback

Please open a GitHub issue for bugs and suggestions.

---

<div align="center">
<sub>Built for Godot 4 · GDScript · MIT License</sub>
</div>
