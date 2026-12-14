extends SceneTree
## Boss test: summons Inferno, throws every kind of throwable, then lets the boss flee.
## Run: godot --path . -s tools/boss_test.gd

var game
var frame := 0
var log_done := {}

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)

func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute("user://shots")
	root.get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", ProjectSettings.globalize_path("user://shots/%s.png" % name))

func _give(t: String) -> void:
	var p = game.F[0]
	p.inv = [{type=t, hits=0, n=3}]
	p.cur = 0
	p.equip()

func _process(_dt: float) -> bool:
	frame += 1
	if frame == 20:
		root.get_node("Lang").set_lang("ru")
		game.ui._on_go()
	if frame == 30:
		game.sel = [0, 1]
		game.ui._on_fight()
	if frame > 30 and not log_done.has("sum"):
		if game.ph != "fight":
			if frame > 3000:
				print("never reached fight, ph=", game.ph)
				return true
			return false
		log_done["sum"] = true
		print("summon at frame ", frame)
		frame = 200
		game.boss_plan = {id=100}
		game.boss_summon()
	for sh in [[225, "q1_cracks"], [270, "q2_float"], [330, "q3_burgundy"], [405, "q4_wipe"], [470, "q5_loading"], [575, "q6_reveal"]]:
		if frame == sh[0]:
			_shot(sh[1])
			print(sh[1], " ph=", game.ph, " pT=", snappedf(game.pT, .01), " enemy st=", game.F[1].st, " x=", int(game.F[1].x), " y=", int(game.F[1].y), " loading=", game.loading != null)
	if frame == 650:
		print("after summon: ph=", game.ph, " map=", game.map, " boss=", game.F[1].boss, " hp=", game.F[1].hp, "/", game.F[1].hpmax, " boots=", game.F[1].boots, " enemy dm=", game.F[1].ch.dm)
		_shot("boss_intro")
	if frame == 730:
		_shot("hell_fight")
		game.F[1].x = 640.0; game.F[0].x = 300.0
	for spec in [[780, "knives"], [840, "shuriken"], [900, "bomb"]]:
		if frame == spec[0]:
			game.ai = {cd=99.0, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
			game.F[1].x = 660.0; game.F[0].x = 300.0; game.F[0].face = 1.0
			_give(spec[1])
			print(spec[1], " before hp=", game.F[1].hp)
			Input.action_press("punch")
		if frame == spec[0] + 2:
			Input.action_release("punch")
		if frame == spec[0] + 13:
			_shot("throw_" + spec[1])
		if frame == spec[0] + 22:
			_shot("fly_" + spec[1])
		if frame == spec[0] + 60:
			print(spec[1], " after hp=", game.F[1].hp, " proj=", game.proj.size())
	if frame == 970:
		game.F[1].hp = 5.0
		game.F[0].x = 560.0; game.F[1].x = 660.0
		_give("bomb")
		Input.action_press("punch")
	if frame == 972:
		Input.action_release("punch")
	if frame == 1000:
		print("flee? st=", game.F[1].st, " hp=", game.F[1].hp)
	if frame == 1015:
		_shot("boss_flee_1")
	if frame == 1050:
		_shot("boss_flee_2")
	if game.ph == "end" and not log_done.has("end"):
		log_done["end"] = true
		print("END: msg=", game.msg, " wins=", game.wins, " boss x=", game.F[1].x)
		_shot("boss_end")
	if frame == 1500:
		print("BOSS TEST DONE ph=", game.ph, " map=", game.map)
		return true
	return false
