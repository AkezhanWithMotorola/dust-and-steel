extends SceneTree
## Trains the bot's neural network in real fights inside the game (no simulator): the same fighters, attacks,
## physics, arenas and reflexes as in play. The game is stepped many times per frame with drawing switched off.
##
## The bot (fighter 2, normal difficulty) fights in turn:
##   classic  - the old hand-written bot (rules + Q-table),
##   self     - a frozen copy of its own network, refreshed every 60 rounds (self-play),
##   masher, kicker, turtle, jumper, rusher, grabber, mixed - scripted player styles with human-like reaction times,
##   persona - a player with a character drawn at random every round (reaction time, favourite range, attack
##             speed, punches / kicks / grabs / jumps, blocking, backing off, combos, Specials), who changes mood mid-round.
## The rivals vary too: the hand-written bot plays at a random level, "self" is one of up to 8 older copies.
## With vary, the bot itself plays every round with different reflexes and exploration (Easy / Medium / Hard).
## Every answer it gives is judged 0.9 s later (damage dealt minus taken) and every tactic at its end and at the end
## of the round; the network learns by backpropagation with a replay memory.
##
## Run:  godot --headless --path . -s tools/train_nn.gd -- rounds=600 [fresh] [eval=40] [out=res://ai/net.json] [seed=1] [diff=1] [level=]
##   diff=N  the bot's reflexes (0 easy, 1 medium, 2 the AI): evaluation runs with them; level= is stored in the report
##   train_diff=N  reflexes while learning, if different (Medium's 12 % exploration teaches the AI more than its own 4 %)
## The shipped networks: Bot Easy  rounds=600 diff=0 out=res://ai/net_easy.json, Bot Medium  rounds=800 diff=1
## out=res://ai/net_medium.json. Continue the current AI with tools/train_timed.py.
##   fresh   start from random weights (otherwise continue from the out file)
##   eval=N  before and after training, N rounds per opponent with learning off: the network and the classic bot
##   workers=W worker=K sync=DIR sync_every=R  W copies of the game train in parallel (one per CPU core); every R
##           rounds each writes its weights to DIR, waits for the others and continues from their average.
##           Worker 0 evaluates and writes the out file; rounds= counts all workers together.
##   start_from=FILE  continue from this network instead of the out file
##   eval_only eval=N report=FILE [with_classic]  only measure the network, write the results as JSON
##   lr=X    learning rate (default the game's own, 0.002); tools/train_long.sh lowers it as training goes on
##   prev_rounds=N  the network was already trained on N rounds (continuing): stored rounds = N + this run
##   log=FILE  write every tick of the fights for tools/train_spacing.py;  spacing=0  play without the spacing model
##   vs=A,B  evaluate against these opponents only
##   fast    skip purely visual effects (particles, pop-ups, sounds) while training
## Output: the weights and a training report (learning curve, evaluation) in the out file.

const Fighter := preload("res://scripts/fighter.gd")
const D := preload("res://scripts/data.gd")
const NN := preload("res://scripts/nn.gd")
const Spacing := preload("res://scripts/spacing.gd")
var Brain                        # scripts/ai.gd, loaded once the autoloads exist

const OPPS := ["classic", "self", "masher", "kicker", "turtle", "jumper", "rusher", "grabber", "mixed", "persona"]
## Training order: the hand-written bot and the network's own older self (the hardest rivals) come up more often.
const SCHED := ["classic", "self", "masher", "classic", "kicker", "jumper", "self", "rusher", "classic", "grabber", "turtle", "mixed"]
## With vary: random characters take a third of the rounds, the rest as above.
const SCHED_VARY := ["classic", "persona", "self", "masher", "persona", "classic", "kicker", "persona", "jumper", "self",
	"persona", "rusher", "classic", "persona", "grabber", "self", "persona", "turtle", "mixed", "persona"]
