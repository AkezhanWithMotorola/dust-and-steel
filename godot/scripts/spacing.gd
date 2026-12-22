extends RefCounted
## Keeping the right distance: a tiny vision-style network that looks at the last 0.4 s of the fight as a picture
## and says, for every place around the bot, how likely a strike lands there in the next 0.4 s ("danger") and how
## likely the opponent can be hit from there ("opening"). The bot steps back, waits or closes in by that.
##
## The picture is an occupancy grid, 16 places (28 px each, the opponent always to the right) by 8 moments (0.05 s
## apart), 4 layers: the opponent's body, the reach of its strike, walls and flying things, and the opponent being
## open. The answer is an occupancy grid too, which is the idea of occupancy networks. The network is a convolutional
## one built from the two blocks of EfficientNetV2 (its ideas at a size a phone runs in GDScript, not the
## published model): stem 3x3 -> Fused-MBConv -> MBConv with a depthwise 3x3 and squeeze-and-excitation -> head.
## Trained by tools/train_spacing.py on fights recorded in the game (ai/spacing.json).

const CELLS := 16
const CELL := 28.0
const BEHIND := 6          # places behind the bot
const TIMES := 8
const EVERY := .05
const LAYERS := 4
const C := 6               # channels between the blocks
const E := 12              # channels inside a block
const GH := 4              # after the stem's stride 2
const GW := 8

static var enabled := true
static var net := {}       # the weights: name -> PackedFloat32Array

var past: Array = []       # looks at the opponent, newest first: [{o, walls, fly}]
var t := 0.0
var danger := PackedFloat32Array()
var opening := PackedFloat32Array()
var age := 9.0             # seconds since the last answer
var _job := {}             # an answer being worked out, a piece per frame
var wait := 0              # frames until the next question

static func ready() -> bool:
	if net.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://ai/spacing.json")) if FileAccess.file_exists("res://ai/spacing.json") else null
		net = {"none": true}
		if d is Dictionary and d.get("w") is Dictionary:
			var ok := {}
			for k in d.w: ok[k] = PackedFloat32Array(d.w[k])
			if fits(ok):
				ok.stem = _turn(ok.stem, C)
				ok.f1 = _turn(ok.f1, E)
				net = ok
	return not net.has("none")

const SHAPES := {"stem": LAYERS * C * 9, "stem_b": C, "f1": C * E * 9, "f1_b": E, "f2": E * C, "f2_b": C,
	"m1": C * E, "m1_b": E, "dw": E * 9, "dw_b": E, "se1": E * 3, "se1_b": 3, "se2": 3 * E, "se2_b": E,
	"m2": E * C, "m2_b": C, "head": GH * C * 4, "head_b": 4}
static func fits(w: Dictionary) -> bool:
	for k in SHAPES:
		if not w.has(k) or w[k].size() != SHAPES[k]: return false
		for v in w[k]:
			if not is_finite(v): return false
	return true

## What matters of a fighter: x, y, face, open, striking, strike time, active from, active to, reach.
static func look(f) -> PackedFloat32Array:
	var hit: bool = f.atk != "" and f.A.has("a0")
	var is_open: bool = f.st == "hurt" or (hit and f.t > f.A.a1 and not f.hit_done)
	return PackedFloat32Array([f.x, f.y, f.face, 1.0 if is_open else 0.0, 1.0 if hit else 0.0,
		f.t if hit else 0.0, f.A.a0 if hit else 0.0, f.A.a1 if hit else 0.0, f.A.r if hit else 0.0])

static func _splat(g: PackedFloat32Array, layer: int, row: int, rel: float, v: float) -> void:
	var c := rel / CELL + BEHIND - .5
	var i := floori(c)
	for k in [i, i + 1]:
		if k >= 0 and k < CELLS:
			var at: int = (layer * TIMES + row) * CELLS + k
			g[at] = maxf(g[at], v * (1.0 - absf(c - k)))

