extends RefCounted
## Learning bot.
## 1) Player model: back-off n-gram (orders 2/1/0) over the player's actions, split by distance
##    (near / mid / far). Counts decay between matches so the bot follows changing habits.
## 2) Response policy: Q-table Q[predicted action][response] -> expected (damage dealt - taken).
##    Starts from res://ai/brain.json (pre-trained offline by tools/train_bot.py against
##    six player styles) and keeps learning online from real fights.
## 3) Watching multiplayer: while two people fight each other, the bot quietly takes notes on both:
##    their habits feed the player model (each person with their own history), and every time one
##    answers the other's move, the damage that answer earned trains the response policy.
## 4) Neural network (scripts/nn.gd): 40 input neurons -> 32 -> 16 hidden neurons (tanh) -> 14 outputs.
##    The input layer reads the fight (distance, health, energy, time, what the enemy is doing, the wall,
##    the player model's guess of the next move, short-term memory, the current tactic). Outputs 0-8 value the
##    nine answers (RESP), outputs 9-13 value the five tactics (TACTICS). Starts from res://ai/net.json, trained
##    by tools/train_nn.gd in real fights inside the game, and keeps learning from every fight.
## 5) Memory. Short-term (this match only, `stm`): the enemy's last moves, how the last answers went, and the
##    mistakes made: an answer that just cost health is held back in that situation for a while.
##    Long-term (saved): the network's weights, a replay memory of past situations and what each answer earned
##    (it is relearned a little at every decision, so old lessons are not forgotten), and the player model.
## 6) Mistakes: the bot does not always pick its best answer (more often on Easy). Every answer is judged by the
##    damage dealt minus taken in the next 0.9 s, and the network is corrected right away.
## 7) Levels. The menu offers the Bot (Easy or Medium) or the AI. Each level has its own network, trained by
##    tools/train_nn.gd for a different number of fights (LEVELS), and its own memory file.
## Everything is saved to user://bot_memory.json (the AI) or user://bot_memory_<level>.json.

const ACTS := ["p", "k", "b", "j", "s", "a", "r", "g"]
const RESP := ["block", "back", "punch", "kick", "antiair", "special", "grab", "bait", "rush"]
const PRETRAINED := "res://ai/brain.json"
const PRE_NET := "res://ai/net.json"
## The opponent levels: the network each starts from, how many fights it was trained on, its reflexes (game DIFF).
const LEVELS := {
	"easy": {net="res://ai/net_easy.json", mem="user://bot_memory_easy.json", fights=600, diff=0},
	"medium": {net="res://ai/net_medium.json", mem="user://bot_memory_medium.json", fights=800, diff=1},
	"ai": {net="res://ai/net.json", mem="user://bot_memory.json", fights=4232738, diff=2},
}
const NN := preload("res://scripts/nn.gd")
const TACTICS := ["pressure", "counter", "zone", "bait", "grapple"]
const N_IN := 40
const LAYERS := [N_IN, 32, 16, 14]     # input layer, two hidden layers, output layer (9 answers + 5 tactics)
const REPLAY_MAX := 3000
const REPLAY_SAVE := 500
const LR := .002
var lr := LR               # learning rate (long training lowers it step by step)
## Each tactic leans on some answers and changes the reflexes (see game.gd ai_input).
const TAC_BIAS := {
	"pressure": {rush=.3, punch=.15, kick=.15, back=-.3, block=-.1},
	"counter": {block=.3, bait=.15, back=.1, rush=-.2},
	"zone": {back=.3, kick=.15, special=.15, rush=-.3, grab=-.3},
	"bait": {bait=.35, back=.1, punch=-.05},
	"grapple": {grab=.45, rush=.15, block=-.1},
}
const TAC_MOD := {
	"pressure": {agg=1.3, blk=.8, iv=.8, punish=1.0},
	"counter": {agg=.8, blk=1.35, iv=1.05, punish=1.4},
	"zone": {agg=.9, blk=1.0, iv=1.0, punish=1.0},
	"bait": {agg=.9, blk=1.1, iv=1.0, punish=1.35},
	"grapple": {agg=1.1, blk=.9, iv=.9, punish=1.0},
}

