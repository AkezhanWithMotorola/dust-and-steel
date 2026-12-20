extends RefCounted
## A copy of the player's progress outside the app, so it survives reinstalling the game.
##
## Android updates an app in place only when the new APK is signed with the same key. When the key changes
## (builds made with another key, the temporary key replaced by a permanent one) the old game has to be
## uninstalled first, and uninstalling deletes user://. Before that the updater copies user:// (settings, Bunty,
## fighters, the bot's memories, received arenas) to Documents/DustAndSteel/save, and the newly installed game
## restores it on its first start, once it may read the shared storage (access to all files).

const SKIP_DIRS := ["update", "logs", "shader_cache", "vulkan", ".godot"]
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
	var n := _copy_tree("user://", to, true)
	if n < 0:
		return -1
	var f := FileAccess.open(to.path_join(MARK), FileAccess.WRITE)
	if f == null:
		return -1
	f.store_string(JSON.stringify({version=version, files=n, time=Time.get_datetime_string_from_system(true)}))
	return n

## The backup folder -> user://. Returns the number of files restored (-1 when there is no backup).
static func restore() -> int:
	if not exists():
		return -1
	return _copy_tree(dir(), "user://", true)

static func info() -> Dictionary:
	if not exists():
		return {}
	var f := FileAccess.open(dir().path_join(MARK), FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f else null
	return d if d is Dictionary else {}

static func _copy_tree(from: String, to: String, top: bool) -> int:
	var n := 0
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(from):
		if top and f == MARK:
			continue
		var data := FileAccess.get_file_as_bytes(from.path_join(f))
		var w := FileAccess.open(to.path_join(f), FileAccess.WRITE)
		if w == null:
			return -1
		w.store_buffer(data)
		w.close()
		n += 1
	for d in DirAccess.get_directories_at(from):
		if top and d in SKIP_DIRS:
			continue
		var g := ProjectSettings.globalize_path(from.path_join(d))
		if g == ProjectSettings.globalize_path(to) or ProjectSettings.globalize_path(to).begins_with(g + "/"):
			continue   # never copy the backup into itself
		var k := _copy_tree(from.path_join(d), to.path_join(d), false)
		if k < 0:
			return -1
		n += k
	return n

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