## The picture: me at x, s = +1 when the opponent is to the right. looks: newest first, each
## {o = look(opponent), fly = [x of flying things that can hurt me]}.
static func grid(x: float, s: float, lo: float, hi: float, looks: Array) -> PackedFloat32Array:
	var g := PackedFloat32Array()
	g.resize(LAYERS * TIMES * CELLS)
	for r in TIMES:
		var q: Dictionary = looks[mini(r, looks.size() - 1)]
		var o: PackedFloat32Array = q.o
		var rel := (o[0] - x) * s
		_splat(g, 0, r, rel, 1.0 - clampf(-o[1] / 220.0, 0.0, .8))
		if o[4] > 0 and o[5] <= o[7]:
			# the strike's reach, brighter the closer it is to landing
			var v := .4 + .6 * clampf(o[5] / maxf(.01, o[6]), 0.0, 1.0)
			var dir := o[2] * s
			for c in CELLS:
				var from := ((c - BEHIND + .5) * CELL - rel) * dir
				if from > -10.0 and from < o[8] + 14.0: g[(TIMES + r) * CELLS + c] = v
		for fx in q.fly: _splat(g, 2, r, (fx - x) * s, .7)
		if o[3] > 0: _splat(g, 3, r, rel, 1.0)
	for c in CELLS:
		var wx := x + (c - BEHIND + .5) * CELL * s
		if wx < lo or wx > hi:
			for r in TIMES: g[(2 * TIMES + r) * CELLS + c] = 1.0
	return g

