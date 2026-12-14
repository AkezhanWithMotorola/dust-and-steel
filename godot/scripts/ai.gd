extends RefCounted
## Learning bot.
## 1) Player model: back-off n-gram (orders 2/1/0) over the player's actions, split by distance
##    (near / mid / far). Counts decay between matches so the bot follows changing habits.
## 2) Response policy: Q-table Q[predicted action][response] -> expected (damage dealt - taken).
##    Starts from res://ai/brain.json (pre-trained offline by tools/train_bot.py against
##    six player styles) and keeps learning online from real fights.
## Both are saved to user://bot_memory.json.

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
var trained_rounds = 0

func _init() -> void:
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
	var m = Save.load_json(Save.MEM_PATH)
	if m.get("v", 0) == 2:
		ng = m.get("ng", {})
		hist = m.get("hist", "--")
		hit = int(m.get("hit", 0))
		tot = int(m.get("tot", 0))
		games = int(m.get("games", 0))
		var mq: Dictionary = m.get("q", {})
		for a in mq:
			for r in mq[a]:
				if q.has(a):
					q[a][r] = float(mq[a][r])

func save() -> void:
	Save.save_json(Save.MEM_PATH, {v=2, ng=ng, hist=hist, hit=hit, tot=tot, games=games, q=q})

func reset() -> void:
	ng = {}
	hist = "--"
	hit = 0
	tot = 0
	games = 0
	var pre = Save.load_json(PRETRAINED)
	q = pre.get("q", q)
	save()

## Called at match start: older habits weigh less.
func new_match() -> void:
	games += 1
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

func learn(ev: String, dist: String) -> void:
	var pr = predict(dist)
	if not pr.is_empty() and pr.conf > 0.3:
		tot += 1
		if pr.best == ev:
			hit += 1
	for key in [hist + "|" + dist, hist.substr(1) + "|" + dist, dist]:
		if not ng.has(key):
			ng[key] = {}
		ng[key][ev] = float(ng[key].get(ev, 0.0)) + 1.0
	hist = hist.substr(1) + ev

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