var ng = {}        # context -> {act: count}
var prior = {}     # distance -> {act: count}  (from training: a "typical player")
var q = {}         # act -> {resp: value}
var hist = "--"
var hit = 0
var tot = 0
var games = 0
var trained_rounds = 0
var hists = {}     # watched players' own action histories (multiplayer)
var watched = 0    # moves seen in multiplayer matches
var lessons = 0    # answers learned from multiplayer
var _obs = {}      # per watched side: {a, t, hp_self, hp_other, resp}
# --- neural network and memory
var net                    # NN: the bot's network (long-term memory: its weights)
var use_net := true        # false: the classic hand-written decisions (training and comparisons)
var frozen := false        # true: decides with its network but does not learn (a sparring copy, evaluation)
var replay: Array = []     # long-term memory: [inputs (Array), output neuron, reward]
var stm := {}              # short-term memory, this match only
var mistakes := 0          # answers that cost health (all time)
var corrected := 0         # times short-term memory stopped the bot repeating a mistake
var nn_rounds := 0         # rounds the network has fought (training included)
var train_meta := {}       # from the level's network file: how it was trained
var level := "ai"          # easy / medium (the Bot) or ai
var mem_path := "user://bot_memory.json"

func _init(load_mem := true, lvl := "ai") -> void:
	level = lvl if LEVELS.has(lvl) else "ai"
	mem_path = LEVELS[level].mem
	var pre = Save.load_json(PRETRAINED)
	q = pre.get("q", {})
	prior = pre.get("prior", {})
	trained_rounds = int(pre.get("meta", {}).get("rounds", 0))
	for a in ACTS:
		if not q.has(a):
			q[a] = {}
		for r in RESP:
			if not q[a].has(r):
				q[a][r] = 0.0
	net = NN.new(LAYERS)
	var pn = Save.load_json(LEVELS[level].net)
	if net.from_dict(pn.get("net", {})):
		train_meta = pn.get("meta", {})
		nn_rounds = int(train_meta.get("rounds", 0))
	stm_reset()
	if not load_mem:
		return
	_load_memory(Save.load_json(mem_path))

static func _finite(v) -> bool:
	return (v is int or v is float) and is_finite(float(v))

static func _count(v) -> int:
	return int(clampf(float(v), 0.0, 1000000000.0)) if _finite(v) else 0

func _load_memory(m: Dictionary) -> void:
	if not _finite(m.get("v")) or not m.v in [2, 3]: return
	# Verify learned tables before merging with the bundled defaults.
	var checked := validate({v=MODEL_V, ng=m.get("ng", {}), q=m.get("q", q)})
	if checked.ok:
		ng = checked.model.ng
		for a in checked.model.q: q[a].merge(checked.model.q[a], true)
	if m.get("hist") is String and m.hist.length() == 2 and _ctx_ok(m.hist + "|n"): hist = m.hist
	hit = _count(m.get("hit"))
	tot = _count(m.get("tot"))
	games = _count(m.get("games"))
	watched = _count(m.get("watched"))
	lessons = _count(m.get("lessons"))
	if m.v != 3: return
	if m.get("net_id") is String and m.net_id == net_id():
		net.from_dict(m.get("net", {}))
	mistakes = _count(m.get("mistakes"))
	corrected = _count(m.get("corrected"))
	nn_rounds = maxi(nn_rounds, _count(m.get("nn_rounds")))
	if not m.get("replay") is Array: return
	for e in m.replay.slice(maxi(0, m.replay.size() - REPLAY_SAVE)):
		if not e is Array or e.size() != 3 or not e[0] is Array or e[0].size() != N_IN: continue
		if not _finite(e[1]) or not _finite(e[2]) or e[1] < 0 or e[1] >= LAYERS[-1] or floor(e[1]) != e[1]: continue
		if not e[0].all(func(v): return _finite(v) and absf(v) <= 100.0): continue
		replay.append([e[0], int(e[1]), clampf(e[2], -3.0, 3.0)])

var no_save := false       # training: keep the player's memory file out of it

## Which shipped network the saved weights grew from (a retrained network replaces older learned weights).
func net_id() -> String:
	return "%s:%d:%d" % [level, int(train_meta.get("rounds", 0)), int(train_meta.get("samples", 0))]

func save() -> void:
	if no_save:
		return
	var rp := []
	for e in replay.slice(maxi(0, replay.size() - REPLAY_SAVE)):
		rp.append([_r3(e[0]), e[1], snappedf(e[2], .001)])
	Save.save_json(mem_path, {v=3, net_id=net_id(), level=level, ng=ng, hist=hist, hit=hit, tot=tot, games=games, q=q, watched=watched, lessons=lessons,
		net=net.to_dict(), replay=rp, mistakes=mistakes, corrected=corrected, nn_rounds=nn_rounds})

