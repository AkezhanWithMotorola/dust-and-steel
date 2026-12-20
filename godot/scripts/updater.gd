extends Node
## Updates from GitHub Releases (autoload `Updater`).
##
## - Looks for a newer release of AkezhanWithMotorola/dust-and-steel with a `dust-and-steel-X.Y.Z.apk` asset, at
##   start-up and then every 20 minutes. Its notes give the changelog (Added / Fixed / Coming next sections).
## - Downloads the APK in the background (HTTPRequest straight to a file), then checks it before anything is
##   installed: the size GitHub reports, the ZIP header of an APK, and its SHA-256 against the digest GitHub
##   publishes for the asset. Then it reads the APK's signing certificate (scripts/apk_sign.gd): Android installs
##   an update only over a game signed with the same key. If the keys differ (state "conflict") the installer
##   would just say "App not installed", so instead the progress is copied to Documents/DustAndSteel
##   (scripts/backup.gd), the APK to Download, and the player is told to uninstall and install it: the new game
##   restores the progress on its first start.
## - Checks the installed game too: the SHA-256 of the installed APK against the digest of the official release
##   of this version (ok / differs / unknown).
## - Asks for the permission to install packages (and, as requested, for access to all files) at start-up.
## Android only installs; on other platforms "Download" opens the release page.

signal changed

const REPO := "AkezhanWithMotorola/dust-and-steel"
const RECHECK := 1200.0
const P_INSTALL := "android.permission.REQUEST_INSTALL_PACKAGES"
const P_FILES := "android.permission.MANAGE_EXTERNAL_STORAGE"

var api := "https://api.github.com/repos/%s/releases?per_page=15" % REPO
var enabled := true            # off in headless runs (tests turn it on themselves)
var state := "idle"            # idle, checking, none, available, downloading, verifying, ready, conflict, failed
var info := {}                 # version, tag, file, url, size, digest, page, notes {added, fixed, next}
var error := ""
var integrity := "unknown"     # checking, ok, differs, unknown
var official_digest := ""      # digest of the release of the version that is running
var dismissed := ""            # version the player put off with "Later"
var dl_path := ""
var checked_once := false
var allow_download := OS.has_feature("android")   # only Android installs an APK (tests switch this on)
var dry_install := false       # tests: note the install instead of opening the installer
var install_requested := false
var _http_check: HTTPRequest
var _http_dl: HTTPRequest
var _t := 0.0
var _task := -1
var _task_ok := false
var _want_install := false
var _perm_queue: Array = []
var _from_cache := false
var new_cert := ""             # signing certificate (SHA-256) of the downloaded APK
var my_cert_override := ""     # tests: the installed game's certificate
var backup_files := -2         # conflict: files copied to Documents/DustAndSteel (-1 no access, -2 not yet)
var apk_copy := ""             # conflict: the APK copied to Download
var _my_cert := "?"
var reload_after_restore := true   # tests: keep the running scene
const ApkSignS := preload("res://scripts/apk_sign.gd")
const Backup := preload("res://scripts/backup.gd")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = DisplayServer.get_name() != "headless"
	_http_check = HTTPRequest.new()
	_http_check.timeout = 10.0
	_http_check.request_completed.connect(_on_checked)
	add_child(_http_check)
	_http_dl = HTTPRequest.new()
	_http_dl.timeout = 0.0
	_http_dl.download_chunk_size = 262144
	_http_dl.request_completed.connect(_on_downloaded)
	add_child(_http_dl)
	get_tree().on_request_permissions_result.connect(_on_permission)

