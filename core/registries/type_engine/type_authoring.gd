# type_authoring.gd — helpers for the ./inbuilt type files, which extend this script.
# Thin wrappers over the public DCType API; the registry never calls them.
extends RefCounted

const DCFloat = preload("./float_part.gd")
const DCInt = preload("./int_part.gd")


static func part_float(p_name: String, p_desc := "") -> DCType.Part:
	return DCType.Part.number(p_name, p_desc)


static func part_int(p_name: String, p_desc := "") -> DCType.Part:
	return DCType.Part.integer(p_name, p_desc)


## The hint names the Variant type (`p_label` overrides it) and accepts its conversion family
## unless `p_accepts` says otherwise.
static func part_of(
	p_type: int,
	p_name: String,
	p_desc := "",
	p_accepts: Variant = null,
	p_label := "",
) -> DCType.Part:
	var p := DCType.Part.of(
		p_label if not p_label.is_empty() else type_string(p_type),
		p_name,
		p_desc,
	)
	p.target_type = p_type
	if p_accepts != null:
		p.accepts(p_accepts)
	return p


static func part_const() -> DCType.Part:
	return DCType.Part.constant()


static func part_custom(
	p_name: String,
	p_type_hint: String,
	p_desc: String,
	p_extract: Callable,
	p_expected: String,
	p_accepts: Array = [],
	p_suggest: Variant = null,
	p_why := Callable(),
) -> DCType.Part:
	var p := DCType.Part.custom(p_name, p_type_hint, p_desc, p_extract, p_expected)
	p.accepts(p_accepts)
	if p_suggest != null:
		p.completions(p_suggest)
	if p_why.is_valid():
		p.explain_with(p_why)
	return p


## The shared start of a math type: Variant type, how it is written back, its constants.
static func math_type(
	p_name: String,
	p_type: int,
	p_desc: String,
	p_decompose: Callable,
	p_consts := { },
	p_aliases := PackedStringArray(),
) -> DCType:
	return DCType \
			.new(p_name, p_desc, p_aliases) \
			.returns(p_type) \
			.canonical(p_decompose) \
			.constants_from(p_consts)


## `Type()` — the type's default value (zero vector, identity matrix, empty rect…).
static func zero_form(def: DCType, p_desc: String) -> DCType:
	var type := def.return_type
	return def.signature(
		p_desc,
		[],
		func():
			return type_convert(null, type),
	)


## `Type(NAME)` — one of the type's constants.
static func constant_form(def: DCType) -> DCType:
	return def.signature("Named constant", [part_const()], same)


## A form whose single part already is the value (or converts to it).
static func same_form(def: DCType, p_desc: String, p_part: DCType.Part) -> DCType:
	return def.signature(p_desc, [p_part], same)


## The identity build: the single part already is the value.
static func same(v: Variant) -> Variant:
	return v