static func _r3(a) -> Array:
	var o := []
	for v in a: o.append(snappedf(float(v), .001))
	return o

func reset() -> void:
	ng = {}
	hist = "--"
	hit = 0
	tot = 0
	games = 0
	watched = 0
	lessons = 0
	hists = {}
	_obs = {}
	var pre = Save.load_json(PRETRAINED)
	q = pre.get("q", q)
	net = NN.new(LAYERS)
	net.from_dict(Save.load_json(LEVELS[level].net).get("net", {}))
	replay = []
	mistakes = 0; corrected = 0
	stm_reset()
	save()

## Called at match start: older habits weigh less.
func new_match() -> void:
	games += 1
	stm_reset()
	for key in ng:
		for a in ng[key]:
			ng[key][a] = float(ng[key][a]) * 0.85

static func dist_bucket(d: float) -> String:
	return "n" if d < 130.0 else ("m" if d < 260.0 else "f")

func _table_probs(t: Dictionary) -> Dictionary:
	var total = 0.0
	for a in t:
		total += float(t[a])
	var out = {}
	if total <= 0.0:
		return out
	for a in t:
		out[a] = float(t[a]) / total
	out["_n"] = total
	return out

## Returns {p: {act: prob}, best: act, conf: prob} or {} if the bot knows too little.
func predict(dist: String) -> Dictionary:
	var layers = [
		[_table_probs(ng.get(hist + "|" + dist, {})), 3.0],
		[_table_probs(ng.get(hist.substr(1) + "|" + dist, {})), 1.5],
		[_table_probs(ng.get(dist, {})), 0.7],
		[_table_probs(prior.get(dist, {})), 0.25],
	]
	var mix = {}
	var wsum = 0.0
	for L in layers:
		var probs: Dictionary = L[0]
		if probs.is_empty():
			continue
		var n: float = probs["_n"]
		var w: float = L[1] * n / (n + 3.0)
		wsum += w
		for a in probs:
			if a == "_n":
				continue
			mix[a] = mix.get(a, 0.0) + probs[a] * w
	if wsum < 0.2:
		return {}
	var best = ""
	var bv = 0.0
	for a in mix:
		mix[a] /= wsum
		if mix[a] > bv:
			bv = mix[a]
			best = a
	return {p=mix, best=best, conf=bv}

## who = "" is the player facing the bot; in multiplayer each person is watched under their own name.
func learn(ev: String, dist: String, who := "") -> void:
	var h: String = hist if who == "" else hists.get(who, "--")
	if who == "":
		var pr = predict(dist)
		if not pr.is_empty() and pr.conf > 0.3:
			tot += 1
			if pr.best == ev:
				hit += 1
	for key in [h + "|" + dist, h.substr(1) + "|" + dist, dist]:
		if not ng.has(key):
			ng[key] = {}
		ng[key][ev] = float(ng[key].get(ev, 0.0)) + (1.0 if who == "" else .5)
	h = h.substr(1) + ev
	if who == "":
		stm.acts.append([stm.now, ev])   # short-term memory: what the player just did
		if stm.acts.size() > 40: stm.acts.pop_front()
	if who == "": hist = h
	else: hists[who] = h

## Which response from RESP a watched move is, when it answers the other player's move `a`.
static func as_response(a: String, ev: String) -> String:
	if a == "j" and (ev == "k" or ev == "p"): return "antiair"
	match ev:
		"p": return "punch"
		"k": return "kick"
		"b": return "block"
		"r": return "back"
		"a": return "rush"
		"g": return "grab"
		"s": return "special"
	return ""

## Multiplayer: side `who` made move `ev`. It may answer the other side's last move; it also opens a
## window in which the other side's answer is judged. hp = [own hp, other's hp] of `who`.
func watch(who: String, other: String, ev: String, dist: String, hp_self: float, hp_other: float) -> void:
	watched += 1
	learn(ev, dist, who)
	var o = _obs.get(other)
	if o != null and o.resp == "" and o.t > 0:
		o.resp = as_response(o.a, ev)
		o["by_hp"] = hp_self
		o["vs_hp"] = hp_other
	_obs[who] = {a=ev, t=.9, resp=""}

## Closes answer windows: the answer's worth is damage dealt minus damage taken by whoever answered.
## hp: {who: current hp}.
func watch_tick(dt: float, hp: Dictionary, other_of: Dictionary) -> void:
	for who in _obs.keys():
		var o = _obs[who]
		o.t -= dt
		if o.t > 0:
			continue
		if o.resp != "" and q.has(o.a):
			var by: String = other_of[who]   # the side that answered
			var dealt: float = float(o.vs_hp) - float(hp[who])
			var taken: float = float(o.by_hp) - float(hp[by])
			reward({o.a: 1.0}, o.resp, clampf((dealt - taken) / 10.0, -2.0, 2.0), .06)
			lessons += 1
		_obs.erase(who)