const STYLES := ["masher", "kicker", "turtle", "jumper", "rusher", "grabber"]
const DT := 1.0 / 60.0
const ROUND_CAP := 150.0         # safety limit, including hitstop and clashes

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
var pers := {}                   # the current persona's character
var p1_diff := 1                 # the hand-written rival's level this round
var self_pool := []              # older copies of the network for self-play
var learn_diff := 1
var evaluating := false
var workers := 1
var worker := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=")
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	workers = int(opt.get("workers", "1"))
	worker = int(opt.get("worker", "0"))
	seed(int(opt.get("seed", "1")) + worker * 7919)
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
	game.sim_fast = opt.has("fast")
	if opt.has("log"): log_f = FileAccess.open(opt.log, FileAccess.WRITE)
	if opt.has("spacing"): Spacing.enabled = opt.spacing != "0"   # spacing=0: measure the bot without its spacing model
	t_start = Time.get_ticks_msec()
	var out: String = opt.get("out", "res://ai/net.json")
	learner = Brain.new(false)
	learner.no_save = true
	learner.lr = float(opt.get("lr", str(Brain.LR)))
	if opt.has("fresh"):
		learner.net = NN.new(Brain.LAYERS)
		learner.net.init_random(Brain.LAYERS, int(opt.get("seed", "1")))
		learner.nn_rounds = 0
	elif FileAccess.file_exists(opt.get("start_from", out)):
		learner.net.from_dict(JSON.parse_string(FileAccess.get_file_as_string(opt.get("start_from", out))).get("net", {}))
	if opt.has("mirror"):
		learner.use_net = false   # check of the bench: the classic bot on both sides should come out even
	classic = Brain.new(false)
	classic.use_net = false
	classic.no_save = true
	sparring = Brain.new(false)
	sparring.no_save = true
	sparring.frozen = true
	sparring.net = learner.net.copy()
	var ev_n := int(opt.get("eval", "0")) if worker == 0 else 0
	var report := {}
	if opt.has("eval_only"):
		# just measure the network (learning off) and write the result as JSON
		game.diff = int(opt.get("diff", "1"))
		var res := {net=await _evaluate(learner, ev_n)}
		if opt.has("with_classic"): res["classic"] = await _evaluate(classic, ev_n)
		var rf := FileAccess.open(opt.get("report", "user://eval.json"), FileAccess.WRITE)
		rf.store_string(JSON.stringify(res))
		rf.close()
		print("EVAL DONE")
		quit(0)
		return
	if ev_n > 0:
		report["before_net"] = await _evaluate(learner, ev_n)
		report["before_classic"] = await _evaluate(classic, ev_n)
	var total := int(opt.get("rounds", "300"))
	var mine: int = total / workers   # this worker's share
	var sync_every := int(opt.get("sync_every", "100"))
	learner.frozen = false
	game.brain = learner
	var play_diff: int = game.diff
	learn_diff = int(opt.get("train_diff", str(play_diff)))   # training may explore more than the level plays
	game.diff = learn_diff
	var sched: Array = SCHED_VARY if opt.has("vary") else SCHED
	var epoch := 0
	print("TRAIN BEGIN")
	for r in mine:
		round_i = r
		if r % 60 == 0:
			self_pool.append(learner.net.copy())   # self-play: fight the network as it was a while ago
			if self_pool.size() > 8: self_pool.pop_front()
		sparring.net = self_pool[randi() % self_pool.size()] if opt.has("vary") else self_pool[-1]
		if opt.has("vary"):
			# the bot behaves differently from round to round: cautious, normal or sharp reflexes and exploration
			var x := randf()
			game.diff = 0 if x < .2 else (2 if x > .8 else 1)
		var opp: String = sched[r % sched.size()] if not opt.has("only") else opt.only
		var res := await _round(opp, learner)
		_tally(opp, res)
		if (r + 1) % 45 == 0 and worker == 0:
			_report_block((r + 1) * workers)
		if workers > 1 and (r + 1) % sync_every == 0:
			epoch += 1
			_sync(epoch)
		if (r + 1) % 150 == 0 and worker == 0:
			_save(out, report, (r + 1) * workers)
	if workers > 1 and mine % sync_every != 0:
		epoch += 1
		_sync(epoch)
	total = mine * workers
	if worker != 0:
		print("WORKER %d DONE rounds=%d time=%ds" % [worker, mine, (Time.get_ticks_msec() - t_start) / 1000])
		quit(0)
		return
	game.diff = play_diff
	if ev_n > 0:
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
	evaluating = true
	var eval_seed := int(opt.get("eval_seed", "4242"))
	var out := {}
	for opp in OPPS:
		if opp == "self" or (opt.has("vs") and not opp in opt.vs.split(",")): continue
		if opp == "classic" and b == classic: continue
		var w := 0.0; var dealt := 0.0; var taken := 0.0
		for i in n:
			# One seed per duel keeps the next matchup independent of fight length.
			seed(eval_seed * 100000 + OPPS.find(opp) * 10000 + i)
			game.F[0].ul = 0.0
			game.F[1].ul = 0.0
			game.clk = 0.0
			game.now = 0.0
			game.last_fall = -1
			game.last_corner = -1
			b.stm_reset()
			b.ng = {}
			b.hist = "--"
			var res := await _round(opp, b)
			if res.w == 1: w += 1.0
			elif res.w < 0: w += .5
			dealt += res.dealt; taken += res.taken
		out[opp] = {points=w, rounds=n, win=w / n, ratio=snappedf(dealt / maxf(1.0, taken), .01), dealt=snappedf(dealt / n, .1), taken=snappedf(taken / n, .1)}
		print("  eval %s vs %s: win %.2f  damage ratio %.2f" % ["net" if b.use_net else "classic", opp, w / n, dealt / maxf(1.0, taken)])
	b.frozen = keep_frozen
	evaluating = false
	seed(int(opt.get("seed", "1")) + worker * 7919 + Time.get_ticks_msec())
	return out

