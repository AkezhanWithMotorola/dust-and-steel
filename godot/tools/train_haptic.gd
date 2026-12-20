extends SceneTree
## Trains the vibration AI (scripts/haptic_ai.gd) in epochs: how each item of the game should feel in the hand.
##
## Every epoch draws EPOCH impacts: an item (36: bare hands, weapons, thrown things, arena objects, pick-ups) in a
## role (it hit you, you hit, you blocked, it went off near you, you picked it up, your weapon broke) with the
## game's own damage and speed for that item, varied as in play. The network gives 16 amplitudes (320 ms) and
## learns by backpropagation (squared error, Adam) towards the teacher's vibration. After every epoch it is
## measured on a fixed validation set it never learns from:
##   mse     mean squared error per 20 ms frame
##   recog   items told apart by feel: each vibration is matched to the nearest item's vibration (same role);
##           recog_teacher is the same test on the teacher's own vibrations (the ceiling)
##   order   for the same item, a harder blow vibrates more (pairs in the right order)
## The best epoch (lowest mse) is written to out with its learning curve.
##
## Trainers behave differently (variant=):
##   0  48-32 hidden neurons, plain random impacts
##   1  64-32, curriculum: first the items' base damage only, then the full spread, then noisier inputs
##   2  32-24, hard examples: items it gets most wrong are drawn more often
##   3  48-32, noisy inputs (damage and speed jitter) so it does not lean on exact values
##
## Run:  godot --headless --path . -s tools/train_haptic.gd -- minutes=115 variant=0 seed=1 out=FILE log=FILE
##       godot --headless --path . -s tools/train_haptic.gd -- eval_only start_from=FILE report=FILE

const H := preload("res://scripts/haptic_ai.gd")
const NN := preload("res://scripts/nn.gd")
const D := preload("res://scripts/data.gd")

const EPOCH := 3000
const BATCH := 32
const VARIANTS := [
	{layers=[48, 32], lr=.003, mode="plain"},
	{layers=[64, 32], lr=.002, mode="curriculum"},
	{layers=[32, 24], lr=.004, mode="hard"},
	{layers=[48, 32], lr=.003, mode="noise"},
]
const IN_HAND := ["fist", "kick", "stick", "sword", "club", "dagger", "gloves", "boots"]
const HAZARDS := ["hay", "crystal", "cactus", "snowman", "lantern", "crates", "palm"]
const PICKUPS := ["medkit", "mag", "weapon"]
const CAN_PICK := ["rock", "snowball", "pot", "barrel", "coconut", "bomb", "kunai", "knives", "shuriken", "crossbow"]

var opt := {}
var rng := RandomNumberGenerator.new()
var item_err := {}

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=", true, 1)
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if opt.has("eval_only"):
		_eval_only()
	else:
		_train()

# ---------------------------------------------------------------- impacts
## The game's damage and speed for an item: data.gd tables (attacks, weapons, thrown things, hazards).
static func base_of(it: String) -> Dictionary:
	match it:
		"fist": return {dm=D.ATK.p.dm, v=.3}
		"kick": return {dm=D.ATK.k.dm, v=.35}
		"gloves": return {dm=D.ATK.p.dm * 2.0, v=.3}
		"boots": return {dm=D.KICK3.dm, v=.4}
		"medkit", "mag", "weapon": return {dm=0.0, v=0.0}
	if D.WP.has(it): return {dm=D.WP[it].dm, v=.35}
	if D.THROW.has(it): return {dm=D.THROW[it].dm, v=clampf(D.THROW[it].v / 1350.0, .3, 1.0)}
	if D.HAZARD.has(it): return {dm=D.HAZARD[it].dm, v=.2}
	return {dm=8.0, v=.5}

static func roles_of(it: String) -> Array:
	if it in PICKUPS: return ["pick"]
	if it in HAZARDS: return ["hurt", "hit"]
	var r := ["hurt", "hit"]
	if it in IN_HAND:
		r.append("block")
		if it == "stick": r.append("break")
		if it in ["gloves", "boots"]: r.append("pick")
		return r
	var fx: String = H.ITEMS[it].fx
	if fx == "explosive": r.append("near")
	else: r.append("block")
	if it in CAN_PICK: r.append("pick")
	return r