## Best response to a predicted distribution. eps = exploration rate.
func choose(pr: Dictionary, eps: float, allowed: Callable) -> String:
	var opts: Array = []
	for r in RESP:
		if allowed.call(r):
			opts.append(r)
	if opts.is_empty():
		return "bait"
	if randf() < eps:
		return opts[randi() % opts.size()]
	var best: String = opts[0]
	var bv = -INF
	for r in opts:
		var v = 0.0
		for a in pr.p:
			v += float(pr.p[a]) * float(q.get(a, {}).get(r, 0.0))
		v += randf() * 0.05
		if v > bv:
			bv = v
			best = r
	return best

## Online Q update with the observed outcome of a response.
func reward(pred_p: Dictionary, resp: String, r: float, alpha: float) -> void:
	for a in pred_p:
		var w: float = pred_p[a]
		if w < 0.05 or not q.has(a):
			continue
		q[a][resp] = float(q[a][resp]) + alpha * w * (r - float(q[a][resp]))

# ---------------------------------------------------------------- sharing the model (multiplayer)
## In multiplayer the host's copy of the bot is the one that trains: the guest uploads what its bot learned
## from solo fights, the host checks it and folds it in, the bot trains on the match itself, and at the end the
## host sends the trained model back. The guest checks it again and plays its next solo fights with it.
const MODEL_V := 1
const NG_MAX := 600          # habit contexts sent (the most used ones)
const Q_LIM := 5.0

## What travels: the response policy, the most used habit contexts and the counters.
func export_model() -> Dictionary:
	var keys: Array = ng.keys()
	if keys.size() > NG_MAX:
		var w := {}
		for k in keys:
			var n := 0.0
			for a in ng[k]: n += float(ng[k][a])
			w[k] = n
		keys.sort_custom(func(x, y): return w[x] > w[y])
		keys = keys.slice(0, NG_MAX)
	var ng2 := {}
	for k in keys: ng2[k] = ng[k].duplicate()
	return {v=MODEL_V, q=q.duplicate(true), ng=ng2, games=games, watched=watched, lessons=lessons, hit=hit, tot=tot, net=net.to_dict(), lvl=level}

static func _ctx_ok(k: String) -> bool:
	# "n", "pk|m", "-p|f": up to two past moves, a bar, a distance bucket
	var parts := k.split("|")
	if parts.size() > 2 or not parts[-1] in ["n", "m", "f"]:
		return false
	if parts.size() == 2:
		if parts[0].length() > 2: return false
		for ch in parts[0]:
			if ch != "-" and not ch in ACTS: return false
	return true

## Checks a model from the other device. Anything unknown is dropped, numbers are clamped.
## Returns {ok, model, cells, ctx, dropped, why}.
static func validate(m) -> Dictionary:
	var out := {ok=false, model={}, cells=0, ctx=0, dropped=0, why=""}
	if not m is Dictionary or not _finite(m.get("v")) or m.v != MODEL_V:
		out.why = "version"
		return out
	var mq = m.get("q", {})
	var mng = m.get("ng", {})
	if not mq is Dictionary or not mng is Dictionary:
		out.why = "format"
		return out
	var q2 := {}
	for a in mq:
		if not a is String or not a in ACTS or not mq[a] is Dictionary:
			out.dropped += 1
			continue
		q2[a] = {}
		for r in mq[a]:
			var v = mq[a][r]
			if not r is String or not r in RESP or not _finite(v):
				out.dropped += 1
				continue
			q2[a][r] = clampf(float(v), -Q_LIM, Q_LIM)
			out.cells += 1
	var ng2 := {}
	for k in mng:
		if not k is String or not _ctx_ok(k) or not mng[k] is Dictionary or ng2.size() >= NG_MAX:
			out.dropped += 1
			continue
		var t := {}
		for a in mng[k]:
			var c = mng[k][a]
			if a is String and a in ACTS and _finite(c) and float(c) >= 0:
				t[a] = minf(float(c), 500.0)
			else:
				out.dropped += 1
		if not t.is_empty():
			ng2[k] = t
			out.ctx += 1
	if out.cells == 0:
		out.why = "empty"
		return out
	out.ok = true
	# the network's weights travel too: same layers, every weight a finite number, or they are left out
	out.model = {q=q2, ng=ng2}
	for name in ["games", "watched", "lessons", "hit", "tot"]:
		out.model[name] = _count(m.get(name))
	if m.has("net"):
		var tmp = NN.new(LAYERS)
		var lvl = m.get("lvl", "ai")
		if lvl is String and LEVELS.has(lvl) and tmp.from_dict(m.net):
			out["net"] = true
			out.model["net"] = tmp
			out.model["lvl"] = lvl
		else:
			out.dropped += 1
	return out

