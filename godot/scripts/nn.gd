extends RefCounted
## A small neural network (a multi-layer perceptron) in plain GDScript.
##
##   input layer  ->  hidden layer 1 (tanh)  ->  hidden layer 2 (tanh)  ->  output layer (linear)
##
## Every layer is fully connected: out[j] = act(sum_i W[j][i] * in[i] + B[j]). The bot reads the fight into the
## input layer and gets one value per output neuron (how good each answer / tactic looks).
## Training: backpropagation of the squared error on the output that was actually tried, Adam optimiser,
## gradient clipping. Only one output gets an error per sample (the answer the bot took and what it earned).

var sizes: Array = []     # neurons per layer, e.g. [39, 32, 16, 14]
var W: Array = []         # per layer: PackedFloat32Array, row-major [out][in]
var B: Array = []         # per layer: PackedFloat32Array [out]
var _gW: Array = []
var _gB: Array = []
var _mW: Array = []
var _vW: Array = []
var _mB: Array = []
var _vB: Array = []
var _acts: Array = []     # activations of the last forward pass (input first)
var steps := 0            # optimiser steps taken
var samples := 0          # samples learned from

func _init(sz: Array = []) -> void:
	if not sz.is_empty():
		init_random(sz)

func init_random(sz: Array, seed_v := 12345) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	sizes = sz.duplicate()
	W = []; B = []
	for l in sizes.size() - 1:
		var n_in: int = sizes[l]
		var n_out: int = sizes[l + 1]
		var k: float = sqrt(6.0 / (n_in + n_out))   # Xavier / Glorot
		var w := PackedFloat32Array()
		w.resize(n_in * n_out)
		for i in w.size():
			w[i] = rng.randf_range(-k, k)
		var b := PackedFloat32Array()
		b.resize(n_out)
		b.fill(0.0)
		W.append(w); B.append(b)
	_reset_opt()

func _reset_opt() -> void:
	_gW = []; _gB = []; _mW = []; _vW = []; _mB = []; _vB = []
	for l in W.size():
		for arr in [_gW, _mW, _vW]:
			var z := PackedFloat32Array(); z.resize(W[l].size()); z.fill(0.0); arr.append(z)
		for arr2 in [_gB, _mB, _vB]:
			var z2 := PackedFloat32Array(); z2.resize(B[l].size()); z2.fill(0.0); arr2.append(z2)
	steps = 0

func n_params() -> int:
	var n := 0
	for l in W.size(): n += W[l].size() + B[l].size()
	return n

## Input layer -> hidden layers -> output layer.
func forward(x: PackedFloat32Array) -> PackedFloat32Array:
	_acts = [x]
	var a := x
	var last: int = W.size() - 1
	for l in W.size():
		var n_in: int = sizes[l]
		var n_out: int = sizes[l + 1]
		var w: PackedFloat32Array = W[l]
		var b: PackedFloat32Array = B[l]
		var out := PackedFloat32Array()
		out.resize(n_out)
		for j in n_out:
			var s: float = b[j]
			var row: int = j * n_in
			for i in n_in:
				s += w[row + i] * a[i]
			out[j] = s if l == last else tanh(s)
		_acts.append(out)
		a = out
	return a

## Backpropagation for one output neuron: err = prediction - target on output `k` (call right after forward).
## Gradients add up until apply().
func backward_one(k: int, err: float) -> void:
	var L: int = W.size()
	var delta := PackedFloat32Array()
	delta.resize(sizes[L])
	delta.fill(0.0)
	delta[k] = clampf(err, -4.0, 4.0)
	for l in range(L - 1, -1, -1):
		var n_in: int = sizes[l]
		var n_out: int = sizes[l + 1]
		var a_in: PackedFloat32Array = _acts[l]
		var w: PackedFloat32Array = W[l]
		var gw: PackedFloat32Array = _gW[l]
		var gb: PackedFloat32Array = _gB[l]
		var prev := PackedFloat32Array()
		if l > 0:
			prev.resize(n_in)
			prev.fill(0.0)
		for j in n_out:
			var dj: float = delta[j]
			if dj == 0.0:
				continue
			gb[j] += dj
			var row: int = j * n_in
			for i in n_in:
				gw[row + i] += dj * a_in[i]
				if l > 0:
					prev[i] += w[row + i] * dj
		_gW[l] = gw; _gB[l] = gb
		if l > 0:
			# through tanh: d tanh(z) = 1 - tanh(z)^2, and a_in is tanh(z) of the layer below
			for i in n_in:
				prev[i] *= 1.0 - a_in[i] * a_in[i]
			delta = prev
	samples += 1

