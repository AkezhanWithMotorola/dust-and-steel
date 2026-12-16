extends SceneTree
## Trains the bot's neural network in real fights inside the game (no simulator): the same fighters, attacks,
## physics, arenas and reflexes as in play. The game is stepped many times per frame with drawing switched off.
##
## The bot (fighter 2, normal difficulty) fights in turn:
##   classic  - the old hand-written bot (rules + Q-table),
##   self     - a frozen copy of its own network, refreshed every 60 rounds (self-play),
##   masher, kicker, turtle, jumper, rusher, grabber, mixed - scripted player styles with human-like reaction times.
## Every answer it gives is judged 0.9 s later (damage dealt minus taken) and every tactic at its end and at the end
## of the round; the network learns by backpropagation with a replay memory.
##
## Run:  godot --headless --path . -s tools/train_nn.gd -- rounds=600 [fresh] [eval=40] [out=res://ai/net.json] [seed=1] [diff=1] [level=]
##   diff=N  the bot's reflexes (0 easy, 1 medium, 2 the AI): evaluation runs with them; level= is stored in the report
##   train_diff=N  reflexes while learning, if different (Medium's 12 % exploration teaches the AI more than its own 4 %)
## The shipped networks: Bot Easy  rounds=600 diff=0 out=res://ai/net_easy.json, Bot Medium  rounds=800 diff=1
## out=res://ai/net_medium.json, AI  rounds=5000 diff=2 train_diff=1 out=res://ai/net.json (all fresh).
##   fresh   start from random weights (otherwise continue from the out file)
##   eval=N  before and after training, N rounds per opponent with learning off: the network and the classic bot
## Output: the weights and a training report (learning curve, evaluation) in the out file.

const Fighter := preload("res://scripts/fighter.gd")
const D := preload("res://scripts/data.gd")
const NN := preload("res://scripts/nn.gd")
var Brain                        # scripts/ai.gd, loaded once the autoloads exist

const OPPS := ["classic", "self", "masher", "kicker", "turtle", "jumper", "rusher", "grabber", "mixed"]
## Training order: the hand-written bot and the network's own older self (the hardest rivals) come up more often.
const SCHED := ["classic", "self", "masher", "classic", "kicker", "jumper", "self", "rusher", "classic", "grabber", "turtle", "mixed"]
const STYLES := ["masher", "kicker", "turtle", "jumper", "rusher", "grabber"]
const DT := 1.0 / 60.0
const ROUND_CAP := 75.0          # seconds of game time; a round that has not ended by then is a draw