func sample(spread: float, noise: float, pick_item := "") -> Dictionary:
	var it: String = pick_item if pick_item != "" else H.ITEM_KEYS[rng.randi() % H.ITEM_KEYS.size()]
	var rs := roles_of(it)
	var role: String = rs[rng.randi() % rs.size()]
	var b := base_of(it)
	var dm: float = b.dm * (1.0 + spread * rng.randf_range(-.4, .6))
	if rng.randf() < .15 * spread: dm *= 1.6   # rage, counters, MAXIMUM: sometimes much harder
	var c := {item=it, role=role, dm=dm, v=clampf(b.v + spread * rng.randf_range(-.2, .2), 0.0, 1.0),
		dist=rng.randf() if role == "near" else 0.0}
	var x := H.features(c)
	if noise > 0.0:
		x[58] = clampf(x[58] + rng.randf_range(-noise, noise) * .1, 0.0, 1.0)
		x[59] = clampf(x[59] + rng.randf_range(-noise, noise) * .1, 0.0, 1.0)
	return {c=c, x=x, y=H.teacher(c)}

func val_set() -> Array:
	var keep := rng.seed
	rng.seed = 777
	var out := []
	for it in H.ITEM_KEYS:
		for i in 40:
			out.append(sample(1.0, 0.0, it))
	rng.seed = keep
	return out

