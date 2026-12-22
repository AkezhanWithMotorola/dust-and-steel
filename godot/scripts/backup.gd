extends RefCounted
## A copy of the player's progress outside the app, so it survives reinstalling the game.
##
## Android updates an app in place only when the new APK is signed with the same key. When the key changes
## (builds made with another key, the temporary key replaced by a permanent one) the old game has to be
## uninstalled first, and uninstalling deletes user://. Before that the updater copies user:// (settings, Bunty,
## fighters, the bot's memories, received arenas) to Documents/DustAndSteel/save, and the newly installed game
## restores it on its first start, once it may read the shared storage (access to all files).

const Maps := preload("res://scripts/maps.gd")
const MEMORY_LIMIT := 4 * 1024 * 1024
const PROGRESS := {"settings.cfg": 256 * 1024, "bot_memory.json": MEMORY_LIMIT,
	"bot_memory_easy.json": MEMORY_LIMIT, "bot_memory_medium.json": MEMORY_LIMIT}
const MARK := "backup.json"

static var root_override := ""   # tests: a folder instead of Documents

static func dir() -> String:
	if root_override != "":
		return root_override.path_join("save")
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs == "":
		return ""
	return docs.path_join("DustAndSteel").path_join("save")

## True when the game may write and read the backup folder.
static func can_access() -> bool:
	if root_override != "":
		return true
	if not OS.has_feature("android"):
		return dir() != ""
	return "android.permission.MANAGE_EXTERNAL_STORAGE" in OS.get_granted_permissions()

static func exists() -> bool:
	return can_access() and FileAccess.file_exists(dir().path_join(MARK))

## user:// -> the backup folder. Returns the number of files copied (-1 when it cannot write there).
static func backup(version: String) -> int:
	if not can_access():
		return -1
	var to := dir()
	if DirAccess.make_dir_recursive_absolute(to) != OK and not DirAccess.dir_exists_absolute(to):
		return -1
	var n := _copy_progress("user://", to)
	if n < 0:
		return -1
	var mark := JSON.stringify({version=version, files=n, time=Time.get_datetime_string_from_system(true)})
	return n if _store(to, MARK, mark.to_utf8_buffer()) else -1

## The backup folder -> user://. Returns the number of files restored (-1 when there is no backup).
static func restore() -> int:
	if not exists():
		return -1
	return _copy_progress(dir(), "user://")

static func info() -> Dictionary:
	if not exists():
		return {}
	var f := FileAccess.open(dir().path_join(MARK), FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f and f.get_length() <= 4096 else null
	return d if d is Dictionary else {}

## Replace each save only after the new file is complete.
static func _store(folder: String, name: String, data: PackedByteArray) -> bool:
	var dst := DirAccess.open(folder)
	if not dst or dst.is_link(name) or dst.is_link(name + ".part"): return false
	var file := FileAccess.open(folder.path_join(name + ".part"), FileAccess.WRITE)
	if not file: return false
	var ok := file.store_buffer(data)
	file.close()
	if ok and dst.rename(name + ".part", name) == OK: return true
	dst.remove(name + ".part")
	return false

## Settings written by this game are simple values, a list of fighter IDs
## and a mood dictionary. Read shared copies as data, then write a fresh
## ConfigFile so no other Godot value types enter the local settings.
static func _settings(data: PackedByteArray) -> PackedByteArray:
	var lines := data.get_string_from_utf8().strip_edges().split("\n")
	if lines.is_empty() or lines[0].strip_edges() != "[game]": return PackedByteArray()
	var cfg := ConfigFile.new()
	var i := 1
	while i < lines.size():
		var line := lines[i].strip_edges()
		i += 1
		if line.is_empty(): continue
		if line.begins_with("["): break
		var pair := line.split("=", true, 1)
		if pair.size() != 2: continue
		var key := pair[0].strip_edges()
		var raw := pair[1].strip_edges()
		if key == "mood" and raw == "{":
			while i < lines.size():
				var part := lines[i].strip_edges()
				i += 1
				raw += part
				if part == "}": break
		var v = JSON.parse_string(raw)
		match key:
			"lang", "nick", "tod", "map", "foe", "net_link", "perm_ver":
				if v is String and v.length() <= 128: cfg.set_value("game", key, v)
			"haptics", "haptic_ai", "noblock", "space3d":
				if v is bool: cfg.set_value("game", key, v)
			"bunty", "diff":
				if v is float and is_finite(v) and v >= 0 and v <= 9007199254740991 and v == floor(v):
					cfg.set_value("game", key, int(v))
			"owned":
				if v is Array and v.all(func(id): return id is float and id >= 0 and id <= 65535 and id == floor(id)):
					cfg.set_value("game", key, v.map(func(id): return int(id)))
			"mood":
				if not v is Dictionary: continue
				var mood := {}
				for id in v:
					if v[id] is float and is_finite(v[id]): mood[id] = int(clampf(v[id], -3, 3))
				cfg.set_value("game", key, mood)
	return cfg.encode_to_text().to_utf8_buffer()

## The shared folder can contain unrelated files. Only transfer the game's
## settings, bot memories and validated arena files, never whole subtrees.
static func _copy_progress(from: String, to: String) -> int:
	var src := DirAccess.open(from)
	var dst := DirAccess.open(to)
	if not src or not dst: return -1
	var n := 0
	for name in PROGRESS:
		if not src.file_exists(name) or src.is_link(name): continue
		var file := FileAccess.open(from.path_join(name), FileAccess.READ)
		if not file: return -1
		var size := file.get_length()
		if size == 0 or size > PROGRESS[name]:
			if from == "user://": return -1
			continue
		var data := file.get_buffer(size)
		if data.size() != size: return -1
		if to == "user://" and name == "settings.cfg":
			data = _settings(data)
			if data.is_empty(): return -1
		if not _store(to, name, data): return -1
		n += 1
	if not src.dir_exists("maps") or src.is_link("maps"): return n
	if dst.is_link("maps"): return -1
	var arenas := DirAccess.open(from.path_join("maps"))
	if not arenas: return -1
	var count := 0
	for name in arenas.get_files():
		if count >= Maps.USER_LIMIT: break
		if not name.ends_with(".xml") or arenas.is_link(name): continue
		var file := FileAccess.open(from.path_join("maps").path_join(name), FileAccess.READ)
		if not file or file.get_length() > Maps.MAX_BYTES: continue
		var data := file.get_buffer(file.get_length())
		var arena := Maps.parse(data.get_string_from_utf8())
		if arena.is_empty() or name != arena.id + ".xml": continue
		if not dst.dir_exists("maps") and dst.make_dir("maps") != OK: return -1
		if not _store(to.path_join("maps"), name, data): return -1
		count += 1
	return n + count

## Copies a file to the public Download folder (so the downloaded update survives uninstalling the game).
static func to_downloads(path: String) -> String:
	if not can_access():
		return ""
	var dl := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS) if root_override == "" else root_override.path_join("Download")
	if dl == "":
		return ""
	DirAccess.make_dir_recursive_absolute(dl)
	var to := dl.path_join(path.get_file())
	return to if DirAccess.copy_absolute(path, to) == OK else ""
