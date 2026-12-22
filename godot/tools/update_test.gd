extends SceneTree
## Update test, against a local stand-in for GitHub's releases API (tools/update_server.py):
## versions and changelog parsing, the integrity checks of a downloaded APK, the start-up screen fetching an
## update (bar, the ball bouncing until the file is in, verification, the installer), and in the game: the
## notification card with the changelog, the background download with the small plate during a fight, a
## tampered file rejected and deleted; an update signed with another key (Android would refuse it): the progress is
## copied out, the APK to Download, the player told what to do, and a new install restores the progress.
## Run: python3 tools/update_server.py 8765 & godot --headless --fixed-fps 60 --path . -s tools/update_test.gd -- port=8765

var fails := 0
var U
var base := ""

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _initialize() -> void:
	_run()

## Waits for `cond`, at most `secs` seconds of real time (downloads run in real time, frames do not).
func until(cond: Callable, secs := 30.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < secs * 1000.0:
		await process_frame
	return cond.call()

func _reset(list: String) -> void:
	U.state = "idle"; U.info = {}; U.error = ""; U.dismissed = ""; U.install_requested = false
	U.api = base + list
	if DirAccess.dir_exists_absolute("user://update"):
		for f in DirAccess.get_files_at("user://update"): DirAccess.remove_absolute("user://update/" + f)

func _run() -> void:
	await process_frame
	var port := "8765"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="): port = a.substr(5)
	base = "http://127.0.0.1:%s" % port
	U = root.get_node("Updater")
	var C = U.get_script()
	# Only this test harness redirects the canonical GitHub address to the local fixture.
	U.changed.connect(func():
		if U.state == "available" and U.info.has("url"):
			U.info.url = base + ("/signed" if U.info.version == "1.97.0" else "/apk"))
	# ---- versions, notes, release choice
	check(C.newer("1.19.0", "1.18.0") and C.newer("v1.10.0", "1.9.5") and not C.newer("1.18.0", "1.18.0") and not C.newer("1.17.9", "1.18.0"), "version comparison")
	var n: Dictionary = C.parse_notes("## Что нового\n### Добавлено\n- A **bold** [link](http://x)\n### Исправлено\n- B\n### Будет\n- C\n- D")
	check(n.added == ["A bold link"] and n.fixed == ["B"] and n.next == ["C", "D"], "changelog sections: added / fixed / coming next (%s)" % str(n))
	var pr: Dictionary = C.pick_release([{tag_name="v9.0.0", prerelease=true, assets=[{name="dust-and-steel-9.0.0.apk"}]},
		{tag_name="v2.0.0", assets=[{name="notes.txt"}]}, {tag_name="v1.50.0", assets=[{name="dust-and-steel-1.50.0.apk", size=5, digest="sha256:" + "ab".repeat(32)}]},
		{tag_name="v1.18.0", assets=[{name="dust-and-steel-1.18.0.apk", size=5, digest="sha256:" + "cd".repeat(32)}]}], "1.18.0")
	check(pr.release.get("version", "") == "1.50.0" and pr.current_digest == "sha256:" + "cd".repeat(32), "picks the newest real release with an APK; finds the official digest of the running version")
	check(pr.release.url == C.RELEASES + "/download/v1.50.0/dust-and-steel-1.50.0.apk" and pr.release.page == C.RELEASES + "/tag/v1.50.0", "official addresses are constructed locally")
	var sample := {name="dust-and-steel-2.0.0.apk", size=1024, digest="sha256:" + "ab".repeat(32)}
	for change in [{size=0}, {size=C.MAX_APK+1}, {size=10.5}, {digest="sha256:12"}, {name="other.apk"}]:
		var changed: Dictionary = sample.merged(change, true)
		check(C.pick_release([{tag_name="v2.0.0", assets=[changed]}], "1.18.0").release.is_empty(), "reject inconsistent release metadata")
	# ---- integrity of a downloaded file
	DirAccess.make_dir_recursive_absolute("user://t")
	var f := FileAccess.open("user://t/a.apk", FileAccess.WRITE)
	f.store_buffer(PackedByteArray([0x50, 0x4B, 0x03, 0x04, 1, 2, 3]))
	f.close()
	var good := "sha256:" + FileAccess.get_sha256("user://t/a.apk")
	check(C.verify_file("user://t/a.apk", 7, good), "a whole file passes (size, APK header, SHA-256)")
	check(not C.verify_file("user://t/a.apk", 7, "sha256:" + "0".repeat(64)), "a wrong SHA-256 is refused")
	check(not C.verify_file("user://t/a.apk", 8, good), "a wrong size is refused")
	check(not C.verify_file("user://t/a.apk", 7, ""), "no checksum, no install")
	f = FileAccess.open("user://t/b.apk", FileAccess.WRITE)
	f.store_buffer(PackedByteArray([1, 2, 3, 4]))
	f.close()
	check(not C.verify_file("user://t/b.apk", 4, "sha256:" + FileAccess.get_sha256("user://t/b.apk")), "a file that is not an APK is refused")
	# ---- the start-up screen fetches the update
	U.enabled = true
	U.allow_download = true
	U.dry_install = true
	_reset("/good")
	var boot = load("res://scenes/boot.tscn").instantiate()
	root.add_child(boot)
	await until(func(): return U.state == "downloading", 30.0)
	check(U.state == "downloading" and boot.upd_mode, "start-up: a newer version (1.99.0) is found and downloaded right away")
	var wb: WeakRef = weakref(boot)
	var b0: int = boot.bounces
	var p0: float = U.progress()
	await until(func(): return U.progress() > .5, 30.0)
	check(U.progress() > p0 and boot.outro < 0, "start-up: the bar fills (%d%%), the game waits" % int(U.progress() * 100))
	# Read the animation while the boot scene still owns it. The installer
	# rechecks the file asynchronously and can finish after the scene exits.
	await until(func(): return U.state != "downloading", 30.0)
	check(is_instance_valid(boot) and boot.bounces - b0 >= 2, "start-up: the ball kept bouncing during the download")
	await until(func(): return U.state == "ready", 30.0)
	check(U.state == "ready" and U.verify_file(U.dl_path, U.info.size, U.info.digest), "start-up: the downloaded APK passed the integrity check")
	await until(func(): return U.install_requested, 30.0)
	check(U.install_requested, "start-up: the verified APK goes to the installer")
	boot = null
	await until(func(): return wb.get_ref() == null, 30.0)
	var main = root.get_node_or_null("Main")
	check(main != null, "start-up: then the game starts")
	await process_frame
	var ui = main.ui
	# ---- in the game: the card, the download, the plate during a fight
	_reset("/good")
	U.check()
	await until(func(): return U.state == "available", 30.0)
	ui.show_menu()
	await until(func(): return ui.upd_ui.shown == "new", 30.0)
	check(ui.upd_ui.card.visible and ui.upd_ui.shown == "new", "menu: a card announces version 1.99.0")
	var txt := ""
	for c in ui.upd_ui.notes.get_children(): txt += c.text + "\n"
	check("Добавлено" in txt or "Added" in txt, "the card shows the changelog sections")
	check("Водолей" in txt and "Захват у стены" in txt and "Турнир" in txt, "added, fixed and coming next all in one notification")
	ui.upd_ui.main_b.pressed.emit()
	await until(func(): return U.state == "downloading", 30.0)
	check(U.state == "downloading", "Download starts it in the background")
	# a fight starts: only the small plate
	ui.hide_all()
	main.ph = "end"; main.loading = null   # a fight on screen (no bot needed for this)
	await process_frame; await process_frame
	check(ui.upd_ui.chip.visible and "%" in ui.upd_ui.chip.text and not ui.upd_ui.card.visible, "during a fight a small plate shows the download (%s)" % ui.upd_ui.chip.text)
	await until(func(): return U.state == "ready", 30.0)
	await process_frame
	check(ui.upd_ui.chip.visible and not ui.upd_ui.card.visible, "downloaded during the fight: the plate says it installs after the fight (%s)" % ui.upd_ui.chip.text)
	main.ph = "menu"
	ui.show_menu()
	await until(func(): return ui.upd_ui.shown == "ready", 30.0)
	check(ui.upd_ui.shown == "ready", "back in the menu: Install")
	U.install_requested = false
	ui.upd_ui.main_b.pressed.emit()
	await until(func(): return U.install_requested, 5.0)
	check(U.install_requested, "Install rechecks the verified file before the installer")
	U.install_requested = false
	f = FileAccess.open(U.dl_path, FileAccess.WRITE)
	f.store_string("incomplete copy")
	f.close()
	U.install()
	await until(func(): return U.state == "failed", 5.0)
	check(not U.install_requested and not FileAccess.file_exists(U.dl_path), "a changed cache is discarded before install")
	# ---- a tampered download is refused and deleted
	_reset("/bad")
	ui.upd_ui.fail_seen = false
	U.check()
	await until(func(): return U.state == "available", 30.0)
	U.download()
	await until(func(): return U.state == "failed" or U.state == "ready", 30.0)
	check(U.state == "failed" and U.error == "integrity" and not FileAccess.file_exists(U.dl_path), "a file that does not match GitHub's SHA-256 is refused and deleted")
	await until(func(): return ui.upd_ui.shown == "failed", 30.0)
	check(ui.upd_ui.shown == "failed" and not U.install_requested, "the player is told; nothing is installed")
	# ---- signed with another key: Android would say "App not installed"
	var ApkSign = load("res://scripts/apk_sign.gd")
	check(ApkSign.cert_sha256("res://tools/fixtures/signed_temp.apk") == "ffb53d508982095bf32e1339c166d42655ba18368049f815ee28184f6c6282e7",
		"reads an APK's signing certificate (the temporary public key)")
	check(ApkSign.cert_sha256("res://project.godot") == "", "no signature, no certificate")
	var Backup = load("res://scripts/backup.gd")
	var Sv = root.get_node("Save")
	Backup.root_override = OS.get_user_data_dir() + "_backup_test_" + str(OS.get_process_id())   # outside user://, like Documents
	_reset("/conflict")
	ui.upd_ui.conflict_seen = ""
	U.my_cert_override = "ab".repeat(32)   # the installed game: signed with some other key
	U.backup_files = -2; U.apk_copy = ""
	var previous := {}
	for key in ["bunty", "mood", "owned", "nick"]:
		previous[key] = Sv.get_value(key)
	Sv.set_value("bunty", 42)
	Sv.set_value("mood", {"canyon": -1, "snow": 2})
	Sv.set_value("owned", [1, 7])
	Sv.set_value("nick", "Тест=42")
	U.check()
	await until(func(): return U.state == "available", 30.0)
	U.download()
	await until(func(): return U.state in ["conflict", "ready", "failed"], 30.0)
	check(U.state == "conflict" and U.new_cert.begins_with("ffb53d"), "an update signed with another key is caught before the installer (%s)" % U.state)
	check(U.backup_files > 0 and FileAccess.file_exists(Backup.dir().path_join("settings.cfg")), "the progress is copied out of the app (%d files)" % U.backup_files)
	check(not FileAccess.file_exists(Backup.dir().path_join("t/a.apk")), "unrelated files stay out of the backup")
	check(U.apk_copy != "" and FileAccess.file_exists(U.apk_copy), "the update is copied to Download (%s)" % U.apk_copy.get_file())
	await until(func(): return ui.upd_ui.shown == "conflict", 30.0)
	var ct := ""
	for l in ui.upd_ui.notes.get_children(): if l is Label: ct += l.text + " "
	check(ui.upd_ui.shown == "conflict" and ui.upd_ui.title_l.text.contains("1.97.0") and ct.contains(U.apk_copy.get_file()), "the card says why and what to do: " + ct.left(120))
	U.install()
	check(not U.install_requested, "the installer is not opened for a file Android would refuse")
	# ---- the new install: no settings yet, the backup brings the progress back
	var unrelated := "unrelated_%d.txt" % OS.get_process_id()
	f = FileAccess.open(Backup.dir().path_join(unrelated), FileAccess.WRITE)
	f.store_string("not game progress")
	f.close()
	Sv.set_value("bunty", 0)
	Sv.set_value("owned", [])
	Sv.set_value("mood", {})
	Sv.set_value("nick", "")
	Sv.fresh = true
	U.restored = -1
	U.reload_after_restore = false
	var nr: int = U.try_restore()
	check(nr > 0 and int(Sv.get_value("bunty", 0)) == 42, "a new install restores the progress from the backup (%d files)" % nr)
	check(not FileAccess.file_exists("user://".path_join(unrelated)), "restore ignores unrelated shared files")
	check(U.try_restore() == -1, "it restores only once")
	Sv.fresh = false
	check(Sv.get_value("owned") == [1, 7] and Sv.get_value("mood") == {"canyon": -1, "snow": 2}, "owned fighters and arena moods survive reinstall")
	check(Sv.get_value("nick") == "Тест=42", "the restored profile keeps its nickname")
	for key in previous: Sv.set_value(key, previous[key])
	print("UPDATE TEST " + ("OK" if fails == 0 else "FAILS=" + str(fails)))
	quit(0 if fails == 0 else 1)