## Host: folds a guest's checked model into this bot. w = how much the guest's experience counts.
func merge(m: Dictionary, w: float) -> void:
	if m.has("net") and m.get("lvl", "ai") == level:   # networks of different levels are not mixed
		# federated averaging: the host's weights move part of the way towards the guest's
		for l in net.W.size():
			for i in net.W[l].size(): net.W[l][i] = lerpf(net.W[l][i], m.net.W[l][i], w)
			for j in net.B[l].size(): net.B[l][j] = lerpf(net.B[l][j], m.net.B[l][j], w)
	for a in m.q:
		for r in m.q[a]:
			if q.has(a):
				q[a][r] = lerpf(float(q[a][r]), float(m.q[a][r]), w)
	for k in m.ng:
		if not ng.has(k): ng[k] = {}
		for a in m.ng[k]:
			ng[k][a] = float(ng[k].get(a, 0.0)) + float(m.ng[k][a]) * w

## Guest: the trained model from the host replaces the response policy; habits are blended in.
func apply_model(m: Dictionary) -> void:
	if m.has("net") and m.get("lvl", "ai") == level:
		net = m.net.copy()   # the network the host trained on this match
	for a in m.q:
		for r in m.q[a]:
			if q.has(a):
				q[a][r] = float(m.q[a][r])
	for k in m.ng:
		if not ng.has(k): ng[k] = {}
		for a in m.ng[k]:
			ng[k][a] = maxf(float(ng[k].get(a, 0.0)), float(m.ng[k][a]))
	watched = maxi(watched, int(m.watched))
	lessons = maxi(lessons, int(m.lessons))

func read_pct() -> int:
	return int(round(float(hit) / tot * 100.0)) if tot >= 6 else -1

func favourite() -> String:
	var c = {}
	for key in ng:
		if "|" in key:
			continue
		for a in ng[key]:
			c[a] = c.get(a, 0.0) + float(ng[key][a])
	var b = ""
	for a in c:
		if b == "" or c[a] > c[b]:
			b = a
	return b


# ================================================================ neural network
## Short-term memory: forgotten at the start of every match.
func stm_reset() -> void:
	stm = {now=0.0, acts=[], regret={}, ema=0.0, tac=null, k=0, last=-1}

func tick(dt: float) -> void:
	stm.now += dt

## The input layer: everything the bot looks at, scaled to about -1..1.
## c: {d, room_me, room_opp, timer, whiff, pred}
func features(f, o, c: Dictionary) -> PackedFloat32Array:
	var v := PackedFloat32Array()
	v.resize(N_IN)
	v.fill(0.0)
	var d: float = c.d
	v[0] = clampf(d / 500.0, 0, 1.5)
	v[1 + ["n", "m", "f"].find(dist_bucket(d))] = 1.0
	v[4] = clampf(f.hp / f.hpmax, 0, 1)
	v[5] = clampf(o.hp / o.hpmax, 0, 1)
	v[6] = v[4] - v[5]
	v[7] = clampf(f.en / 100.0, 0, 1)
	v[8] = clampf(f.ul / 100.0, 0, 1)
	v[9] = clampf(o.en / 100.0, 0, 1)
	v[10] = clampf(c.timer / 60.0, 0, 1)
	if o.atk != "":
		v[11] = 1.0
		v[12] = clampf(o.t / maxf(.05, float(o.A.get("d", .4))), 0, 1)
	v[13] = 1.0 if o.st == "block" else 0.0
	v[14] = 1.0 if o.st == "hurt" else 0.0
	v[15] = 1.0 if o.y < -15 else 0.0
	v[16] = 1.0 if c.whiff else 0.0
	v[17] = 1.0 if c.room_me < 90 else 0.0
	v[18] = 1.0 if c.room_opp < 90 else 0.0
	var pr: Dictionary = c.pred
	if not pr.is_empty():
		for i in ACTS.size():
			v[19 + i] = float(pr.p.get(ACTS[i], 0.0))
		v[27] = pr.conf
	# short-term memory: what the player did in the last five seconds
	var rate := [0.0, 0.0, 0.0, 0.0]
	for e in stm.acts:
		if stm.now - e[0] > 5.0: continue
		match e[1]:
			"p", "k", "s", "g": rate[0] += 1
			"b": rate[1] += 1
			"j": rate[2] += 1
			"a": rate[3] += 1
	for i in 4: v[28 + i] = clampf(rate[i] / 4.0, 0, 1)
	v[32] = clampf(stm.ema, -1, 1)
	v[33 + stm.k] = 1.0
	v[38] = 1.0 if f.wp != null else 0.0
	v[39] = 1.0 if (o.wp != null or o.thr != null) else 0.0
	return v

