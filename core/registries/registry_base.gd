# registry_base.gd
# Shared plumbing of CommandRegistry and TypeRegistry: a name → definition map with aliases, optional
# owners, a cached sorted list and ranked prefix search. A subclass says how names are keyed and
# validated (the hooks below) and adds its own API on top.
#
# Definitions only need a `name`. Everything is stored under `_key(name)`; aliases map to that key.
extends RefCounted

const MEMO_LIMIT := 64

var _defs: Dictionary = { } # key → definition
var _aliases: Dictionary = { } # alias key → key
var _owners: Dictionary = { } # owner id → Array[String] of keys
var _segments: Dictionary = { } # key / alias key → PackedStringArray of its dot segments
var _sorted: Array = [] # definitions by name, rebuilt only after a change
var _sorted_keys := PackedStringArray()
var _names := PackedStringArray()
var _fresh := false
var _alias_keys: Array = [] # sorted; emptied whenever an alias changes
var _closest_memo: Dictionary = { } # word → suggestion, dropped whenever the names change


#region Hooks
## How a name is stored (TypeRegistry is case-insensitive).
func _key(name: String) -> String:
	return name


## Why `name` (or an alias of a definition) is not acceptable, "" when it is.
func _name_error(_name: String, _is_alias: bool) -> String:
	return ""


## What a clash message calls an existing definition.
func _describe(def) -> String:
	return "'%s'" % def.name


## Called after a definition and its aliases left the maps.
func _removed(_def) -> void:
	pass
#endregion


#region Reading
## Primary names first, then aliases.
func has(name: String) -> bool:
	return _resolve(name) != ""


func get_definition(name: String):
	return _defs.get(_resolve(name))


## All definitions sorted by name; an alias never adds a second entry.
func get_all() -> Array:
	_refresh()
	return _sorted.duplicate()


## Primary names, sorted. Cached: free to call on every keystroke.
func get_names() -> PackedStringArray:
	_refresh()
	return _names


## Ranked prefix search over primary names. A dotted name like "var.set" has segments [var, set]:
##   rank 0 the whole name, 1 a prefix of the name, 2 a prefix of the first segment, 3 of any other.
## Alphabetical within a rank; an empty query returns everything.
func get_matching(query: String, limit := -1) -> Array:
	_refresh()
	if query.is_empty():
		return _sorted.duplicate() if limit < 0 else _sorted.slice(0, limit)
	var q := _key(query)
	var buckets: Array = [[], [], [], []]
	for i in _sorted.size():
		var rank := _rank(_sorted_keys[i], q)
		if rank >= 0:
			buckets[rank].append(_sorted[i])
	var out: Array = []
	for bucket in buckets:
		out.append_array(bucket)
	return out if limit < 0 else out.slice(0, limit)


## Definitions whose key starts with `prefix`, in name order. Stops at `limit`.
func get_prefixed(prefix: String, limit: int) -> Array:
	_refresh()
	var p := _key(prefix)
	var out: Array = []
	for i in _sorted.size():
		if _sorted_keys[i].begins_with(p):
			out.append(_sorted[i])
			if out.size() >= limit:
				break
	return out


## The same over aliases: [{ alias, def }].
func get_alias_matches(query: String, limit := -1) -> Array:
	var q := _key(query)
	if _alias_keys.is_empty():
		_alias_keys = _aliases.keys()
		_alias_keys.sort()
	var buckets: Array = [[], [], [], []]
	for alias in _alias_keys:
		var rank := _rank(alias, q) if not q.is_empty() else 1
		if rank >= 0:
			buckets[rank].append(alias)
	var out: Array = []
	for bucket in buckets:
		for alias in bucket:
			if limit >= 0 and out.size() >= limit:
				return out
			out.append({ "alias": alias, "def": _defs[_aliases[alias]] })
	return out
#endregion


## The candidate nearest to `word` by edit distance, "" when none is within about a third of its length.
static func closest(word: String, candidates) -> String:
	var best := ""
	var best_d := maxi(2, floori(word.length() / 3.0)) + 1
	for c in candidates:
		var s := str(c)
		if s == word or absi(s.length() - word.length()) >= best_d:
			continue
		var d := _distance(word, s, best_d)
		if d < best_d:
			best_d = d
			best = s
	return best


# Edit distance, giving up as soon as it cannot beat `limit` (returns `limit`).
static func _distance(a: String, b: String, limit: int) -> int:
	var row := PackedInt32Array()
	row.resize(b.length() + 1)
	for j in row.size():
		row[j] = j
	for i in a.length():
		var diag := row[0]
		row[0] = i + 1
		var low := row[0]
		var ca := a.unicode_at(i)
		for j in b.length():
			var up := row[j + 1]
			row[j + 1] = mini(mini(row[j] + 1, up + 1), diag + (0 if ca == b.unicode_at(j) else 1))
			diag = up
			low = mini(low, row[j + 1])
		if low >= limit:
			return limit
	return row[b.length()]


