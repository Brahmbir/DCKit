# type_api_check.gd — the public DCType API end to end, through the DCKit autoload.
# Run:  godot --headless --path <project> -s res://addons/dckit/core/registries/type_engine/checks/type_api_check.gd
extends SceneTree

var _fails := 0
var _kit: Node


func _initialize() -> void:
	await process_frame
	_kit = root.get_node("DCKit")

	var meters := (
		DCType
		.new("Meters", "A distance.", PackedStringArray(["mtr"]))
		.returns(TYPE_FLOAT)
		.constant("one", 1.0)
		.signature(
			"Named constant",
			[DCType.Part.constant()],
			func(v):
				return v,
		)
		.signature(
			"From a number",
			[DCType.Part.number("amount")],
			func(a):
				return a,
		)
	)
	_expect("register a fluent type", _kit.register_type(meters))
	_expect("type is sealed", meters.is_sealed())
	_expect(
		"type and alias are known",
		_kit.get_type("Meters") == meters and _kit.get_type("MTR") == meters,
	)
	_expect("name list has it", "Meters" in _kit.get_type_names())
	_expect("console: Meters(5)", await _ok("echo Meters(5)", "5"))
	_expect("console: alias + constant", await _ok("echo mtr(ONE)", "1"))
	_expect("console: bad part is an error", not await _ok("echo Meters(abc)"))
	_expect("console: wrong count is an error", not await _ok("echo Meters(1, 2)"))

	meters.constant("TWO", 2.0)
	_expect("builders do nothing once sealed", not meters.constants.has("TWO"))

	# Parts by name: built-in, converted, and a type registered later.
	var pt := (
		DCType
		.new("Pt", "Doubles a Vector3.")
		.returns(TYPE_VECTOR3)
		.signature(
			"From a Vector3",
			[DCType.Part.of("Vector3", "v")],
			func(v):
				return v * 2,
		)
	)
	_expect("register Pt", _kit.register_type(pt))
	_expect("by-name built-in part", await _ok("echo Pt(Vector3(1, 2, 3))", "(2, 4, 6)"))
	_expect("by-name part converts Vector3i", await _ok("echo Pt(Vector3i(1, 2, 3))", "(2, 4, 6)"))
	_expect("by-name part rejects a number", not await _ok("echo Pt(5)"))

	var later := (
		DCType
		.new("Later", "Refers to a type that does not exist yet.")
		.returns(TYPE_FLOAT)
		.signature(
			"From Soon",
			[DCType.Part.of("Soon", "x")],
			func(x):
				return x + 1,
		)
	)
	_expect("register Later before Soon exists", _kit.register_type(later))
	var missing: DCResult = await _kit.run("echo Later(1)")
	_expect(
		"unknown part type fails at use",
		not missing.success and "not registered" in missing.message,
	)
	var soon := DCType.new("Soon").returns(TYPE_FLOAT).signature(
		"From a number",
		[DCType.Part.number("n")],
		func(n):
			return n,
	)
	_expect("register Soon", _kit.register_type(soon))
	_expect("same call works once Soon exists", await _ok("echo Later(1)", "2"))

	# Variadic and raw handler.
	var total := (
		DCType
		.new("Total")
		.returns(TYPE_FLOAT)
		.variadic_signature(
			"Sum of numbers",
			[DCType.Part.number("n")],
			func(values: Array):
				var t := 0.0
				for v in values:
					t += v
				return t,
		)
	)
	_expect("register variadic", _kit.register_type(total))
	_expect("console: Total(1, 2, 3)", await _ok("echo Total(1, 2, 3)", "6"))
	var raw := DCType.new("Raw").returns(TYPE_INT).use_handler(
		func(parts: Array):
			return parts.size(),
	)
	_expect("register raw handler", _kit.register_type(raw))
	_expect("console: raw handler wins", await _ok("echo Raw(7, 8, 9)", "3"))

	# Rejections: all or nothing, nothing stored.
	var plain := func(v):
		return v
	_expect(
		"name clash with built-in",
		not _kit.register_type(
			DCType.new("vector2").returns(TYPE_FLOAT).signature(
				"x",
				[],
				func():
					return 1,
			)
		),
	)
	_expect(
		"alias clash with built-in alias",
		not _kit.register_type(
			DCType
			.new("A1", "", PackedStringArray(["vec2"]))
			.returns(TYPE_FLOAT)
			.signature(
				"x",
				[],
				func():
					return 1,
			)
		),
	)
	_expect("  … and nothing was stored", _kit.get_type("A1") == null)
	_expect(
		"alias clash with custom alias",
		not _kit.register_type(
			DCType
			.new("A2", "", PackedStringArray(["MTR"]))
			.returns(TYPE_FLOAT)
			.signature(
				"x",
				[],
				func():
					return 1,
			)
		),
	)
	_expect(
		"first come first served",
		not _kit.register_type(
			DCType.new("METERS").returns(TYPE_FLOAT).signature(
				"x",
				[],
				func():
					return 1,
			)
		),
	)
	_expect("same object twice", not _kit.register_type(meters))
	_expect(
		"missing returns()",
		not _kit.register_type(
			DCType.new("B1").signature(
				"x",
				[],
				func():
					return 1,
			)
		),
	)
	_expect(
		"no signature and no handler",
		not _kit.register_type(DCType.new("B2").returns(TYPE_INT)),
	)
	_expect(
		"build argument count mismatch",
		not _kit.register_type(
			DCType
			.new("B3")
			.returns(TYPE_INT)
			.signature(
				"x",
				[DCType.Part.number("a")],
				func():
					return 1,
			)
		),
	)
	_expect(
		"duplicate part names",
		not _kit.register_type(
			DCType
			.new("B4")
			.returns(TYPE_INT)
			.signature(
				"x",
				[DCType.Part.number("a"), DCType.Part.number("a")],
				func(a, b):
					return a,
			)
		),
	)
	_expect(
		"bad type name",
		not _kit.register_type(
			DCType.new("bad.name").returns(TYPE_INT).signature(
				"x",
				[],
				func():
					return 1,
			)
		),
	)
	_expect("null type", not _kit.register_type(null))

	# Removal
	_expect("built-in cannot be removed", not _kit.unregister_type("Vector2"))
	_expect("unknown cannot be removed", not _kit.unregister_type("Nope"))
	_expect("custom type is removed", _kit.unregister_type("Meters"))
	_expect("  … with its alias", _kit.get_type("mtr") == null)
	_expect("  … console no longer knows it", not await _ok("echo Meters(5)"))
	_expect(
		"name is free again",
		_kit.register_type(
			DCType.new("Meters").returns(TYPE_FLOAT).signature(
				"x",
				[],
				func():
					return 0.0,
			)
		),
	)

	# Arity rules shared by the engine, analyzer and hints
	var arr: DCType = _kit.get_type("Array")
	var many: DCType.Signature = arr.signatures.filter(
		func(x):
			return x.variadic,
	)[0]
	_expect(
		"variadic accepts any count from its parts",
		many.accepts_arity(1) and many.accepts_arity(9),
	)
	_expect("variadic stays viable past its last part", many.matches_count(9))
	var v3: DCType = _kit.get_type("Vector3")
	var fixed: DCType.Signature = v3.signatures.filter(
		func(x):
			return x.parts.size() == 3,
	)[0]
	_expect("fixed signature is exact", fixed.accepts_arity(3) and not fixed.accepts_arity(4))
	_expect(
		"fixed signature runs out of room",
		fixed.matches_count(3) and not fixed.matches_count(4),
	)
	_expect("two same-arity forms: the second is accepted", _kit.analyze("echo Vector3(UP)").ok())

	print(
		"\n%s"
		% ("all type API checks passed" if _fails == 0 else "%d type API checks FAILED" % _fails)
	)
	quit(1 if _fails > 0 else 0)


func _ok(line: String, contains := "") -> bool:
	var r: DCResult = await _kit.run(line)
	return r.success and (contains == "" or contains in r.value_text())


func _expect(label: String, cond: bool) -> void:
	if not cond:
		_fails += 1
	print("  %s  %s" % ["ok  " if cond else "FAIL", label])
