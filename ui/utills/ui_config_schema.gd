extends RefCounted

signal value_changed(key: String, value: Variant)


class Entry extends RefCounted:
	var type: String # enum | bool | int | float | color
	var enum_dict := { }
	var min_value := -INF
	var max_value := INF
	var setter: Callable # pushes the value into the live UI
	var target: Resource # resource holding this key
	var owner: Object # null = host-owned, else the console


var config: DCUIConfig
var _entries := { }


func _init(p_config: DCUIConfig) -> void:
	config = p_config
	_derive(config, null)


#region registration
func bind(key: String, setter: Callable) -> void: # host: core key -> live setter
	if _entries.has(key):
		_entries[key].setter = setter


func register_console(res: DCConsoleConfig, console: Object) -> void:
	_derive(res, console)


func remove_owner(owner: Object) -> void:
	for key in _entries.keys():
		if _entries[key].owner == owner:
			_entries.erase(key)


func _derive(res: Resource, owner: Object) -> void:
	for p in res.get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		if _entries.has(p.name):
			_DCKitNS.error("ConfigSchema", "key '%s' already registered, skipped" % p.name)
			continue
		var e := Entry.new()
		match p.type:
			TYPE_BOOL:
				e.type = "bool"
			TYPE_COLOR:
				e.type = "color"
			TYPE_FLOAT:
				e.type = "float"
			TYPE_INT:
				e.type = "int"
			_:
				continue
		if p.hint == PROPERTY_HINT_ENUM:
			e.type = "enum"
			e.enum_dict = _parse_enum_hint(p.hint_string)
		elif p.hint == PROPERTY_HINT_RANGE:
			var parts: PackedStringArray = p.hint_string.split(",")
			e.min_value = float(parts[0])
			e.max_value = float(parts[1])
		e.target = res
		e.owner = owner
		if owner:
			var key: String = p.name
			e.setter = func(v):
				owner.apply_config_key(key, v)
		_entries[p.name] = e
#endregion


#region apply / read
func set_value(key: String, raw: Variant) -> bool:
	if not _entries.has(key):
		_DCKitNS.error("DCUIConfig.set('%s')" % key, "unknown config key, skipped")
		return false
	var e: Entry = _entries[key]
	var v = _coerce(key, e, raw)
	if v == null:
		return false
	if e.setter.is_valid():
		e.setter.call(v) # before storing: set_mode() & co. early-return on unchanged values
	e.target.set(key, v)
	value_changed.emit(key, v)
	return true


func apply(values: Dictionary) -> void:
	for key in values:
		set_value(key, values[key])


func apply_resource(cfg: DCUIConfig) -> void:
	for key in _entries:
		if _entries[key].owner == null:
			set_value(key, cfg.get(key))
	if cfg.console:
		apply_console_resource(cfg.console)


func apply_console_resource(res: DCConsoleConfig) -> void:
	for p in res.get_property_list():
		if (
			(p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE)
			and _entries.has(p.name) and _entries[p.name].owner
		):
			set_value(p.name, res.get(p.name))


func snapshot() -> Dictionary:
	var result := { }
	for key in _entries:
		var e: Entry = _entries[key]
		var cur = e.target.get(key)
		var info := { "type": e.type }
		if e.type == "enum":
			info["value"] = String(e.enum_dict.find_key(cur)).to_lower()
			info["options"] = e.enum_dict.keys().map(
				func(k):
					return String(k).to_lower(),
			)
		else:
			info["value"] = cur
		if e.min_value > -INF:
			info["min"] = e.min_value
		if e.max_value < INF:
			info["max"] = e.max_value
		result[key] = info
	return result
#endregion


func _coerce(key: String, e: Entry, value) -> Variant:
	match e.type:
		"enum":
			if value is String and e.enum_dict.has(value.to_upper()):
				return e.enum_dict[value.to_upper()]
			if value is int and value in e.enum_dict.values():
				return value
		"bool":
			if value is bool:
				return value
		"int", "float":
			if value is int or value is float:
				var n := clampf(float(value), e.min_value, e.max_value)
				return int(n) if e.type == "int" else n
		"color":
			if value is Color:
				return value
			if (value is String or value is StringName) and Color.html_is_valid(value):
				return Color.html(value)
	_DCKitNS.error("DCUIConfig.set('%s')" % key, "invalid %s value: %s" % [e.type, str(value)])
	return null


func _parse_enum_hint(hint: String) -> Dictionary:
	var dict := { }
	var idx := 0
	for part in hint.split(","):
		var kv := part.split(":")
		var val := int(kv[1]) if kv.size() > 1 else idx
		dict[kv[0].strip_edges().to_upper()] = val
		idx = val + 1
	return dict
