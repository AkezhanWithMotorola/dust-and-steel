extends SceneTree
## Start-up screen test: the ball keeps bouncing while the game is still loading (loading is slowed down here
## with extra sound jobs), the Godot logo is never drawn before everything is loaded, then the final animation
## plays and the game's main scene takes over.
## Run: godot --headless --fixed-fps 60 --path . -s tools/boot_test.gd

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	var sfx = root.get_node("Sfx")
	# a slow phone: 120 more sounds to build, 20 ms each (about 2.4 s of work)
	for i in 120:
		sfx._job("slow%d" % i, func(): OS.delay_msec(20); return null)
	var boot = load("res://scenes/boot.tscn").instantiate()
	root.add_child(boot)
	var ys := []
	var outro_at := -1
	var frames := 0
	var bounces_at_ready := -1
	var early_logo := false
	while frames < 2400 and is_instance_valid(boot):
		await process_frame
		frames += 1
		if not is_instance_valid(boot): break
		if boot.outro < 0:
			ys.append(boot.u)
		elif outro_at < 0:
			outro_at = frames
			bounces_at_ready = boot.bounces
			check(sfx.is_loaded() and boot.main_scene != null, "the final animation starts only once the scene and every sound are loaded")
		if is_instance_valid(boot) and boot.logo_before_loaded: early_logo = true
	check(bounces_at_ready >= 2, "the ball kept bouncing while loading (%d bounces)" % bounces_at_ready)
	check(not early_logo, "the Godot logo was never drawn before the game had loaded")
	check(outro_at > 0, "the final animation started (frame %d)" % outro_at)
	var main := root.get_node_or_null("Main")
	check(main != null and root.get_tree().current_scene == main, "the game's main scene took over")
	check(frames - outro_at >= int(3.0 * 60), "the logo animation played in full (%d frames)" % (frames - outro_at))
	print("BOOT TEST " + ("OK" if fails == 0 else "FAILS=" + str(fails)))
	quit(0 if fails == 0 else 1)