## One round. Returns {w: winner index or -1, dealt, taken} from the bot's side.
func _round(opp: String, bot) -> Dictionary:
	style = opp
	mix_style = STYLES[randi() % STYLES.size()]
	ps = {t=0.0, plan="", react=0.0, mix_t=0.0}
	pers = _new_persona()
	p1_diff = randi() % 3 if opt.has("vary") and not evaluating else game.diff
	held = {}; prev = {}
	var p1_pool: Array = D.roster(0)
	var p2_pool: Array = D.roster(1)
	game.sel = [p1_pool[randi() % p1_pool.size()], p2_pool[randi() % p2_pool.size()]]
	var maps := ["canyon", "snow", "bamboo", "port", "beach", "steppe", "grotto"]
	game.match_map = maps[randi() % maps.size()]
	game.round_n = 1 + randi() % 3
	game.boss_fight = false; game.coop = false; game.mp_playing = false
	game.ph = "fight"
	game.wins = [0, 0]
	game.bunty = 0
	game.boss_seen = true
	game.sea.new_match()
	game.sea.ship.at = 999.0  # stay in the duel during training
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
	log_round += 1
	var steps := 0
	while game.ph in ["fight", "clash"] and t_round < ROUND_CAP:
		_tick()
		steps += 1
		if steps % 400 == 0:
			await process_frame
	if game.ph == "revive":
		# the player would be offered a revive; decline it so the round really ends and the bot learns the win
		game.decline_revive()
	if game.ph != "end":
		push_error("Incomplete round: " + game.ph)
		quit(1)
		return {w=-1, dealt=0., taken=0.}
	var w: int = game.round_winner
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
	if log_f != null: _log_tick()

## log=FILE: every tick of every fight as 32-bit floats, for tools/train_spacing.py. A row:
##   round, tick, then for each fighter x, y, face, open (hurt or in the recovery of a missed strike), striking,
##   strike time, active from, active to, reach; then three flying things: x, whose (-1: none).
var log_f: FileAccess = null
var log_round := 0
var log_tick := 0
func _log_tick() -> void:
	log_tick += 1
	if game.ph != "fight" or game.cut != null or game.grab != null or game.fin != null: return
	var row := PackedFloat32Array([log_round, log_tick])
	for f in game.F:
		row.append_array(Spacing.look(f))
	for k in 3:
		var q = game.proj[k] if k < game.proj.size() else null
		row.append(float(q.x) if q != null else 0.0)
		row.append(float(q.owner) if q != null else -1.0)
	log_f.store_buffer(row.to_byte_array())

# ---------------------------------------------------------------- parallel workers
## Writes this worker's weights for `epoch`, waits for every worker's, and continues from their average.
func _sync(epoch: int) -> void:
	var dir: String = opt.get("sync", "user://sync")
	DirAccess.make_dir_recursive_absolute(dir)
	var mine_f := "%s/w%d_e%d.json" % [dir, worker, epoch]
	var f := FileAccess.open(mine_f + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify(learner.net.to_dict()))
	f.close()
	DirAccess.rename_absolute(mine_f + ".tmp", mine_f)
	var t0 := Time.get_ticks_msec()
	var files := []
	while true:
		files = []
		for k in workers:
			var fk := "%s/w%d_e%d.json" % [dir, k, epoch]
			if FileAccess.file_exists(fk): files.append(fk)
		if files.size() == workers or Time.get_ticks_msec() - t0 > 600000:
			break
		OS.delay_msec(100)
	var nets := []
	for fk in files:
		var n = NN.new(Brain.LAYERS)
		if n.from_dict(JSON.parse_string(FileAccess.get_file_as_string(fk))): nets.append(n)
	if nets.size() != workers:
		push_error("Missing weights")
		quit(1)
		return
	for l in learner.net.W.size():
		var w: PackedFloat32Array = learner.net.W[l]
		var b: PackedFloat32Array = learner.net.B[l]
		for i in w.size():
			var v := 0.0
			for n in nets: v += n.W[l][i]
			w[i] = v / nets.size()
		for i in b.size():
			var v := 0.0
			for n in nets: v += n.B[l][i]
			b[i] = v / nets.size()
	# the file two epochs back is no longer read by anyone
	if epoch >= 3: DirAccess.remove_absolute("%s/w%d_e%d.json" % [dir, worker, epoch - 2])

