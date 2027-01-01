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
const RELEASES := "https://github.com/" + REPO + "/releases"
const MAX_APK := 192 * 1024 * 1024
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
var _confirm_install := false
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
	# a store updates its own copies: that build neither downloads APKs nor asks for the permissions this needs
	enabled = DisplayServer.get_name() != "headless" and not OS.has_feature("store")
	_http_check = HTTPRequest.new()
	_http_check.timeout = 10.0
	_http_check.body_size_limit = 2 * 1024 * 1024
	_http_check.max_redirects = 0
	_http_check.request_completed.connect(_on_checked)
	add_child(_http_check)
	_http_dl = HTTPRequest.new()
	_http_dl.timeout = 300.0
	_http_dl.accept_gzip = false
	_http_dl.max_redirects = 3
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

static func _digest_ok(value: String) -> bool:
	if value.length() != 71 or not value.begins_with("sha256:"): return false
	for c in value.substr(7).to_lower():
		if not c in "0123456789abcdef": return false
	return true

static func _version_ok(v: String) -> bool:
	var parts := v.split(".")
	if parts.size() != 3: return false
	for part in parts:
		if part.is_empty() or part.length() > 4: return false
		for c in part:
			if not c in "0123456789": return false
	return true

## Derive the local file name and both web addresses from the game repository and
## the version. Only the matching asset can supply its byte count and digest.
static func _apk_asset(rel: Dictionary, version: String) -> Dictionary:
	if not rel.get("assets") is Array: return {}
	var filename := "dust-and-steel-%s.apk" % version
	for a in rel.assets:
		if not a is Dictionary or not a.get("name") is String or a.name != filename: continue
		if not a.get("digest") is String or not _digest_ok(a.digest): continue
		var size = a.get("size")
		if not (size is float or size is int) or not is_finite(float(size)): continue
		if size < 4 or size > MAX_APK or size != floor(size): continue
		return {file=filename, size=int(size), digest=a.digest.to_lower(),
			url=RELEASES + "/download/v" + version + "/" + filename}
	return {}

static func pick_release(list: Array, current: String) -> Dictionary:
	var best := {}
	var cur_digest := ""
	for rel in list.slice(0, 15):
		if not rel is Dictionary or rel.get("draft", false) or rel.get("prerelease", false): continue
		var tag = rel.get("tag_name")
		if not tag is String or not tag.begins_with("v"): continue
		var v: String = tag.substr(1)
		if not _version_ok(v): continue
		var a := _apk_asset(rel, v)
		if a.is_empty(): continue
		if v == current: cur_digest = a.digest
		if newer(v, current) and (best.is_empty() or newer(v, best.version)):
			best = a
			var body = rel.get("body")
			best.merge({version=v, tag=tag, page=RELEASES + "/tag/" + tag,
				notes=parse_notes(body.left(16384) if body is String else "")})
	return {release=best, current_digest=cur_digest}

# ---------------------------------------------------------------- check
func check() -> void:
	if state in ["checking", "downloading", "verifying", "ready"]:
		return
	_t = 0.0
	info = {}
	error = ""
	official_digest = ""
	_from_cache = false
	_want_install = false
	_confirm_install = false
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
	if info.is_empty() or state != "available":
		return
	if not can_download_here():
		OS.shell_open(info.page)   # desktop and web: the release page
		return
	DirAccess.make_dir_recursive_absolute("user://update")
	# older downloads are no longer needed
	for f in DirAccess.get_files_at("user://update"):
		if "user://update/" + f != dl_path and "user://update/" + f != dl_path + ".part":
			DirAccess.remove_absolute("user://update/" + f)
	_http_dl.body_size_limit = info.size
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
	if DirAccess.rename_absolute(dl_path + ".part", dl_path) != OK:
		DirAccess.remove_absolute(dl_path + ".part")
		_fail("download: storage")
		return
	_start_verify(dl_path)

# ---------------------------------------------------------------- integrity
## The checks a downloaded APK must pass before it is installed.
static func verify_file(path: String, size: int, digest: String) -> bool:
	if not FileAccess.file_exists(path) or size < 4 or size > MAX_APK or not _digest_ok(digest):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return false
	var len := f.get_length()
	var head := f.get_buffer(4)
	f.close()
	if len != size: return false
	if head != PackedByteArray([0x50, 0x4B, 0x03, 0x04]): return false   # an APK is a ZIP archive
	return FileAccess.get_sha256(path) == digest.trim_prefix("sha256:").to_lower()

func _start_verify(path: String) -> void:
	state = "verifying"
	changed.emit()
	var size: int = info.get("size", 0)
	var digest: String = info.get("digest", "")
	_task = WorkerThreadPool.add_task(func(): _task_ok = verify_file(path, size, digest))

func _verified(ok: bool) -> void:
	var confirmed := _confirm_install
	_confirm_install = false
	var mine := ""
	if ok:
		new_cert = ApkSignS.cert_sha256(dl_path)
		mine = installed_cert()
		# A production Android package must have a readable v2/v3 signer.
		# The platform installer is responsible for cryptographic signature verification.
		if OS.has_feature("android") and (mine.is_empty() or new_cert.is_empty()): ok = false
	if ok:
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
	if confirmed and state == "ready":
		if dry_install:
			install_requested = true
		elif OS.has_feature("android") and can_install():
			if OS.shell_open(ProjectSettings.globalize_path(dl_path)) != OK: _fail("installer")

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
	if not dry_install and not OS.has_feature("android"):
		OS.shell_open(info.get("page", ""))
		return
	if not can_install():
		_want_install = true
		OS.request_permission(P_INSTALL)
		return
	_want_install = false
	# Permission prompts or a delayed tap can leave time between verification and use.
	_confirm_install = true
	_start_verify(dl_path)

func later() -> void:
	dismissed = info.get("version", "")
	changed.emit()