var game
var opt := {}
var learner                      # the network being trained (fighter 2)
var classic                      # the old bot, as fighter 1
var sparring                     # frozen copy of the learner, as fighter 1
var p1_ai := {}
var p1_brain
var style := ""                  # what plays fighter 1 this round
var mix_style := ""
var ps := {}                     # scripted player state
var held := {}
var prev := {}
var t_round := 0.0
var round_i := 0
var curve := []
var block := {}
var t_start := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=")
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	seed(int(opt.get("seed", "1")))
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	await frames(5)
	Brain = load("res://scripts/ai.gd")
	game.set_process(false)
	game.ui.visible = false
	for c in game.get_children():
		if c is CanvasItem: c.visible = false
	game.diff = int(opt.get("diff", "1"))   # the bot's reflexes: 0 easy, 1 medium, 2 = the AI
	game.autopilot = Callable(self, "_p1_input")
	t_start = Time.get_ticks_msec()
	var out: String = opt.get("out", "res://ai/net.json")
	learner = Brain.new(false)
	learner.no_save = true
	if opt.has("fresh"):
		learner.net = NN.new(Brain.LAYERS)
		learner.net.init_random(Brain.LAYERS, int(opt.get("seed", "1")))
		learner.nn_rounds = 0
	elif FileAccess.file_exists(out):
		learner.net.from_dict(JSON.parse_string(FileAccess.get_file_as_string(out)).get("net", {}))
	if opt.has("mirror"):
		learner.use_net = false   # check of the bench: the classic bot on both sides should come out even
	classic = Brain.new(false)
	classic.use_net = false
	classic.no_save = true
	sparring = Brain.new(false)
	sparring.no_save = true
	sparring.frozen = true
	sparring.net = learner.net.copy()
	var ev_n := int(opt.get("eval", "0"))
	var report := {}
	if ev_n > 0:
		report["before_net"] = await _evaluate(learner, ev_n)
		report["before_classic"] = await _evaluate(classic, ev_n)
	var total := int(opt.get("rounds", "300"))
	learner.frozen = false
	game.brain = learner
	var play_diff: int = game.diff
	game.diff = int(opt.get("train_diff", str(play_diff)))   # training may explore more than the level plays
	for r in total:
		round_i = r
		if r % 60 == 0:
			sparring.net = learner.net.copy()   # self-play: fight the network as it was a while ago
		var opp: String = SCHED[r % SCHED.size()] if not opt.has("only") else opt.only
		var res := await _round(opp, learner)
		_tally(opp, res)
		if (r + 1) % 45 == 0:
			_report_block(r + 1)
		if (r + 1) % 150 == 0:
			_save(out, report, r + 1)
	if ev_n > 0:
		game.diff = play_diff
		report["after_net"] = await _evaluate(learner, ev_n)
		report["after_classic"] = report.get("before_classic", {})
	_save(out, report, total)
	print("TRAIN DONE rounds=%d time=%ds samples=%d mistakes=%d" % [total, (Time.get_ticks_msec() - t_start) / 1000, learner.net.samples, learner.mistakes])
	quit(0)

## Win rate of `b` against every opponent, learning off.
func _evaluate(b, n: int) -> Dictionary:
	var keep_frozen: bool = b.frozen
	b.frozen = true
	game.brain = b
	var out := {}
	for opp in OPPS:
		if opp == "self": continue
		if opp == "classic" and b == classic: continue
		var w := 0.0; var dealt := 0.0; var taken := 0.0
		for i in n:
			var res := await _round(opp, b)
			if res.w == 1: w += 1.0
			elif res.w < 0: w += .5
			dealt += res.dealt; taken += res.taken
		out[opp] = {win=snappedf(w / n, .01), ratio=snappedf(dealt / maxf(1.0, taken), .01)}
		print("  eval %s vs %s: win %.2f  damage ratio %.2f" % ["net" if b.use_net else "classic", opp, w / n, dealt / maxf(1.0, taken)])
	b.frozen = keep_frozen
	return out

func _heroes() -> Array:
	return D.roster(0)