func _process(dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_verified(_task_ok)
	if not enabled:
		return
	_t += dt
	if _t >= RECHECK and state in ["none", "failed", "idle"]:
		check()

func _notification(what: int) -> void:
	# back from the system's settings screen: carry on with what was waiting for a permission
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if not _perm_queue.is_empty():
			_ask_next()
		elif _want_install and can_install():
			install()
		elif state == "conflict" and backup_files < 0:
			prepare_reinstall()
		try_restore()

# ---------------------------------------------------------------- versions and notes
static func parse_version(s: String) -> Array:
	var out := []
	for p in s.trim_prefix("v").split("-")[0].split("."):
		out.append(int(p) if p.is_valid_int() else 0)
	while out.size() < 3: out.append(0)
	return out

## True when version a is newer than b ("1.19.0" > "1.18.2").
static func newer(a: String, b: String) -> bool:
	var x := parse_version(a)
	var y := parse_version(b)
	for i in 3:
		if x[i] != y[i]: return x[i] > y[i]
	return false

## Release notes (markdown) → {added, fixed, next}: lists under headings such as "Добавлено / Added",
## "Исправлено / Fixed", "Будет / Coming next". Lines outside any heading count as added.
static func parse_notes(body: String) -> Dictionary:
	var out := {added=[], fixed=[], next=[]}
	var cur := "added"
	for line in body.replace("\r", "").split("\n"):
		var l := line.strip_edges()
		if l.begins_with("#"):
			var h := l.lstrip("# ").to_lower()
			if "исправ" in h or "fix" in h: cur = "fixed"
			elif "будет" in h or "скоро" in h or "план" in h or "coming" in h or "next" in h or "soon" in h: cur = "next"
			elif "добав" in h or "нов" in h or "add" in h or "new" in h: cur = "added"
		elif l.begins_with("- ") or l.begins_with("* "):
			out[cur].append(_plain(l.substr(2)))
	return out

static func _plain(s: String) -> String:
	var re := RegEx.create_from_string("\\[([^\\]]+)\\]\\([^)]*\\)")
	s = re.sub(s, "$1", true)
	return s.replace("**", "").replace("__", "").replace("`", "").strip_edges()

static func _apk_asset(rel: Dictionary) -> Dictionary:
	for a in rel.get("assets", []):
		if a is Dictionary and str(a.get("name", "")).begins_with("dust-and-steel-") and str(a.get("name", "")).ends_with(".apk"):
			return a
	return {}

## Picks the newest published release with an APK from the API's list. Also returns the digest of the release
## of `current` (for the integrity check of the installed game).
static func pick_release(list: Array, current: String) -> Dictionary:
	var best := {}
	var cur_digest := ""
	for rel in list:
		if not rel is Dictionary or rel.get("draft", false) or rel.get("prerelease", false):
			continue
		var a := _apk_asset(rel)
		if a.is_empty(): continue
		var v := str(rel.get("tag_name", "")).trim_prefix("v")
		if v == current: cur_digest = str(a.get("digest", ""))
		if newer(v, current) and (best.is_empty() or newer(v, best.version)):
			best = {version=v, tag=rel.tag_name, file=a.name, url=a.get("browser_download_url", ""), size=int(a.get("size", 0)),
				digest=str(a.get("digest", "")), page=rel.get("html_url", ""), notes=parse_notes(str(rel.get("body", "")))}
	return {release=best, current_digest=cur_digest}

# ---------------------------------------------------------------- check
func check() -> void:
	if state in ["checking", "downloading", "verifying", "ready"]:
		return
	_t = 0.0
	state = "checking"
	changed.emit()
	var err := _http_check.request(api, ["Accept: application/vnd.github+json", "User-Agent: DustAndSteel-game"])
	if err != OK:
		_fail("request %d" % err)

func _on_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	checked_once = true
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("check: result %d, HTTP %d" % [result, code])
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Array:
		_fail("check: bad reply")
		return
	var r := pick_release(data, Net.GAME_VER)
	official_digest = r.current_digest
	if r.release.is_empty():
		state = "none"
		changed.emit()
		return
	info = r.release
	dl_path = "user://update/" + info.file
	state = "available"
	# a copy downloaded earlier that is still whole is used as it is
	if FileAccess.file_exists(dl_path):
		_from_cache = true
		_start_verify(dl_path)
	changed.emit()

func _fail(e: String) -> void:
	error = e
	state = "failed"
	push_warning("Updater: " + e)
	changed.emit()

# ---------------------------------------------------------------- download
func can_download_here() -> bool:
	return allow_download

func download() -> void:
	if info.is_empty() or state in ["downloading", "verifying", "ready", "checking"]:
		return
	if not can_download_here():
		OS.shell_open(info.page)   # desktop and web: the release page
		return
	DirAccess.make_dir_recursive_absolute("user://update")
	# older downloads are no longer needed
	for f in DirAccess.get_files_at("user://update"):
		if "user://update/" + f != dl_path and "user://update/" + f != dl_path + ".part":
			DirAccess.remove_absolute("user://update/" + f)
	_http_dl.download_file = dl_path + ".part"
	var err := _http_dl.request(info.url, ["User-Agent: DustAndSteel-game"])
	if err != OK:
		_fail("download %d" % err)
		return
	state = "downloading"
	changed.emit()

func progress() -> float:
	if state == "downloading":
		var total: int = info.get("size", 0)
		if total <= 0: total = _http_dl.get_body_size()
		return clampf(float(_http_dl.get_downloaded_bytes()) / float(maxi(1, total)), 0.0, 1.0)
	return 1.0 if state in ["verifying", "ready"] else 0.0

func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(dl_path + ".part")
		_fail("download: result %d, HTTP %d" % [result, code])
		return
	DirAccess.remove_absolute(dl_path)
	DirAccess.rename_absolute(dl_path + ".part", dl_path)
	_start_verify(dl_path)

# ---------------------------------------------------------------- integrity
## The checks a downloaded APK must pass before it is installed.
static func verify_file(path: String, size: int, digest: String) -> bool:
	if not FileAccess.file_exists(path) or digest == "" or not digest.begins_with("sha256:"):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return false
	var len := f.get_length()
	var head := f.get_buffer(4)
	f.close()
	if size > 0 and len != size: return false
	if head != PackedByteArray([0x50, 0x4B, 0x03, 0x04]): return false   # an APK is a ZIP archive
	return FileAccess.get_sha256(path) == digest.trim_prefix("sha256:").to_lower()

func _start_verify(path: String) -> void:
	state = "verifying"
	changed.emit()
	var size: int = info.get("size", 0)
	var digest: String = info.get("digest", "")
	_task = WorkerThreadPool.add_task(func(): _task_ok = verify_file(path, size, digest))

func _verified(ok: bool) -> void:
	if ok:
		new_cert = ApkSignS.cert_sha256(dl_path)
		var mine := installed_cert()
		if mine != "" and new_cert != "" and mine != new_cert:
			# Android refuses an update signed with another key: get the progress and the file out first
			state = "conflict"
			error = "sign"
			prepare_reinstall()
		else:
			state = "ready"
	else:
		# a broken or tampered file is never installed: it is deleted
		DirAccess.remove_absolute(dl_path)
		if _from_cache:
			state = "available"   # an old copy that no longer checks out: just download again
		else:
			error = "integrity"
			state = "failed"
	_from_cache = false
	changed.emit()

## Signing certificate of the installed game ("" when unknown: not Android, or unreadable).
func installed_cert() -> String:
	if my_cert_override != "":
		return my_cert_override
	if _my_cert == "?":
		var apk := installed_apk()
		_my_cert = ApkSignS.cert_sha256(apk) if apk != "" else ""
	return _my_cert

## Conflict: progress to Documents/DustAndSteel, the update to Download. Without access to all files it asks
## for it and tries again when the player is back.
func prepare_reinstall() -> void:
	backup_files = Backup.backup(Net.GAME_VER)
	if backup_files >= 0:
		apk_copy = Backup.to_downloads(ProjectSettings.globalize_path(dl_path))
	elif OS.has_feature("android") and not P_FILES in OS.get_granted_permissions():
		OS.request_permission(P_FILES)
	changed.emit()

## A new install with a backup from the reinstall: bring the progress back (once). Called at start-up and
## whenever the player comes back from the permission screen. Returns the number of files restored.
var restored := -1
func try_restore() -> int:
	if restored >= 0 or not Save.fresh or not Backup.exists():
		return -1
	restored = Backup.restore()
	if restored < 0:
		return -1
	Save.reload()
	var lg: String = Save.get_value("lang", "")
	if lg != "": Lang.lang = lg
	Haptics.enabled = bool(Save.get_value("haptics", true))
	Haptics.ai_on = bool(Save.get_value("haptic_ai", true))
	changed.emit()
	# the game was already built from the empty settings: build it again from the restored ones
	var cur := get_tree().current_scene
	if reload_after_restore and cur != null and cur.scene_file_path != "" and not cur.scene_file_path.ends_with("boot.tscn"):
		get_tree().reload_current_scene()
	return restored

## Path of the installed APK (Android), or "".
func installed_apk() -> String:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return ""
	var rt = Engine.get_singleton("AndroidRuntime")
	var ctx = rt.call("getApplicationContext")
	if ctx == null: return ""
	var p = ctx.call("getPackageCodePath")
	return str(p) if p != null else ""

## The installed game against the official release of this version: "ok", "differs" or "unknown".
var _int_task := -1
var _int_hash := ""
func check_integrity() -> void:
	var apk := installed_apk()
	if apk == "" or not FileAccess.file_exists(apk):
		integrity = "unknown"
		return
	integrity = "checking"
	_int_task = WorkerThreadPool.add_task(func(): _int_hash = FileAccess.get_sha256(apk))

## Call each frame while waiting; returns true once the integrity result is known.
func integrity_step() -> bool:
	if integrity != "checking":
		return true
	if _int_task >= 0 and WorkerThreadPool.is_task_completed(_int_task):
		WorkerThreadPool.wait_for_task_completion(_int_task)
		_int_task = -1
	if _int_task >= 0 or not checked_once:
		return false
	if official_digest == "":
		integrity = "unknown"
	else:
		integrity = "ok" if "sha256:" + _int_hash == official_digest.to_lower() else "differs"
	changed.emit()
	return true

# ---------------------------------------------------------------- permissions and install
func can_install() -> bool:
	return not OS.has_feature("android") or P_INSTALL in OS.get_granted_permissions()

## At start-up: the permission to install updates, then access to all files.
func ask_permissions() -> void:
	if not OS.has_feature("android"):
		return
	_perm_queue = []
	for p in [P_INSTALL, P_FILES]:
		if not p in OS.get_granted_permissions(): _perm_queue.append(p)
	_ask_next()

func _ask_next() -> void:
	while not _perm_queue.is_empty():
		var p: String = _perm_queue.pop_front()
		if p in OS.get_granted_permissions(): continue
		OS.request_permission(p)   # opens the system screen for it; the rest waits until the player is back
		return

func _on_permission(p: String, granted: bool) -> void:
	if p == P_INSTALL and granted and _want_install:
		install()

## Hands the verified APK to Android's installer (asks for the install permission first if needed).
func install() -> void:
	if state != "ready":
		return
	if dry_install:
		install_requested = true
		return
	if not OS.has_feature("android"):
		OS.shell_open(info.get("page", ""))
		return
	if not can_install():
		_want_install = true
		OS.request_permission(P_INSTALL)
		return
	_want_install = false
	OS.shell_open(ProjectSettings.globalize_path(dl_path))

func later() -> void:
	dismissed = info.get("version", "")
	changed.emit()
