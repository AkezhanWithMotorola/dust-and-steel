extends SceneTree
## 1.16 test: the opponent switch in the menu. The Bot has two levels (Easy, Medium), the AI has none.
## Each one plays with its own network (trained on 600, 800 and 4232738 fights) and keeps its own memory file.
## Run: godot --headless --fixed-fps 60 --path . -s tools/foe_test.gd

var game
var fails = 0
var Brain

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _run() -> void:
	for i in 10: await process_frame
	Brain = load("res://scripts/ai.gd")
	var save = root.get_node("Save")
	var keep_foe = save.get_value("foe") if save._cfg.has_section_key("game", "foe") else null
	var keep_diff = save.get_value("diff") if save._cfg.has_section_key("game", "diff") else null
	# shipped networks, one per level
	for lv in ["easy", "medium", "ai"]:
		var path: String = Brain.LEVELS[lv].net
		var d: Dictionary = save.load_json(path)
		var m: Dictionary = d.get("meta", {})
		check(FileAccess.file_exists(path) and int(m.get("rounds", 0)) == Brain.LEVELS[lv].fights,
			lv + ": " + path + " trained on " + str(m.get("rounds", 0)) + " fights (want " + str(Brain.LEVELS[lv].fights) + ")")
		check(int(m.get("diff", -1)) == Brain.LEVELS[lv].diff, lv + ": trained with its own reflexes (diff " + str(m.get("diff", -1)) + ")")
		if lv == "ai":
			var timed: Dictionary = m.get("timed", {})
			check(int(m.get("prev_rounds", 0)) == 4000000 and int(m.get("trained_rounds", 0)) == 232738,
				"continued from the four-million-round AI")
			check(timed.get("active_seconds", 0) >= 8 * 3600 and timed.get("target_seconds", 0) == 8 * 3600,
				"the training run completed eight active hours")
	# the switch
	game.set_opponent("bot", 0)
	check(game.foe_mode == "bot" and game.diff == 0 and game.brain.level == "easy" and game.brain.nn_rounds >= 600, "Bot Easy: diff 0, easy network")
	var w_easy = game.brain.net.W[0][0]
	game.set_opponent("bot", 1)
	check(game.diff == 1 and game.brain.level == "medium" and game.brain.mem_path.ends_with("_medium.json"), "Bot Medium: diff 1, medium network and its own memory")
	check(game.brain.net.W[0][0] != w_easy, "Easy and Medium play with different networks")
	game.set_opponent("ai")
	check(game.foe_mode == "ai" and game.diff == 2 and game.brain.level == "ai" and int(game.brain.train_meta.get("rounds", 0)) == 4232738, "AI: no level, full reflexes, the 4232738-fight network")
	check(int(save.get_value("diff", 1)) == 1, "the Bot's level is remembered while the AI is on")
	game.set_opponent("bot")
	check(game.diff == 1 and game.brain.level == "medium", "back to the Bot: Medium again")
	# the menu: the level row only for the Bot
	var ui = game.ui
	game.set_opponent("ai"); ui._refresh_foe()
	check(ui.foe_lv.modulate.a == 0.0 and ui.foe_lv.get_child(0).disabled and "4 232 738" in ui.foe_ai_l.text, "menu: AI hides the levels (" + ui.foe_ai_l.text + ")")
	game.set_opponent("bot", 0); ui._refresh_foe()
	check(ui.foe_lv.modulate.a == 1.0 and not ui.foe_lv.get_child(0).disabled and "600" in ui.foe_ai_l.text, "menu: Bot shows Easy / Medium (" + ui.foe_ai_l.text + ")")
	# multiplayer sharing: networks of different levels are not mixed
	var a = Brain.new(false, "easy")
	var b = Brain.new(false, "ai")
	var w0: float = b.net.W[0][0]
	var rep: Dictionary = Brain.validate(a.export_model())
	b.merge(rep.model, .5)
	check(rep.ok and rep.model.lvl == "easy" and b.net.W[0][0] == w0, "an easy network is not averaged into the AI's")
	# restore the settings this test changed
	save.set_value("foe", keep_foe)
	save.set_value("diff", keep_diff)
	print("FOE TEST " + ("OK" if fails == 0 else "FAILS=" + str(fails)))
	quit(0 if fails == 0 else 1)
