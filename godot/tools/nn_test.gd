extends SceneTree
## 1.14 test: the bot's neural network and memory.
## Run: godot --headless --fixed-fps 60 --path . -s tools/nn_test.gd

const NN := preload("res://scripts/nn.gd")
const Fighter := preload("res://scripts/fighter.gd")

var game
var fails = 0
var Brain

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _run() -> void:
	await frames(10)
	Brain = load("res://scripts/ai.gd")
	# ---------- the network itself
	var n = NN.new([3, 5, 4, 2])
	var x := PackedFloat32Array([.3, -.7, .5])
	var y = n.forward(x)
	n.backward_one(1, y[1] - .4)
	var worst := 0.0
	for l in n.W.size():
		for i in n.W[l].size():
			var old: float = n.W[l][i]
			n.W[l][i] = old + 1e-3; var yp = n.forward(x)[1]
			n.W[l][i] = old - 1e-3; var ym = n.forward(x)[1]
			n.W[l][i] = old
			worst = maxf(worst, absf((.5 * pow(yp - .4, 2) - .5 * pow(ym - .4, 2)) / 2e-3 - n._gW[l][i]))
	check(worst < 1e-4, "backpropagation matches the numeric gradient (max diff %s)" % str(snappedf(worst, 1e-7)))
	var m = NN.new([2, 8, 8, 1])
	for ep in 1500:
		for s in [[0, 0, 0], [0, 1, 1], [1, 0, 1], [1, 1, 0]]:
			var o = m.forward(PackedFloat32Array([s[0], s[1]]))
			m.backward_one(0, o[0] - s[2])
		m.apply(.02, 4)
	var xo = [m.forward(PackedFloat32Array([0, 0]))[0], m.forward(PackedFloat32Array([0, 1]))[0], m.forward(PackedFloat32Array([1, 0]))[0], m.forward(PackedFloat32Array([1, 1]))[0]]
	check(xo[0] < .2 and xo[1] > .8 and xo[2] > .8 and xo[3] < .2, "hidden layers learn XOR %s" % [xo.map(func(v): return snappedf(v, .01))])
	var m2 = NN.new()
	check(m2.from_dict(JSON.parse_string(JSON.stringify(m.to_dict()))) and absf(m2.forward(PackedFloat32Array([1, 0]))[0] - xo[2]) < .01, "weights survive saving and loading")
	var bad = m.to_dict(); bad.w[0][3] = "x"
	check(not NN.new().from_dict(bad), "broken weights are refused")
	var keep: Dictionary = m2.to_dict()
	var invalid := keep.duplicate(true)
	invalid.samples = "missing"
	check(not m2.from_dict(invalid) and m2.to_dict() == keep, "invalid training counter keeps the live network unchanged")
	invalid = keep.duplicate(true)
	invalid.sizes[0] = 2.5
	check(not m2.from_dict(invalid), "layers have integer dimensions")
	# ---------- the bot's brain
	var memory = Brain.new(false)
	memory._load_memory({v=3, games="unknown", replay=[[[], 0, 0], ["bad", 1, 0]]})
	check(memory.games == 0 and memory.replay.is_empty(), "incomplete training records are ignored")
	var b = Brain.new(false)
	b.no_save = true
	check(b.net.sizes == Brain.LAYERS and Brain.LAYERS[0] == Brain.N_IN and Brain.LAYERS[-1] == Brain.RESP.size() + Brain.TACTICS.size(), "layers %s: %d answers + %d tactics, %d weights" % [Brain.LAYERS, Brain.RESP.size(), Brain.TACTICS.size(), b.net.n_params()])
	check(b.nn_rounds > 0, "starts from the network trained in the game (%d rounds)" % b.nn_rounds)
	var f = Fighter.new(1, 5); var o = Fighter.new(0, 0)
	f.x = 600; o.x = 520
	var fx: PackedFloat32Array = b.features(f, o, {d=80.0, room_me=300.0, room_opp=40.0, timer=50.0, whiff=false, pred={}})
	check(fx.size() == Brain.N_IN and fx[1] == 1.0 and fx[18] == 1.0, "input layer reads the fight (%d inputs, near, enemy cornered)" % fx.size())
	var only_grab := []
	for r in Brain.RESP: only_grab.append(r == "grab")
	var ok_mask := true
	for i in 30:
		if b.decide(fx, only_grab, .5) != Brain.RESP.find("grab"): ok_mask = false
	check(ok_mask, "never picks an answer that makes no sense now")
	# short-term memory: an answer that just cost health is not repeated in the same situation
	var all_ok := []
	for r in Brain.RESP: all_ok.append(true)
	var fav: int = b.decide(fx, all_ok, 0.0)
	var c0: int = b.corrected
	b.learn_resp(fx, fav, -2.0)
	b.learn_resp(fx, fav, -2.0)
	var again: int = b.decide(fx, all_ok, 0.0)
	check(again != fav and b.mistakes >= 2, "after two costly %s it picks %s instead (mistakes %d, not repeated %d)" % [Brain.RESP[fav], Brain.RESP[again], b.mistakes, b.corrected - c0])
	b.stm_reset()
	check(b.stm.regret.is_empty(), "short-term memory is cleared for a new match; the weights keep the lesson")
	# long-term: training moves the output towards the reward (at least a quarter of the way in 40 steps)
	var y0: float = b.net.forward(fx)[2]
	var goal: float = clampf(y0 + 1.0, -2.5, 2.5)   # a reward above what the network expects now
	for i in 40: b.learn_resp(fx, 2, goal)
	var y1: float = b.net.forward(fx)[2]
	check(y1 - y0 > .25 * (goal - y0) and b.replay.size() > 40, "learning raises the value of an answer that paid off (%.2f -> %.2f), replay %d" % [y0, y1, b.replay.size()])
	var tk: int = b.pick_tactic(fx, 0.0)
	check(tk >= 0 and tk < Brain.TACTICS.size() and b.tactic() == Brain.TACTICS[tk], "tactic chosen: " + b.tactic())
	# sharing over the network: weights travel and are checked
	var mdl = b.export_model()
	var rep = Brain.validate(JSON.parse_string(JSON.stringify(mdl)))
	check(rep.ok and rep.get("net", false), "the model with its weights passes the check")
	mdl.net.w[1][0] = INF
	check(not Brain.validate(mdl).get("net", false), "weights with a broken number are dropped")
	# ---------- in a real fight the network decides
	game.F = [Fighter.new(0, 0), Fighter.new(1, 5)]
	game.F[0].x = 300.0; game.F[1].x = 620.0; game.F[0].face = 1.0; game.F[1].face = -1.0
	game.ph = "fight"; game.pT = 3.0; game.loading = null; game.timer = 60.0; game.msg = ""
	game.ai = {cd=.2, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
	game.brain.stm_reset()
	var s0: int = game.brain.net.samples
	await frames(60 * 8)
	check(game.brain.net.samples > s0 and game.brain.stm.tac != null, "in a fight it decides with the network, learns (%d samples) and holds a tactic (%s)" % [game.brain.net.samples - s0, game.brain.tactic()])
	game.quit_to_menu()
	await frames(5)
	print("NN TEST ", "OK" if fails == 0 else "FAILS=" + str(fails))
	quit(0 if fails == 0 else 1)