# ---------------------------------------------------------------- personas
## A random player character: how fast it reacts, where it likes to stand, what it likes to throw, how it defends.
func _new_persona() -> Dictionary:
	return {react=randf_range(.1, .45), range=randf_range(60.0, 170.0), gap=randf_range(.12, .65),
		kick=randf(), grab=randf() * .3, jump=randf() * .35, block=randf() * .85, punish=randf(),
		back=randf() * .45, combo=1 + randi() % 4, special=randf(), swing=randf() * .25, left=0}

func _persona_input(dt: float, p, o, d: float, tw: String, aw: String) -> void:
	var P: Dictionary = pers
	if randf() < P.swing * dt:
		pers = _new_persona()   # changes its mind mid-round
		P = pers
	if o.atk != "" and o.t < .05: ps.react = P.react * randf_range(.8, 1.25)
	ps.react -= dt
	var threat: bool = o.atk != "" and ps.react <= 0 and d < 150 and o.t < o.A.get("a1", .3)
	if threat and ps.get("dec", -1.0) != o.t:
		ps.dec = o.t
		ps.def = "block" if randf() < P.block else ("back" if randf() < P.back else ("jump" if randf() < P.jump else ""))
	if not threat: ps.def = ""
	match ps.get("def", ""):
		"block": _press("b"); return
		"back": _press(aw); return
		"jump":
			if p.y >= 0: _press("up")
			_press(aw)
			return
	var whiff: bool = o.atk != "" and not o.hit_done and o.t > o.A.get("a1", .3)
	if whiff and d < 115 and randf() < P.punish * dt * 20: _press("pp"); return
	if p.en >= 100 and d < 260 and randf() < P.special * dt * 2: _press("sp"); return
	if d > P.range + 25: _press(tw)
	elif d < P.range - 35 and randf() < P.back: _press(aw)
	ps.t -= dt
	if ps.t <= 0 and d < P.range + 40:
		if P.left <= 0: P.left = P.combo
		P.left -= 1
		ps.t = .1 + randf() * .08 if P.left > 0 else P.gap * randf_range(.7, 1.4)
		var x := randf()
		if x < P.grab and p.grab_cd <= 0 and d < 90: _press("gb")
		elif x < P.grab + P.jump * .5 and p.y >= 0: _press(tw); _press("up"); ps.air = true
		elif randf() < P.kick: _press("kp")
		else: _press("pp")
	if ps.get("air", false) and p.y < -40 and d < 140: _press("kp"); ps.air = false

# ---------------------------------------------------------------- fighter 1
func _p1_input(dt: float) -> Dictionary:
	if p1_brain != null:
		# another bot plays fighter 1 with its own memory and its own brain
		var keep_ai = game.ai
		var keep_brain = game.brain
		var keep_diff: int = game.diff
		game.ai = p1_ai
		game.brain = p1_brain
		if p1_brain == classic: game.diff = p1_diff
		var I: Dictionary = game.ai_input(game.F[0], game.F[1], dt)
		game.ai = keep_ai
		game.brain = keep_brain
		game.diff = keep_diff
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
		"persona":
			_persona_input(dt, p, o, d, tw, aw)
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
	var meta := {diff=int(opt.get("diff", "1")), train_diff=int(opt.get("train_diff", opt.get("diff", "1"))), level=opt.get("level", ""), rounds=int(opt.get("prev_rounds", "0")) + rounds, trained_rounds=rounds, prev_rounds=int(opt.get("prev_rounds", "0")), layers=Brain.LAYERS, params=learner.net.n_params(), workers=workers, vary=opt.has("vary"), start=opt.get("start", "fresh" if opt.has("fresh") else "previous network"),
		samples=learner.net.samples, opponents=OPPS, curve=curve, mistakes=learner.mistakes, corrected=learner.corrected,
		note="win = rounds won by the bot (draw = half), ratio = damage dealt / taken; trained in the game engine by tools/train_nn.gd"}
	for k in report: meta[k] = report[k]
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({net=learner.net.to_dict(), meta=meta}))
	f.close()