## The primary name nearest to `word` ("" when none is near enough). Remembered per word: the same
## unknown word is checked on every keystroke while the rest of the line changes.
func get_closest(word: String) -> String:
	_refresh()
	if not _closest_memo.has(word):
		if _closest_memo.size() >= MEMO_LIMIT:
			_closest_memo.clear()
		_closest_memo[word] = closest(word, _names)
	return _closest_memo[word]


#region Writing
## Removes everything `owner_id` registered.
func unregister_owner(owner_id: String) -> void:
	if not _owners.has(owner_id):
		return
	for key in _owners[owner_id].duplicate():
		_remove(key)
	_owners.erase(owner_id)


## Logs and returns true when `name` cannot be registered. An invalid name is a bug in the caller (error);
## a name that something else already owns is an expected condition (warning).
func _reject_new(where: String, name: String) -> bool:
	var bad := _name_error(name, false)
	if not bad.is_empty():
		_DCKitNS.error(where, bad)
		return true
	var taken := _taken_by(_key(name))
	if not taken.is_empty():
		_DCKitNS.warn(where, "clashes with %s." % taken)
		return true
	return false


## Same for an alias of the definition stored under `key`: an invalid alias is an error; the name itself or
## a clash with something else is a warning.
func _reject_alias(where: String, key: String, alias: String) -> bool:
	var bad := _name_error(alias, true)
	if not bad.is_empty():
		_DCKitNS.error(where, "alias '%s': %s" % [alias, bad])
		return true
	var akey := _key(alias)
	if akey == key:
		_DCKitNS.warn(where, "alias '%s' is the name itself." % alias)
		return true
	var taken := _taken_by(akey)
	if not taken.is_empty():
		_DCKitNS.warn(where, "alias '%s' clashes with %s." % [alias, taken])
		return true
	return false


## Describes whatever already owns this key, "" when it is free.
func _taken_by(key: String) -> String:
	if _defs.has(key):
		return _describe(_defs[key])
	if _aliases.has(key):
		return "alias '%s' of %s" % [key, _describe(_defs[_aliases[key]])]
	return ""


## Stores a definition that already passed _reject_new.
func _insert(def, owner: String = "") -> void:
	var key := _key(def.name)
	_defs[key] = def
	_segments[key] = key.split(".")
	if not owner.is_empty():
		if not _owners.has(owner):
			_owners[owner] = []
		_owners[owner].append(key)
	_fresh = false


func _link_alias(key: String, alias: String) -> void:
	var akey := _key(alias)
	_aliases[akey] = key
	_alias_keys.clear()
	_segments[akey] = akey.split(".")


func _unlink_alias(alias: String) -> void:
	var akey := _key(alias)
	_aliases.erase(akey)
	_alias_keys.clear()
	_segments.erase(akey)


## Drops a definition, its aliases and its owner entry.
func _remove(key: String) -> void:
	var def = _defs.get(key)
	if def == null:
		return
	_defs.erase(key)
	_segments.erase(key)
	for akey in _aliases.keys():
		if _aliases[akey] == key:
			_aliases.erase(akey)
			_alias_keys.clear()
			_segments.erase(akey)
	for owner_id in _owners.keys():
		_owners[owner_id].erase(key)
		if _owners[owner_id].is_empty():
			_owners.erase(owner_id)
	_fresh = false
	_removed(def)
#endregion


#region Internals
## The key a name or alias resolves to, "" when unknown.
func _resolve(name: String) -> String:
	var key := _key(name)
	return key if _defs.has(key) else _aliases.get(key, "")


func _refresh() -> void:
	if _fresh:
		return
	_sorted = _defs.values()
	_sorted.sort_custom(
		func(a, b):
			return a.name < b.name,
	)
	_sorted_keys.resize(_sorted.size())
	_names.resize(_sorted.size())
	for i in _sorted.size():
		_names[i] = _sorted[i].name
		_sorted_keys[i] = _key(_names[i])
	_closest_memo.clear()
	_fresh = true


# The rank (0-3) of the best match, -1 for none.
func _rank(key: String, query: String) -> int:
	if key == query:
		return 0
	if key.begins_with(query):
		return 1
	var segs: PackedStringArray = _segments[key]
	if segs.size() == 1:
		return -1
	if segs[0].begins_with(query):
		return 2
	for i in range(1, segs.size()):
		if segs[i].begins_with(query):
			return 3
	return -1
#endregion