func _skey(x: PackedFloat32Array, a: int) -> String:
	# a situation for short-term memory: tactic, distance, enemy attacking / blocking / in the air, the answer
	return "%d%d%d%d%d|%d" % [stm.k, int(x[0] * 4.0), int(x[11]), int(x[13]), int(x[15]), a]

## Output layer -> an answer. allowed[i]: whether RESP[i] makes sense now. eps: chance of a mistake (a random
## answer among the allowed ones). Returns the index into RESP.
func decide(x: PackedFloat32Array, allowed: Array, eps: float) -> int:
	var y: PackedFloat32Array = net.forward(x)
	var tb: Dictionary = TAC_BIAS[TACTICS[stm.k]]
	var best := -1
	var bv := -INF
	var raw_best := -1
	var rv := -INF
	var opts := []
	for i in RESP.size():
		if not allowed[i]:
			continue
		opts.append(i)
		var base: float = y[i] + float(tb.get(RESP[i], 0.0))
		var val: float = base + .8 * float(stm.regret.get(_skey(x, i), 0.0)) + randf() * .04
		if base > rv: rv = base; raw_best = i
		if val > bv: bv = val; best = i
	if opts.is_empty():
		return RESP.find("rush")
	if raw_best != best and float(stm.regret.get(_skey(x, raw_best), 0.0)) < -.15:
		corrected += 1   # the network still liked the answer that just failed here; short-term memory said no
	if randf() < eps:
		best = opts[randi() % opts.size()]
	stm.last = best
	return best

## The answer `a` taken in situation `x` earned reward `r` (damage dealt minus taken, /10).
## Backpropagation on it right away, plus a few old situations from the replay memory.
func learn_resp(x: PackedFloat32Array, a: int, r: float) -> void:
	if frozen:
		stm.ema = lerpf(stm.ema, r, .2)
		return
	stm.ema = lerpf(stm.ema, r, .2)
	var key := _skey(x, a)
	stm.regret[key] = lerpf(float(stm.regret.get(key, 0.0)), r, .5)
	if r < -.4:
		mistakes += 1
	_remember(x, a, r)
	_train(x, a, r, 2.0 if r < -.4 else 1.0)   # a mistake counts double: learn from it harder

func _remember(x: PackedFloat32Array, a: int, r: float) -> void:
	replay.append([Array(x), a, r])
	if replay.size() > REPLAY_MAX:
		replay.remove_at(randi() % (REPLAY_MAX / 2))   # forget an old memory, keep the recent half intact

func _train(x: PackedFloat32Array, a: int, r: float, w := 1.0) -> void:
	var y: PackedFloat32Array = net.forward(x)
	net.backward_one(a, (y[a] - r) * w)
	var n := 1
	for k in mini(7, replay.size()):
		var e: Array = replay[randi() % replay.size()]
		var y2: PackedFloat32Array = net.forward(PackedFloat32Array(e[0]))
		net.backward_one(e[1], y2[e[1]] - e[2])
		n += 1
	net.apply(lr, n)

## Tactics: the output neurons 9-13. A tactic holds for a few seconds, then is judged by the health swing.
func pick_tactic(x: PackedFloat32Array, eps: float) -> int:
	var y: PackedFloat32Array = net.forward(x)
	var best := 0
	for k in TACTICS.size():
		if y[RESP.size() + k] > y[RESP.size() + best]: best = k
	if randf() < eps:
		best = randi() % TACTICS.size()
	stm.k = best
	return best

func learn_tactic(x: PackedFloat32Array, k: int, r: float) -> void:
	if frozen:
		return
	_remember(x, RESP.size() + k, r)
	_train(x, RESP.size() + k, r)

func tactic() -> String:
	return TACTICS[stm.k]
