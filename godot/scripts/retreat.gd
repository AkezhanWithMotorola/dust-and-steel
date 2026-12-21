extends RefCounted
## Hidden self-learning retreat controller for the AI when the opponent is downed, rising, skidding,
## or protected by a post-revive shield.
##
## Runs silently in the background with its own compact neural network (12 -> 16 -> 4) trained via
## Q-learning in real fights (`tools/train_retreat.gd`, shipped in `res://ai/retreat.json`) and
## continues adapting online after every downed/wakeup encounter (`user://retreat_memory.json`).

const D := preload("res://scripts/data.gd")
const NN := preload("res://scripts/nn.gd")

const NET_PATH := "res://ai/retreat.json"
const MEM_PATH := "user://retreat_memory.json"
const N_IN := 12
const N_ACT := 4   # 0: retreat, 1: hold, 2: guard, 3: jump_escape
const STEP_DT := 0.12
const GAMMA := 0.90

static var _net = null
static var _loaded_mem := false
static var learn_online := true
static var eps_override := -1.0   # training / eval override (-1 = game's own)
static var no_save := false

static func is_downed(o) -> bool:
	if o == null or o.overboard or o.hidden:
		return false
	return o.st == "ko" or o.st == "rise" or o.shield_t > 0.0 or o.slide_t > 0.0

static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var fl := FileAccess.open(path, FileAccess.READ)
	if fl == null:
		return {}
	var parsed = JSON.parse_string(fl.get_as_text())
	fl.close()
	return parsed if parsed is Dictionary else {}

static func _write_json(path: String, data: Dictionary) -> void:
	var fl := FileAccess.open(path, FileAccess.WRITE)
	if fl != null:
		fl.store_string(JSON.stringify(data))
		fl.close()

static func net():
	if _net == null:
		_net = NN.new([N_IN, 16, N_ACT])
		_net.init_random([N_IN, 16, N_ACT], 31)
		var d := _read_json(NET_PATH)
		if d.has("net"):
			_net.from_dict(d.net)
		if not _loaded_mem and not no_save:
			_loaded_mem = true
			var m := _read_json(MEM_PATH)
			if m.has("net"):
				_net.from_dict(m.net)
	return _net

static func _edges(g) -> Vector2:
	if g.map == "ship":
		return Vector2(164.0, 796.0)
	return Vector2(50.0, D.W - 50.0)

static func features(g, f, o) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(N_IN)
	var dx: float = o.x - f.x
	var d: float = absf(dx)
	var toward: float = 1.0 if dx >= 0.0 else -1.0
	var ed := _edges(g)
	var room_back: float = (f.x - ed.x) if toward > 0.0 else (ed.y - f.x)
	var room_front: float = (ed.y - o.x) if toward > 0.0 else (o.x - ed.x)
	x[0] = clampf(dx / 400.0, -1.5, 1.5)
	x[1] = clampf(d / 450.0, 0.0, 1.5)
	x[2] = clampf(room_back / 350.0, 0.0, 1.0)
	x[3] = clampf(room_front / 350.0, 0.0, 1.0)
	x[4] = 1.0 if o.st == "ko" else 0.0
	x[5] = 1.0 if o.st == "rise" else 0.0
	x[6] = clampf(o.shield_t / 2.6, 0.0, 1.0)
	x[7] = clampf(o.slide_t / 1.0, 0.0, 1.0)
	x[8] = 1.0 if (o.atk != "" or o.en >= 100.0) else 0.0
	x[9] = clampf(f.hp / maxf(1.0, f.hpmax), 0.0, 1.0)
	x[10] = clampf(f.vx / 400.0, -1.5, 1.5)
	x[11] = 1.0 if f.y < -5.0 else 0.0
	return x

static func pick(x: PackedFloat32Array, eps: float) -> int:
	if randf() < eps:
		return randi() % N_ACT
	var q: PackedFloat32Array = net().forward(x)
	var best := 0
	for i in range(1, N_ACT):
		if q[i] > q[best]:
			best = i
	return best