# ---------------------------------------------------------------- measuring
static func _dist(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var s := 0.0
	for t in a.size(): s += (a[t] - b[t]) * (a[t] - b[t])
	return s

static func _energy(e: PackedFloat32Array) -> float:
	var s := 0.0
	for t in e.size(): s += e[t] * e[t]
	return s

static func _out(net, x: PackedFloat32Array) -> PackedFloat32Array:
	var y: PackedFloat32Array = net.forward(x)
	var e := PackedFloat32Array()
	e.resize(y.size())
	for t in y.size():
		var a := clampf(y[t], 0.0, 1.0)
		e[t] = a if a >= .07 else 0.0
	return e

## The reference vibration of every item in every role (base damage and speed): what "this item" feels like.
static func centroids() -> Dictionary:
	var c := {}
	for it in H.ITEM_KEYS:
		var b := base_of(it)
		for r in roles_of(it):
			if not c.has(r): c[r] = {}
			c[r][it] = H.teacher({item=it, role=r, dm=b.dm, v=b.v, dist=.3 if r == "near" else 0.0})
	return c

static func _nearest(e: PackedFloat32Array, cs: Dictionary) -> String:
	var best := ""
	var bd := INF
	for it in cs:
		var d := _dist(e, cs[it])
		if d < bd:
			bd = d; best = it
	return best

static func measure(net, vs: Array) -> Dictionary:
	var cs := centroids()
	var se := 0.0
	var ok := 0; var ok_t := 0
	var per := {}
	var outs := []
	for s in vs:
		var e := _out(net, s.x)
		outs.append(e)
		var d := _dist(e, s.y)
		se += d
		var it: String = s.c.item
		per[it] = per.get(it, 0.0) + d
		var role_cs: Dictionary = cs[s.c.role]
		if _nearest(e, role_cs) == it: ok += 1
		if _nearest(s.y, role_cs) == it: ok_t += 1
	# a harder blow with the same item and role vibrates more
	var pairs := 0; var right := 0
	for i in vs.size():
		for j in range(i + 1, mini(vs.size(), i + 40)):
			var a: Dictionary = vs[i].c; var b: Dictionary = vs[j].c
			if a.item != b.item or a.role != b.role or absf(a.dm - b.dm) < 4.0 or a.role == "pick" or a.role == "near": continue
			var et_a := _energy(vs[i].y); var et_b := _energy(vs[j].y)
			if absf(et_a - et_b) < .05: continue
			pairs += 1
			if (_energy(outs[i]) > _energy(outs[j])) == (et_a > et_b): right += 1
	for it in per: per[it] = snappedf(per[it] / 40.0 / H.FRAMES, .00001)
	return {mse=snappedf(se / vs.size() / H.FRAMES, .000001), recog=snappedf(float(ok) / vs.size(), .0001),
		recog_teacher=snappedf(float(ok_t) / vs.size(), .0001), order=snappedf(float(right) / maxi(1, pairs), .0001), per_item=per}

# ---------------------------------------------------------------- training
func _train() -> void:
	var variant: int = int(opt.get("variant", "0"))
	var V: Dictionary = VARIANTS[variant]
	rng.seed = int(opt.get("seed", "1")) * 7919 + variant
	var minutes: float = float(opt.get("minutes", "2"))
	var out: String = opt.get("out", "user://haptic_v%d.json" % variant)
	var log_path: String = opt.get("log", "")
	var layers: Array = [H.N_IN] + V.layers + [H.FRAMES]
	var net = NN.new(layers)
	net.init_random(layers, rng.seed)
	var lr0: float = float(opt.get("lr", str(V.lr)))
	var vs := val_set()
	var start := measure(net, vs)
	print("variant %d %s layers %s lr %s: start mse %.5f recog %.3f (teacher %.3f)" % [variant, V.mode, layers, lr0, start.mse, start.recog, start.recog_teacher])
	var t0 := Time.get_ticks_msec()
	var total_ms := minutes * 60000.0
	var best = null
	var best_m := {}
	var best_ep := 0
	var curve := []
	var ep := 0
	var lf: FileAccess = FileAccess.open(log_path, FileAccess.WRITE) if log_path != "" else null
	while Time.get_ticks_msec() - t0 < total_ms:
		ep += 1
		var frac: float = (Time.get_ticks_msec() - t0) / total_ms
		var lr: float = lr0 * (.05 + .95 * .5 * (1.0 + cos(PI * frac)))
		var spread := 1.0
		var noise := 0.0
		match V.mode:
			"curriculum":
				spread = 0.0 if frac < .15 else 1.0
				noise = 0.0 if frac < .7 else 1.0
			"noise":
				noise = 1.5
		var weights := {}
		if V.mode == "hard" and not item_err.is_empty():
			var tot := 0.0
			for it in item_err: tot += item_err[it] + .002
			for it in item_err: weights[it] = (item_err[it] + .002) / tot
		var n := 0
		for i in EPOCH:
			var pick := ""
			if not weights.is_empty() and rng.randf() < .5:
				var r := rng.randf(); var acc := 0.0
				for it in weights:
					acc += weights[it]
					if r <= acc:
						pick = it; break
			var s := sample(spread, noise, pick)
			var y: PackedFloat32Array = net.forward(s.x)
			var err := PackedFloat32Array()
			err.resize(H.FRAMES)
			for t in H.FRAMES: err[t] = y[t] - s.y[t]
			net.backward_vec(err)
			n += 1
			if n == BATCH:
				net.apply(lr, n); n = 0
		if n > 0: net.apply(lr, n)
		var m := measure(net, vs)
		item_err = m.per_item
		var row := {epoch=ep, min=snappedf((Time.get_ticks_msec() - t0) / 60000.0, .01), lr=snappedf(lr, .000001), mse=m.mse, recog=m.recog, order=m.order}
		if lf: lf.store_line(JSON.stringify(row)); lf.flush()
		if ep <= 10 or ep % 10 == 0: curve.append(row)
		if best == null or m.mse < best_m.mse:
			best = net.copy(); best_m = m; best_ep = ep
			_save(out, best, best_m, best_ep, ep, variant, V, layers, curve, start, t0)
		if ep % 25 == 0 or ep <= 3:
			print("epoch %d  %.1f min  lr %.5f  mse %.5f  recog %.3f  order %.3f  best %d" % [ep, row.min, lr, m.mse, m.recog, m.order, best_ep])
	_save(out, best, best_m, best_ep, ep, variant, V, layers, curve, start, t0)
	print("HAPTIC DONE variant %d epochs %d best %d mse %.5f recog %.3f order %.3f" % [variant, ep, best_ep, best_m.mse, best_m.recog, best_m.order])
	quit(0)

func _save(out: String, net, m: Dictionary, best_ep: int, ep: int, variant: int, V: Dictionary, layers: Array, curve: Array, start: Dictionary, t0: int) -> void:
	var meta := {epochs=ep, best_epoch=best_ep, samples=best_ep * EPOCH, epoch_size=EPOCH, batch=BATCH, variant=variant, mode=V.mode,
		layers=layers, params=net.n_params(), minutes=snappedf((Time.get_ticks_msec() - t0) / 60000.0, .1), val=m, start={mse=start.mse, recog=start.recog},
		curve=curve, items=H.ITEM_KEYS.size(), note="vibration AI: 16 frames x 20 ms per impact; teacher = scripts/haptic_ai.gd teacher(); tools/train_haptic.gd"}
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({meta=meta, net=net.to_dict()}))

func _eval_only() -> void:
	var d = H._load(opt.get("start_from", H.NET_PATH))
	var net = NN.new()
	if not d.has("net") or not net.from_dict(d.net):
		print("no network"); quit(1); return
	var m := measure(net, val_set())
	print("mse %.5f recog %.3f (teacher %.3f) order %.3f" % [m.mse, m.recog, m.recog_teacher, m.order])
	var f := FileAccess.open(opt.get("report", "user://haptic_eval.json"), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(m))
	quit(0)