## One round. Returns {w: winner index or -1, dealt, taken} from the bot's side.
func _round(opp: String, bot) -> Dictionary:
	style = opp
	mix_style = STYLES[randi() % STYLES.size()]
	ps = {t=0.0, plan="", react=0.0, mix_t=0.0}
	held = {}; prev = {}
	var p1_pool: Array = _heroes()
	var p2_pool: Array = D.roster(1)
	game.sel = [p1_pool[randi() % p1_pool.size()], p2_pool[randi() % p2_pool.size()]]
	var maps := ["canyon", "snow", "bamboo", "port", "beach", "steppe", "grotto"]
	game.match_map = maps[randi() % maps.size()]
	game.round_n = 1 + randi() % 3
	game.boss_fight = false; game.coop = false; game.mp_playing = false
	game.ph = "fight"
	game.start_round()
	game.ph = "fight"; game.pT = 3.0; game.loading = null; game.msg = ""
	game.drop_t = 4.0 + randf() * 4.0
	if round_i % 3 == 0 or bot != learner:
		bot.new_match()
	game.brain = bot
	match opp:
		"classic": p1_brain = classic
		"self": p1_brain = sparring
		_: p1_brain = null
	if p1_brain != null:
		p1_brain.stm_reset()
	p1_ai = {cd=.6, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
	var a = game.F[0]; var b = game.F[1]
	var hp_a: float = a.hpmax; var hp_b: float = b.hpmax
	t_round = 0.0
	var steps := 0
	while game.ph in ["fight", "clash"] and t_round < ROUND_CAP:
		_tick()
		steps += 1
		if steps % 400 == 0:
			await process_frame
	if game.ph == "revive":
		# the player would be offered a revive; decline it so the round really ends and the bot learns the win
		game.decline_revive()
	var w: int = game.round_winner if game.ph != "fight" else -1
	if game.ph == "fight":
		# out of time without a decision: the round goes to whoever has more health left
		w = 1 if b.hp / b.hpmax > a.hp / a.hpmax + .02 else (0 if a.hp / a.hpmax > b.hp / b.hpmax + .02 else -1)
		game._ai_close_pending(b, a)
		game._ai_round_end(b, a, w)
	if opt.has("debug"): print("round %s: %.1fs w=%d ph=%s hp %d/%d vs %d/%d" % [opp, t_round, w, game.ph, a.hp, a.hpmax, b.hp, b.hpmax])
	return {w=w, dealt=hp_a - maxf(0.0, a.hp), taken=hp_b - maxf(0.0, b.hp)}

func _tick() -> void:
	var dt := DT
	game.now += dt
	t_round += dt
	if game.hitstop > 0:
		game.hitstop -= dt
		return
	if game.slow > 0:
		game.slow -= dt
		dt *= .3
	game.step(dt)

# ---------------------------------------------------------------- fighter 1
func _p1_input(dt: float) -> Dictionary:
	if p1_brain != null:
		# another bot plays fighter 1 with its own memory and its own brain
		var keep_ai = game.ai
		var keep_brain = game.brain
		game.ai = p1_ai
		game.brain = p1_brain
		var I: Dictionary = game.ai_input(game.F[0], game.F[1], dt)
		game.ai = keep_ai
		game.brain = keep_brain
		if game.cut != null and game.cut.a == game.F[0]: I.pp = randf() < .3
		return I
	return _scripted(dt)

func _press(k: String) -> void:
	held[k] = true

## Scripted human-like player styles: a plan every few tenths of a second, reaction delay before reacting.
func _scripted(dt: float) -> Dictionary:
	var p = game.F[0]; var o = game.F[1]
	var d: float = absf(o.x - p.x)
	var tw: String = "r" if o.x > p.x else "l"
	var aw: String = "l" if tw == "r" else "r"
	var st: String = style
	if st == "mixed":
		ps.mix_t -= dt
		if ps.mix_t <= 0:
			mix_style = STYLES[randi() % STYLES.size()]
			ps.mix_t = 2.5 + randf() * 3.0
		st = mix_style
	held = {}
	ps.t -= dt
	# reacting to the bot's attack takes a human moment
	if o.atk != "" and o.t < .05: ps.react = .18 + randf() * .14
	ps.react -= dt
	var threat: bool = o.atk != "" and ps.react <= 0 and d < 140 and o.t < o.A.get("a1", .3)
	match st:
		"masher":
			if d > 90: _press(tw)
			elif ps.t <= 0:
				ps.t = .16 + randf() * .12
				_press("pp" if randf() < .7 else "kp")
		"kicker":
			if d > 125: _press(tw)
			elif d < 80: _press(aw)
			if d < 130 and ps.t <= 0:
				ps.t = .45 + randf() * .25
				_press("kp")
		"turtle":
			if threat or (d < 150 and randf() < .02): ps.plan = "block"; ps.t = .35
			var whiff: bool = o.atk != "" and not o.hit_done and o.t > o.A.get("a1", .3)
			if whiff and d < 110: _press("pp")
			elif ps.plan == "block" and ps.t > 0: _press("b")
			elif d > 170: _press(tw)
			elif ps.t <= 0:
				ps.t = .5 + randf() * .4
				ps.plan = "block" if randf() < .6 else ""
				if d < 95 and randf() < .5: _press("kp")
		"jumper":
			if d > 200: _press(tw)
			elif p.y >= 0 and ps.t <= 0:
				ps.t = .7 + randf() * .4
				_press(tw); _press("up")
			if p.y < -40 and d < 130: _press("kp")
			if p.y >= 0 and d < 80 and randf() < .1: _press("pp")
		"rusher":
			if p.en >= 100 and d < 200: _press("sp")
			if d > 80: _press(tw)
			elif ps.t <= 0:
				ps.t = .12 + randf() * .1
				_press("pp" if randf() < .55 else "kp")
			if threat and randf() < .3: held.erase(tw); _press("b")
		"grabber":
			if threat: _press("b")
			elif d > 70: _press(tw)
			elif ps.t <= 0:
				ps.t = .35 + randf() * .2
				_press("gb" if p.grab_cd <= 0 else ("pp" if randf() < .6 else "kp"))
	if p.ul >= 100 and d < 250 and randf() < .02: _press("ul")
	if game.cut != null and game.cut.a == p: _press("pp")
	var I := {l=held.has("l"), r=held.has("r"), b=held.has("b"), up=held.has("up") and not prev.has("up"),
		bs=held.has("b") and not prev.has("b"), pp=held.has("pp") and not prev.has("pp"), kp=held.has("kp") and not prev.has("kp"),
		sp=held.has("sp") and not prev.has("sp"), ul=held.has("ul") and not prev.has("ul"), q=false,
		gb=held.has("gb") and not prev.has("gb"), fin=false, mx=false}
	prev = held.duplicate()
	if I.l and I.r: I.l = false
	return I

# ---------------------------------------------------------------- reporting
func _tally(opp: String, res: Dictionary) -> void:
	var e: Dictionary = block.get(opp, {n=0, w=0.0, dealt=0.0, taken=0.0})
	e.n += 1
	e.w += 1.0 if res.w == 1 else (.5 if res.w < 0 else 0.0)
	e.dealt += res.dealt; e.taken += res.taken
	block[opp] = e

func _report_block(n: int) -> void:
	var tw := 0.0; var tn := 0; var td := 0.0; var tt := 0.0
	var parts := []
	for opp in OPPS:
		if not block.has(opp): continue
		var e: Dictionary = block[opp]
		tw += e.w; tn += e.n; td += e.dealt; tt += e.taken
		parts.append("%s %.0f%%" % [opp, 100.0 * e.w / e.n])
	var row := {rounds=n, win=snappedf(tw / maxf(1, tn), .01), ratio=snappedf(td / maxf(1.0, tt), .01),
		mistakes=learner.mistakes, corrected=learner.corrected, replay=learner.replay.size()}
	curve.append(row)
	print("[%4d] win %.0f%%  dmg ratio %.2f  mistakes %d  corrected %d  (%s)  %ds" % [n, 100 * row.win, row.ratio, learner.mistakes, learner.corrected, ", ".join(parts), (Time.get_ticks_msec() - t_start) / 1000])
	block = {}

func _save(out: String, report: Dictionary, rounds: int) -> void:
	# rounds = training rounds only; evaluation rounds (learning off) are not counted
	var meta := {diff=int(opt.get("diff", "1")), train_diff=int(opt.get("train_diff", opt.get("diff", "1"))), level=opt.get("level", ""), rounds=rounds, trained_rounds=rounds, layers=Brain.LAYERS, params=learner.net.n_params(),
		samples=learner.net.samples, opponents=OPPS, curve=curve, mistakes=learner.mistakes, corrected=learner.corrected,
		note="win = rounds won by the bot (draw = half), ratio = damage dealt / taken; trained in the game engine by tools/train_nn.gd"}
	for k in report: meta[k] = report[k]
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({net=learner.net.to_dict(), meta=meta}))
	f.close()