## k: the kernels turned so that the numbers one input value needs lie side by side (_turn).
static func _conv3(a: PackedFloat32Array, ci: int, h: int, w: int, co: int, stride: int, k: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var oh := h / stride
	var ow := w / stride
	var sum := PackedFloat32Array()      # [place][channel]
	sum.resize(co * oh * ow)
	# by input value, so empty places of the picture cost nothing
	for i in ci:
		for y in h:
			for x in w:
				var v := a[(i * h + y) * w + x]
				if v == 0.0: continue
				for dy in 3:
					var py := y - dy + 1
					if py < 0 or py >= h or py % stride != 0: continue
					for dx in 3:
						var px := x - dx + 1
						if px < 0 or px >= w or px % stride != 0: continue
						var at := ((py / stride) * ow + px / stride) * co
						var kk := ((i * 3 + dy) * 3 + dx) * co
						for o in co: sum[at + o] += v * k[kk + o]
	var out := PackedFloat32Array()      # [channel][place]
	out.resize(co * oh * ow)
	for o in co:
		var bo := b[o]
		for p in oh * ow: out[o * oh * ow + p] = sum[p * co + o] + bo
	return out

static func _turn(k: PackedFloat32Array, co: int) -> PackedFloat32Array:
	var n := k.size() / co
	var out := PackedFloat32Array()
	out.resize(k.size())
	for o in co:
		for i in n: out[i * co + o] = k[o * n + i]
	return out

static func _act(a: PackedFloat32Array) -> PackedFloat32Array:
	for i in a.size(): a[i] = a[i] / (1.0 + exp(-a[i]))
	return a

static func _conv1(a: PackedFloat32Array, ci: int, co: int, k: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n := a.size() / ci
	var out := PackedFloat32Array()
	out.resize(co * n)
	for o in co:
		for p in n:
			var s := b[o]
			for i in ci: s += a[i * n + p] * k[o * ci + i]
			out[o * n + p] = s
	return out

static func _plus(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	for i in a.size(): a[i] += b[i]
	return a

## One piece of the network: 0 stem, 1-2 Fused-MBConv, 3-5 MBConv, 6 head.
const PIECES := 7
static func piece(n: int, m: Dictionary) -> void:
	var w := net
	match n:
		0: m.x = _act(_conv3(m.g, LAYERS, TIMES, CELLS, C, 2, w.stem, w.stem_b))
		1: m.y = _act(_conv3(m.x, C, GH, GW, E, 1, w.f1, w.f1_b))
		2: m.x = _plus(_conv1(m.y, E, C, w.f2, w.f2_b), m.x)
		3: m.y = _act(_conv1(m.x, C, E, w.m1, w.m1_b))
		4:
			# depthwise: every channel has its own 3x3
			var z := PackedFloat32Array()
			z.resize(E * GH * GW)
			for c in E:
				for y in GH:
					for x in GW:
						var s: float = w.dw_b[c]
						for dy in 3:
							var py := y + dy - 1
							if py < 0 or py >= GH: continue
							for dx in 3:
								var px := x + dx - 1
								if px >= 0 and px < GW: s += m.y[(c * GH + py) * GW + px] * w.dw[(c * 3 + dy) * 3 + dx]
						z[(c * GH + y) * GW + x] = s / (1.0 + exp(-s))
			m.y = z
		5:
			# squeeze-and-excitation: which channels matter for this picture
			var mean := PackedFloat32Array()
			for c in E:
				var s := 0.0
				for i in GH * GW: s += m.y[c * GH * GW + i]
				mean.append(s / (GH * GW))
			var gate := _conv1(_act(_conv1(mean, E, 3, w.se1, w.se1_b)), 3, E, w.se2, w.se2_b)
			for c in E:
				var k := 1.0 / (1.0 + exp(-gate[c]))
				for i in GH * GW: m.y[c * GH * GW + i] *= k
			m.x = _plus(_conv1(m.y, E, C, w.m2, w.m2_b), m.x)
		6:
			var out := PackedFloat32Array()
			out.resize(CELLS * 2)
			for x in GW:
				for o in 4:
					var s: float = w.head_b[o]
					for c in C:
						for y in GH: s += m.x[(c * GH + y) * GW + x] * w.head[o * C * GH + c * GH + y]
					out[(o / 2) * CELLS + x * 2 + o % 2] = 1.0 / (1.0 + exp(-s))
			m.out = out

## The whole answer at once (tests): danger for 16 places, then opening.
static func run(g: PackedFloat32Array) -> PackedFloat32Array:
	var m := {g=g}
	_work(m)
	return m.out

## Every frame of the bot's thinking: remembers the look of the fight and asks the network ten times a second.
## In play the network runs on another core, so no frame waits for it; `here` (training, tests) works it a piece
## per frame instead, which gives the same delay whatever the machine.
func tick(f, o, lo: float, hi: float, fly: Array, dt: float, here := false) -> void:
	t -= dt
	age += dt
	wait -= 1
	if t <= 0 or past.is_empty():
		t = maxf(0.0, t + EVERY)
		past.push_front({o=look(o), fly=fly})
		if past.size() > TIMES: past.pop_back()
	if _job.is_empty():
		if wait > 0: return
		wait = PIECES
		_job = {n=0, m={g=grid(f.x, 1.0 if o.x >= f.x else -1.0, lo, hi, past)}}
		if not here: _job["id"] = WorkerThreadPool.add_task(_work.bind(_job.m), false, "spacing")
	if _job.has("id"):
		if not WorkerThreadPool.is_task_completed(_job.id): return
		WorkerThreadPool.wait_for_task_completion(_job.id)
	else:
		piece(_job.n, _job.m)
		_job.n += 1
		if _job.n < PIECES: return
	danger = _job.m.out.slice(0, CELLS)
	opening = _job.m.out.slice(CELLS)
	age = 0.0
	_job = {}

static func _work(m: Dictionary) -> void:
	for i in PIECES: piece(i, m)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _job.has("id"): WorkerThreadPool.wait_for_task_completion(_job.id)

## Danger and opening `px` pixels away (+: towards the opponent).
func at(px: float) -> Vector2:
	var c := clampf(px / CELL + BEHIND - .5, 0.0, CELLS - 1.001)
	var i := floori(c)
	var k := c - i
	return Vector2(lerpf(danger[i], danger[i + 1], k), lerpf(opening[i], opening[i + 1], k))
