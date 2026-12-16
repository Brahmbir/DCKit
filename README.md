<div align="center">

<img src="https://brahmbir.github.io/DCKitDocs/logos/icon.svg" width="120" height="120" alt="DCKit logo" />

<h1>DCKit</h1>

<p><strong>A modular developer console framework for Godot 4</strong></p>

[![GDScript](https://img.shields.io/badge/GDScript-Godot%204-0b39e4?style=flat-square&logoColor=white)](https://godotengine.org)
[![License](https://img.shields.io/badge/License-MIT-26dbc2?style=flat-square)](LICENSE)
[![Status](https://img.shields.io/badge/Status-Active-fa3c91?style=flat-square)]()

---

```
> player.warp Vector3(12, 0, 8)   ↵
✓ warped to (12, 0, 8) in 0.3 ms
```

</div>

---

DCKit gives Godot 4 projects a full-featured in-game developer console — from the parser that reads what you type, to the syntax-highlighted input field that shows it, to the command pipeline that runs it.

Everything is modular. Drop in the commands you need, skip the ones you don't, and extend without touching the core.

## Requirements

- Godot Engine 4.5 or later.

## Installation

1. Copy the `dckit/` folder into your project's `addons` directory.

   **Example:**

   ```
   res://addons/dckit/
   ```

2. Open **Project → Project Settings → Plugins**.

3. Locate **DCKit** in the plugin list and click **Enable**.

4. Once enabled, the addon automatically registers the **`DCKit`** autoload singleton, making it available throughout your project.

## Quick Start

DCKit runs as an autoload singleton. Enabling the plugin wires up everything and, in debug builds (or release, if enabled in project settings), spawns the console UI.

### Open and close the console

```gdscript
DCKit.toggle_console()   # bind to a key such as ~ or F1
DCKit.show_console()
DCKit.hide_console()
DCKit.is_console_open()  # bool
DCKit.console_visibility_changed.connect(func(is_open: bool): get_tree().paused = is_open)
```

### Register a command

`register()` takes a **named, typed method**. Parameter types are read from the signature, so arguments are validated, coerced and autocompleted for you. Lambdas and methods taking an `Object` are refused.

```gdscript
enum Mode { WALK, RUN }

func _ready() -> void:
	DCKit.register("player.heal", heal, "Heals the player.")
	DCKit.register("player.mode", set_mode, "Sets the movement mode.")


func heal(amount: float = 10.0) -> String:
	player.heal(amount)
	return "healed %s" % amount


func set_mode(mode: Mode) -> void:
	player.mode = mode
```

```
> player.heal 25
> player.mode RUN
```

For aliases, manual argument handling or an `Object` argument, build a `DCDefinition` with a `(ctx: DCContext) -> DCResult` handler and use `register_def()`:

```gdscript
func _on_warp(ctx: DCContext) -> DCResult:
	var pos: DCResult = await ctx.arg(0)
	player.global_position = pos.value
	return DCResult.ok("warped")


DCKit.register_def(DCDefinition.new("player.warp", _on_warp, "Teleports the player.").alias("warp"))
```

Related: `unregister()`, `has_command()`, `register_module()` (bundle commands in a `DCModule`) and `register_type()` (custom `DCType`s).

### Run a command from code

```gdscript
var result := await DCKit.run("player.warp Vector3(0, 5, 0)")
if not result.success:
	push_warning(result.message)
```

### Variables

```gdscript
DCKit.set_var("difficulty", "hard")
DCKit.get_var("difficulty", "normal")  # fallback if unset
DCKit.has_var("difficulty")
DCKit.delete_var("difficulty")
```

## Syntax at a glance

```
player.warp Vector3($x, 0, $z:8)   # constructors, variables, fallbacks
echo (var.get score 0)             # nested command as an argument
echo t"hello ${name}"; echo done   # template string, command chain
```

Bare words, quoted strings (`"…"`, `r"…"`, `t"…"`), `$var` / `$var?` / `$var:fallback`, typed constructors and nested `(commands)` are all arguments. Everything after `#` is a comment.

## Documentation

Full guides, the complete syntax reference and the API are on the documentation site: **https://brahmbir.github.io/DCKitDocs/**

A working sample project lives in [DCKitDemo](https://github.com/Brahmbir/DCKitDemo).

## Feedback

If you encounter any issues, have questions, or have suggestions for improvements, feel free to open an issue on GitHub.

This addon is still being tested, so feedback from real-world projects is greatly appreciated.

---

<div align="center">
<sub>Built for Godot 4 · GDScript · MIT License</sub>
</div>
