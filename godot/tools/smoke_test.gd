extends SceneTree
## Smoke test: boots the main scene, plays matches with random player input,
## switches time of day and language, saves screenshots to user://shots (when not headless).
## Run: godot --path . -s tools/smoke_test.gd

var game
var frame := 0
var shots := 0
var acts := ["left", "right", "jump", "punch", "kick", "block", "special", "ultra", "swap"]

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	game = scene.instantiate()
	root.add_child(game)

func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute("user://shots")
	var img := root.get_texture().get_image()
	img.save_png("user://shots/%s.png" % name)
	print("shot ", ProjectSettings.globalize_path("user://shots/%s.png" % name))
	shots += 1

func _process(_dt: float) -> bool:
	frame += 1
	if frame == 40:
		_shot("menu_" + root.get_node("Lang").lang)
	if frame == 105:
		root.get_node("Lang").set_lang("ru" if root.get_node("Lang").lang == "en" else "en")
	if frame == 70:
		_shot("menu_other_lang")
	if frame == 75:
		game.ui._on_go()
	if frame == 105:
		_shot("select")
	if frame == 110:
		game.sel = [4, 8]
		game.tod_mode = "morning"
		game.ui._on_fight()
	if frame == 110:
		_shot("loading")
	if frame > 260 and frame % 7 == 0:
		for a in acts:
			Input.action_release(a)
		var a: String = acts[randi() % acts.size()]
		Input.action_press(a)
		if randf() < .3:
			Input.action_press("left" if randf() < .5 else "right")
	if frame == 400:
		_shot("fight_morning")
	if frame == 420:
		game.tod_mode = "sunset"
		game.day_p = 1.0
		game.F[0].ul = 100.0
	if frame == 520:
		_shot("fight_sunset")
	if frame == 540:
		game.tod_mode = "night"
		game.day_p = 2.0
		game.F[1].hp = 20.0
	if frame == 640:
		_shot("fight_night")
	if frame == 660:
		game.toggle_pause()
	if frame == 680:
		_shot("pause")
		game.toggle_pause()
	if frame > 700 and game.ph == "fight" and frame % 240 == 0:
		game.F[1].hp = max(1.0, game.F[1].hp - 40)
	if frame == 2400 or (game.ph == "over" and frame > 800):
		_shot("result")
		print("SMOKE OK: phase=", game.ph, " wins=", game.wins, " frames=", frame, " ai_read=", game.brain.read_pct(), " shots=", shots)
		return true
	return false
