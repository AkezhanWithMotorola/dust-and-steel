extends Node
## Settings (ConfigFile) and the bot's memory (JSON) in user:// — IndexedDB on the Web.

const CFG_PATH := "user://settings.cfg"
const MEM_PATH := "user://bot_memory.json"

var _cfg = ConfigFile.new()

func _ready() -> void:
	_cfg.load(CFG_PATH)

func get_value(key: String, def = null):
	return _cfg.get_value("game", key, def) if _cfg.has_section_key("game", key) else def

func set_value(key: String, v) -> void:
	_cfg.set_value("game", key, v)
	_cfg.save(CFG_PATH)

func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}

func save_json(path: String, d: Dictionary) -> void:
	var f = FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
