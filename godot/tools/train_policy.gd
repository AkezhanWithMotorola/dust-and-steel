extends "res://scripts/game.gd"
## godot --headless tools/train_policy.tscn -- train
## godot --headless tools/train_policy.tscn -- evaluate
## Run the actual duel step without rendering, matchmaking, rewards or profile writes.
const DT := 1.0 / 60.0
const STYLES := ["masher", "kicker", "turtle", "jumper", "rusher", "mixed"]
const TRAIN_SEED := 73001
const TEST_SEED := 91001
const ROUNDS := 1000
const TEST_ROUNDS := 240

class Learner extends Brain:
	var training := false
	var sample := []
	var replay := []
	var updates := 0
	var rng := RandomNumberGenerator.new()

	func _init() -> void:
		super(false)

	func initialize_weights() -> void:
		rng.seed = TRAIN_SEED
		training = true
		policy = {version=1, responses=RESP, hidden=[], output=[]}
		for i in HIDDEN:
			var row := []
			for j in INPUTS: row.append(rng.randf_range(-.35, .35))
			row.append(0.0)
			policy.hidden.append(row)
		for r in RESP:
			var row := []
			row.resize(policy.hidden.size() + 1)
			row.fill(0.0)
			policy.output.append(row)

	func save() -> void:
		pass

	func choose(pr: Dictionary, eps: float, allowed: Callable, x: Array) -> String:
		sample = x
		return super(pr, maxf(eps, .48 - .35 * games / ROUNDS) if training else eps, allowed, x)

	func reward(pred_p: Dictionary, resp: String, r: float, alpha: float) -> void:
		super(pred_p, resp, r, alpha)
		if not training: return
		var event := [sample, RESP.find(resp), r]
		if replay.size() < 2048: replay.append(event)
		else: replay[updates % replay.size()] = event
		updates += 1
		fit(event)
		for i in 3: fit(replay[rng.randi_range(0, replay.size() - 1)])

	# Backpropagate the observed health swing through the chosen action only.
	func fit(event: Array) -> void:
		var x: Array = event[0]
		var h := activate(x)
		var out: Array = policy.output[event[1]]
		var rate := .018 / (1.0 + updates / 4000.0)
		var step_size := rate * clampf(event[2] - dot(out, h), -1.5, 1.5)
		for i in h.size():
			var delta: float = step_size * out[i] * (1.0 - h[i] * h[i])
			var row: Array = policy.hidden[i]
			for j in x.size(): row[j] += delta * x[j]
			row[-1] += delta
			out[i] += step_size * h[i]
		out[-1] += step_size

var style := ""
var hold := ""
var decision := 0.0
var opponent := RandomNumberGenerator.new()

func _ready() -> void:
	set_process(false)
	Haptics.enabled = false
	sea = Sea.new(self)
	var args := OS.get_cmdline_user_args()
	if args == PackedStringArray(["train"]):
		brain = Learner.new()
		brain.initialize_weights()
		var result := run_duels(ROUNDS, TRAIN_SEED)
		if result.is_empty() or brain.updates == 0:
			get_tree().quit(1)
			return
		brain.policy.meta = {rounds=ROUNDS, seed=TRAIN_SEED, hz=60, styles=STYLES,
			decisions=brain.updates, results=result}
		if not Brain.valid_policy(brain.policy):
			get_tree().quit(1)
			return
		var file := FileAccess.open(Brain.POLICY, FileAccess.WRITE)
		if not file:
			get_tree().quit(1)
			return
		file.store_line(JSON.stringify(brain.policy, "", true, true))
		file.close()
		print("TRAINED ", brain.policy.meta)
	elif args == PackedStringArray(["evaluate"]):
		for variant in ["table", "neural"]:
			brain = Learner.new()
			if variant == "table": brain.policy = {}
			elif brain.policy.is_empty():
				get_tree().quit(1)
				return
			var result := run_duels(TEST_ROUNDS, TEST_SEED)
			if result.is_empty():
				get_tree().quit(1)
				return
			print(variant, " ", result)
	else:
		push_error("Specify -- train or -- evaluate")
		get_tree().quit(1)
		return
	get_tree().quit()

func run_duels(count: int, base: int) -> Dictionary:
	var result := {wins=0, losses=0, draws=0, frames=0}
	var arenas: Array = D.MAP_IDS + ["ship"]
	var heroes: Array = D.roster(0)
	var rivals: Array = D.roster(1)
	for i in count:
		seed(base + i)
		opponent.seed = base + i
		style = STYLES[i % STYLES.size()]
		hold = ""
		decision = 0.0
		now = 0.0
		clk = 0.0
		diff = 1 if i % 5 < 3 else 2
		sel = [heroes.pick_random(), rivals.pick_random()]
		match_map = arenas.pick_random()
		sea.new_match()
		sea.ship.at = 999.0 # train the beach and deck separately
		ph = "intro"
		round_n = 1
		wins = [0, 0]
		start_round()
		_upd_day()
		brain.new_match()
		ph = "fight"
		for frame in 6000:
			now += DT
			step(DT)
			result.frames += 1
			if ph == "end": break
		if ph != "end":
			push_error("Incomplete duel %d, phase %s" % [i, ph])
			return {}
		if round_winner < 0: result.draws += 1
		elif round_winner == 1: result.wins += 1
		else: result.losses += 1
		if (i + 1) % 100 == 0: print(i + 1, " duels ", result)
	return result

func _read_input() -> Dictionary:
	var input := _empty_input()
	var p = F[0]
	var b = F[1]
	var toward := "r" if p.x < b.x else "l"
	var d := absf(p.x - b.x)
	decision -= DT
	if p.st == "hurt":
		hold = ""
		input.bs = p.chain >= 2 and opponent.randf() < .08
	elif decision <= 0:
		decision = opponent.randf_range(.14, .32)
		hold = ""
		var roll := opponent.randf()
		if p.en >= 100 and d < 185: input.sp = true
		elif d > 108 and p.thr != null: input.pp = true
		elif style == "jumper" and p.y >= 0 and roll < .5:
			hold = toward
			input.up = true
		elif d > 110: hold = toward
		elif style == "turtle" and roll < .67: hold = "b"
		elif style == "rusher" and d < 90 and p.grab_cd <= 0: input.gb = true
		elif style == "mixed" and roll < .15: hold = "l" if toward == "r" else "r"
		elif style == "mixed" and roll < .32: hold = "b"
		elif style == "kicker" or (style != "masher" and roll < .52): input.kp = true
		else: input.pp = true
	if hold != "": input[hold] = true
	return input

func add_bunty(_n: int, _f = null) -> void:
	pass

func _arena_mood(_w: int) -> void:
	pass

func sfx(_k: String, _src = null, _db := 0.0) -> void:
	pass
