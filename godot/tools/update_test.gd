extends SceneTree
## Update test, against a local stand-in for GitHub's releases API (tools/update_server.py):
## versions and changelog parsing, the integrity checks of a downloaded APK, the start-up screen fetching an
## update (bar, the ball bouncing until the file is in, verification, the installer), and in the game: the
## notification card with the changelog, the background download with the small plate during a fight, a
## tampered file rejected and deleted.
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
	# ---- versions, notes, release choice
	check(C.newer("1.19.0", "1.18.0") and C.newer("v1.10.0", "1.9.5") and not C.newer("1.18.0", "1.18.0") and not C.newer("1.17.9", "1.18.0"), "version comparison")
	var n: Dictionary = C.parse_notes("## Что нового\n### Добавлено\n- A **bold** [link](http://x)\n### Исправлено\n- B\n### Будет\n- C\n- D")
	check(n.added == ["A bold link"] and n.fixed == ["B"] and n.next == ["C", "D"], "changelog sections: added / fixed / coming next (%s)" % str(n))
	var pr: Dictionary = C.pick_release([{tag_name="v9.0.0", prerelease=true, assets=[{name="dust-and-steel-9.0.0.apk"}]},
		{tag_name="v2.0.0", assets=[{name="notes.txt"}]}, {tag_name="v1.50.0", assets=[{name="dust-and-steel-1.50.0.apk", size=5, digest="sha256:ab"}]},
		{tag_name="v1.18.0", assets=[{name="dust-and-steel-1.18.0.apk", digest="sha256:cd"}]}], "1.18.0")
	check(pr.release.get("version", "") == "1.50.0" and pr.current_digest == "sha256:cd", "picks the newest real release with an APK; finds the official digest of the running version")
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
	var b0: int = boot.bounces
	var p0: float = U.progress()
	await until(func(): return U.progress() > .5, 30.0)
	check(U.progress() > p0 and boot.outro < 0, "start-up: the bar fills (%d%%), the game waits" % int(U.progress() * 100))
	await until(func(): return U.state == "ready", 30.0)
	check(boot.bounces - b0 >= 2, "start-up: the ball kept bouncing during the download (%d bounces)" % (boot.bounces - b0))
	check(U.state == "ready" and U.verify_file(U.dl_path, U.info.size, U.info.digest), "start-up: the downloaded APK passed the integrity check")
	await until(func(): return U.install_requested, 30.0)
	check(U.install_requested, "start-up: the verified APK goes to the installer")
	var wb: WeakRef = weakref(boot)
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
	check(U.install_requested, "Install hands the verified file to the installer")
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
	print("UPDATE TEST " + ("OK" if fails == 0 else "FAILS=" + str(fails)))
	quit(0 if fails == 0 else 1)
