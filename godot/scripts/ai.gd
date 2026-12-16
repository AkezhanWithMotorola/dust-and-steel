extends RefCounted
## Learning bot.
## 1) Player model: back-off n-gram (orders 2/1/0) over the player's actions, split by distance
##    (near / mid / far). Counts decay between matches so the bot follows changing habits.
## 2) Response policy: Q-table Q[predicted action][response] -> expected (damage dealt - taken).
##    Starts from res://ai/brain.json (pre-trained offline by tools/train_bot.py against
##    six player styles) and keeps learning online from real fights.
## 3) A small neural network scores responses in the current duel (tools/train_policy.gd).
## 4) Watching multiplayer: while two people fight each other, the bot quietly takes notes on both:
##    their habits feed the player model (each person with their own history), and every time one
##    answers the other's move, the damage that answer earned trains the response policy.
## Online learning is saved to user://bot_memory.json. The packaged network stays read-only.

const ACTS := ["p", "k", "b", "j", "s", "a", "r", "g"]
const RESP := ["block", "back", "punch", "kick", "antiair", "special", "grab", "bait", "rush"]
const PRETRAINED := "res://ai/brain.json"

var ng = {}        # context -> {act: count}
var prior = {}     # distance -> {act: count}  (from training: a "typical player")
var q = {}         # act -> {resp: value}
var hist = "--"
var hit = 0
var tot = 0
var games = 0
var trained_rounds = 0 # legacy Q-table training rounds
var hists = {}     # watched players' own action histories (multiplayer)
var watched = 0    # moves seen in multiplayer matches
var lessons = 0    # answers learned from multiplayer
var _obs = {}      # per watched side: {a, t, hp_self, hp_other, resp}

const POLICY := "res://ai/policy.json"
const INPUTS := 20
const HIDDEN := 12
var policy := {}

func _init(use_memory := true) -> void:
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
	policy = Save.load_json(POLICY)
	if not valid_policy(policy):
		policy = {}
	if not use_memory: return
	var m = Save.load_json(Save.MEM_PATH)
	if m.get("v", 0) == 2:
		ng = m.get("ng", {})
		hist = m.get("hist", "--")
		hit = int(m.get("hit", 0))
		tot = int(m.get("tot", 0))
		games = int(m.get("games", 0))
		watched = int(m.get("watched", 0))
		lessons = int(m.get("lessons", 0))
		var mq: Dictionary = m.get("q", {})
		for a in mq:
			for r in mq[a]:
				if q.has(a):
					q[a][r] = float(mq[a][r])

func save() -> void:
	Save.save_json(Save.MEM_PATH, {v=2, ng=ng, hist=hist, hit=hit, tot=tot, games=games, q=q, watched=watched, lessons=lessons})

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
	save()

## Called at match start: older habits weigh less.
func new_match() -> void:
	games += 1
	hist = "--"
	hists.clear()
	_obs.clear()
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

# The last coefficient in each row is the bias. Old builds and missing
# or incompatible policy files still work with just the adaptive table.
static func valid_policy(model: Dictionary) -> bool:
	if model.get("version") != 2 or model.get("responses") != RESP: return false
	var hidden = model.get("hidden")
	var output = model.get("output")
	if not hidden is Array or hidden.size() != HIDDEN: return false
	if not output is Array or output.size() != RESP.size(): return false
	for layer in [hidden, output]:
		var width: int = INPUTS if is_same(layer, hidden) else hidden.size()
		for row in layer:
			if not row is Array or row.size() != width + 1: return false
			for w in row:
				if typeof(w) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(w): return false
	return true

static func features(probs: Dictionary, f, o, room: float, quiet := 0.0, heat := 0.0) -> Array:
	var x := []
	for a in ACTS: x.append(probs.get(a, 0.0))
	x.append_array([absf(o.x - f.x) / 140.0 - 1.0,
		clampf((f.vx - o.vx) * signf(o.x - f.x) / 400.0, -1, 1),
		clampf((f.y - o.y) / 160.0, -1, 1), minf(room / 160.0, 1.0),
		float(o.st == "block"), float(o.st == "hurt"), float(o.atk != ""),
		float(f.wp != null), f.hp / f.hpmax, o.hp / o.hpmax, quiet, heat])
	return x

static func dot(row: Array, x: Array) -> float:
	var v: float = row[-1]
	for i in x.size(): v += row[i] * x[i]
	return v

func activate(x: Array) -> Array:
	var h := []
	for row in policy.hidden: h.append(tanh(dot(row, x)))
	return h

# Temperature affects the choice between viable actions, never their legality.
# Subtracting the best score keeps the exponential finite even for a sharp policy.
static func sample_response(scores: Dictionary, heat: float) -> String:
	var peak: float = scores.values().max()
	var temperature := lerpf(.035, .15, clampf(heat, 0, 1))
	var total := 0.0
	for r in scores:
		scores[r] = exp((scores[r] - peak) / temperature)
		total += scores[r]
	var draw := randf() * total
	for r in scores:
		draw -= scores[r]
		if draw <= 0: return r
	return scores.keys().back()

## Condition the network on the prediction and the pace of the current exchange.
func choose(pr: Dictionary, eps: float, allowed: Callable, x: Array) -> String:
	var opts: Array = []
	for r in RESP:
		if allowed.call(r):
			opts.append(r)
	if opts.is_empty():
		return "bait"
	if randf() < eps:
		return opts[randi() % opts.size()]
	var h := activate(x) if not policy.is_empty() else []
	var scores := {}
	var heat: float = x[-1]
	var attack_prob := 0.0
	for a in ["p", "k", "s"]: attack_prob += pr.p.get(a, 0.0)
	for r in opts:
		var v = 0.0
		for a in pr.p:
			v += float(pr.p[a]) * float(q.get(a, {}).get(r, 0.0))
		if not h.is_empty():
			v = lerpf(v, dot(policy.output[RESP.find(r)], h), .75)
		# Favor quick interrupts against repeated attacks and answers to a habitual guard or jump.
		if heat > .35:
			var risk := heat * attack_prob
			if r == "punch": v += .24 * risk
			if r == "grab": v += .3 * heat * pr.p.get("b", 0.0)
			if r == "antiair": v += .25 * heat * pr.p.get("j", 0.0)
		scores[r] = v
	return sample_response(scores, heat)

## Online Q update with the observed outcome of a response.
func reward(pred_p: Dictionary, resp: String, r: float, alpha: float) -> void:
	for a in pred_p:
		var w: float = pred_p[a]
		if w < 0.05 or not q.has(a):
			continue
		q[a][resp] = float(q[a][resp]) + alpha * w * (r - float(q[a][resp]))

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
