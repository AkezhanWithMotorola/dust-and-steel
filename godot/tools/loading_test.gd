extends SceneTree
## Exercise every loading theme without advancing the duel. With a display,
## capture both localizations for visual inspection in user://shots.
var game

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	run()

func shot(label: String) -> void:
	game.ui.tick()
	game.overlay.queue_redraw()
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute("user://shots")
		root.get_texture().get_image().save_png("user://shots/%s.png" % label)

func run() -> void:
	await process_frame
	game.set_process(false)
	game.ui.hide_all()
	game.ph = "intro"
	var lang = root.get_node("Lang")
	var initial = lang.lang
	for locale in ["ru", "en"]:
		lang.set_lang(locale)
		for arena in game.D.MAP_IDS:
			game.match_map = arena
			game.start_round()
			game.loading = {ph="hold", t=.65, n=17, done=.73}
			await shot(locale + "_" + arena)
		for id in game.D.BOSS_IDS:
			game.boss_id = id
			game.loading = {ph="hold", t=1.95, n=0, done=.91, boss=true}
			await shot(locale + "_" + str(id))
		game.loading = {ph="hold", t=.8, n=0, done=1.0, ship=true}
		await shot(locale + "_ship")
	lang.set_lang(initial)
	print("LOADING TEST OK")
	quit()