## Immediate shaping reward for a retreat step away from a downed/rising opponent.
static func step_reward(g, f, o, prev_hp: float, prev_back: float) -> float:
	var d: float = absf(o.x - f.x)
	var toward: float = 1.0 if o.x >= f.x else -1.0
	var ed := _edges(g)
	var room_back: float = (f.x - ed.x) if toward > 0.0 else (ed.y - f.x)
	var r := 0.0
	if f.hp < prev_hp:
		r -= clampf((prev_hp - f.hp) / 10.0, 0.2, 1.5)
	if d < 155.0:
		r -= 0.25 * (1.0 - d / 155.0)
	elif d <= 360.0 and room_back > 65.0:
		r += 0.25
	elif d > 360.0 and room_back < 55.0:
		r -= 0.15
	# Reward escaping a corner (jumping over the downed fighter into open space).
	if prev_back < 80.0 and room_back > 140.0:
		r += 0.55
	return clampf(r, -1.5, 1.0)

## Runs one frame of the hidden retreat controller while `o` is downed/rising/shielded.
static func step(g, f, o, dt: float, I: Dictionary, no_blk := false) -> Dictionary:
	var state: Dictionary = g.ai.get("ret", {})
	if state.is_empty():
		state = {cd=0.0, act=0, mem=[], hp0=f.hp, back0=0.0, active=true}
		g.ai["ret"] = state
	state.cd -= dt
	var dx: float = o.x - f.x
	var toward: float = 1.0 if dx >= 0.0 else -1.0
	var ed := _edges(g)
	var room_back: float = (f.x - ed.x) if toward > 0.0 else (ed.y - f.x)
	var tw := "r" if toward > 0.0 else "l"
	var aw := "l" if tw == "r" else "r"
	if state.cd <= 0.0:
		state.cd = STEP_DT
		var x := features(g, f, o)
		var mem: Array = state.mem
		if not mem.is_empty():
			var prev: Dictionary = mem[-1]
			prev["r"] = step_reward(g, f, o, float(prev.hp), float(prev.back))
		var eps: float = eps_override if eps_override >= 0.0 else ([0.14, 0.07, 0.02][clampi(g.diff, 0, 2)])
		var act := pick(x, eps)
		state.act = act
		if mem.size() < 64:
			mem.append({x=x, a=act, r=0.0, hp=f.hp, back=room_back})
	match int(state.act):
		0:
			if room_back > 30.0:
				I[aw] = true
		1:
			pass
		2:
			if not no_blk and f.y >= 0.0:
				I.b = true
		3:
			if f.y >= 0.0:
				I.up = true
				# Cornered behind itself: jump over the lying opponent to reclaim center space; otherwise hop back.
				I[tw if room_back < 95.0 else aw] = true
			else:
				I[tw if room_back < 95.0 else aw] = true
	return I

## Called once the enemy is no longer downed/rising/shielded (or round ends): learns from the episode online.
static func finish(g, f, o) -> void:
	var state: Dictionary = g.ai.get("ret", {})
	if state.is_empty():
		return
	var mem: Array = state.get("mem", [])
	g.ai.erase("ret")
	if not learn_online or g.brain.frozen or mem.is_empty():
		return
	var d: float = absf(o.x - f.x)
	var hp_lost: float = maxf(0.0, float(state.get("hp0", f.hp)) - f.hp)
	var end_r := 0.0
	if hp_lost > 0.5:
		end_r = -clampf(0.6 + hp_lost / 12.0, 0.6, 1.6)
	elif d >= 180.0 and d <= 390.0:
		end_r = 0.7
	elif d < 145.0:
		end_r = -0.5
	else:
		end_r = 0.2
	_learn_mem(mem, end_r)
	if not no_save and not g.brain.no_save:
		_write_json(MEM_PATH, {v=1, net=net().to_dict()})

static func _learn_mem(mem: Array, end_r: float) -> void:
	var mnet = net()
	var n: int = mem.size()
	var nxt: Array = []
	for i in range(n - 1):
		var q2: PackedFloat32Array = mnet.forward(mem[i + 1].x)
		var b := q2[0]
		for j in range(1, N_ACT):
			if q2[j] > b: b = q2[j]
		nxt.append(b)
	for i in n:
		var e: Dictionary = mem[i]
		var target_q: float = end_r if i == n - 1 else (float(e.r) + GAMMA * float(nxt[i]))
		var q: PackedFloat32Array = mnet.forward(e.x)
		mnet.backward_one(int(e.a), q[int(e.a)] - target_q)
	mnet.apply(0.0004, n)
	mem.clear()