## Backpropagation for every output at once (regression, squared error): err[k] = prediction - target.
func backward_vec(err: PackedFloat32Array) -> void:
	var L: int = W.size()
	var delta := PackedFloat32Array()
	delta.resize(sizes[L])
	for k in sizes[L]:
		delta[k] = clampf(err[k], -4.0, 4.0)
	for l in range(L - 1, -1, -1):
		var n_in: int = sizes[l]
		var n_out: int = sizes[l + 1]
		var a_in: PackedFloat32Array = _acts[l]
		var w: PackedFloat32Array = W[l]
		var gw: PackedFloat32Array = _gW[l]
		var gb: PackedFloat32Array = _gB[l]
		var prev := PackedFloat32Array()
		if l > 0:
			prev.resize(n_in)
			prev.fill(0.0)
		for j in n_out:
			var dj: float = delta[j]
			if dj == 0.0:
				continue
			gb[j] += dj
			var row: int = j * n_in
			for i in n_in:
				gw[row + i] += dj * a_in[i]
				if l > 0:
					prev[i] += w[row + i] * dj
		_gW[l] = gw; _gB[l] = gb
		if l > 0:
			for i in n_in:
				prev[i] *= 1.0 - a_in[i] * a_in[i]
			delta = prev
	samples += 1

## One Adam step on the gradients gathered since the last call (averaged over n samples).
func apply(lr: float, n: int) -> void:
	steps += 1
	var b1 := 0.9
	var b2 := 0.999
	var c1: float = 1.0 - pow(b1, steps)
	var c2: float = 1.0 - pow(b2, steps)
	var inv: float = 1.0 / maxf(1.0, n)
	for l in W.size():
		_adam(W[l], _gW[l], _mW[l], _vW[l], lr, inv, b1, b2, c1, c2)
		_adam(B[l], _gB[l], _mB[l], _vB[l], lr, inv, b1, b2, c1, c2)

func _adam(p: PackedFloat32Array, g: PackedFloat32Array, m: PackedFloat32Array, v: PackedFloat32Array, lr: float, inv: float, b1: float, b2: float, c1: float, c2: float) -> void:
	for i in p.size():
		var gi: float = clampf(g[i] * inv, -1.0, 1.0)
		m[i] = b1 * m[i] + (1.0 - b1) * gi
		v[i] = b2 * v[i] + (1.0 - b2) * gi * gi
		p[i] -= lr * (m[i] / c1) / (sqrt(v[i] / c2) + 1e-6)
		p[i] = clampf(p[i], -8.0, 8.0)
		g[i] = 0.0

func copy():
	var o = get_script().new()
	o.sizes = sizes.duplicate()
	for l in W.size():
		o.W.append(W[l].duplicate()); o.B.append(B[l].duplicate())
	o._reset_opt()
	o.samples = samples
	return o

# ---------------------------------------------------------------- saving
func to_dict() -> Dictionary:
	var w := []; var b := []
	for l in W.size():
		w.append(_round(W[l])); b.append(_round(B[l]))
	return {sizes=sizes, w=w, b=b, samples=samples}

static func _round(a: PackedFloat32Array) -> Array:
	var out := []
	out.resize(a.size())
	for i in a.size():
		out[i] = snappedf(a[i], .0001)
	return out

## Loads weights; checks shapes and values. Returns false (and keeps the current weights) if anything is off.
func from_dict(d) -> bool:
	if not d is Dictionary or not d.get("sizes") is Array or not d.get("w") is Array or not d.get("b") is Array:
		return false
	var count = d.get("samples", 0)
	if not (count is int or count is float) or not is_finite(count): return false
	if count < 0 or count > 9007199254740991 or floor(count) != count: return false
	if d.sizes.size() > 16: return false
	var sz: Array = []
	for s in d.sizes:
		if not (s is float or s is int) or not is_finite(s): return false
		if s < 1 or s > 256 or floor(s) != s: return false
		sz.append(int(s))
	if sz.size() < 2 or d.w.size() != sz.size() - 1 or d.b.size() != sz.size() - 1:
		return false
	if not sizes.is_empty() and sz != sizes:
		return false
	var nw := []; var nb := []
	for l in sz.size() - 1:
		var wl = d.w[l]; var bl = d.b[l]
		if not wl is Array or not bl is Array or wl.size() != sz[l] * sz[l + 1] or bl.size() != sz[l + 1]:
			return false
		var pw := PackedFloat32Array(); pw.resize(wl.size())
		for i in wl.size():
			var v = wl[i]
			if not (v is float or v is int) or is_nan(float(v)) or is_inf(float(v)): return false
			pw[i] = clampf(float(v), -8.0, 8.0)
		var pb := PackedFloat32Array(); pb.resize(bl.size())
		for i in bl.size():
			var v2 = bl[i]
			if not (v2 is float or v2 is int) or is_nan(float(v2)) or is_inf(float(v2)): return false
			pb[i] = clampf(float(v2), -8.0, 8.0)
		nw.append(pw); nb.append(pb)
	sizes = sz; W = nw; B = nb
	samples = int(count)
	_reset_opt()
	return true
