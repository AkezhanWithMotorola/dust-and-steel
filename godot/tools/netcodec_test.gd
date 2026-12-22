extends SceneTree
## Snapshot codec test (scripts/netcodec.gd), in one process: a real fight runs, and every frame its snapshot
## goes through the host encoder, a lossy "network" and the guest decoder. Checks that:
## - delta / patch rebuild a value exactly (nested dictionaries, arrays, removed keys, values turning null);
## - the guest's rebuilt snapshot equals the host's, frame by frame, in both link modes, with 0 %, 10 % and 30 %
##   of the packets lost (acks are lost too);
## - the adaptive packets are much smaller than the original ones, and the adaptive link drops to half rate
##   (and recovers) when told the link is bad;
## - the guest's game draws the rebuilt snapshot (NetSync.apply) without errors.
## Run: godot --headless --path . --fixed-fps 60 -s tools/netcodec_test.gd

const Codec := preload("res://scripts/netcodec.gd")
const NetSync := preload("res://scripts/netsync.gd")

var game
var fails := 0

func ok(c: bool, s: String) -> void:
	print(("PASS " if c else "FAIL ") + s)
	if not c: fails += 1

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	await frames(10)
	_unit()
	game.sel = [3, 7]
	game.ui._on_fight()
	await frames(20)
	game.autopilot = func(_dt): return _bot_input()
	# a long fight: collect snapshots (with sounds) every frame
	var shots := []
	var n := 0
	while shots.size() < 900 and n < 4000:
		await process_frame
		n += 1
		if game.loading == null and game.ph in ["fight", "end", "rise", "ready"]:
			var s = NetSync.snapshot(game)
			shots.append(s)
			game.sfx_out = []
			game.hap_out = []
	ok(shots.size() >= 900, "a fight gave %d snapshots" % shots.size())
	var sizes := {}
	for mode in ["original", "adaptive"]:
		for loss in [0.0, .1, .3]:
			sizes["%s %d%%" % [mode, int(loss * 100)]] = _stream(shots, mode, loss)
	var orig: float = sizes["original 0%"]
	var adap: float = sizes["adaptive 0%"]
	ok(adap * 3.0 < orig, "adaptive packets %.0f B on average vs original %.0f B (%.1fx smaller)" % [adap, orig, orig / adap])
	ok(sizes["adaptive 30%"] < orig, "even at 30 %% loss adaptive stays smaller (%.0f B)" % sizes["adaptive 30%"])
	_half()
	# the guest's game draws a rebuilt snapshot
	var e = Codec.Enc.new()
	var d = Codec.Dec.new()
	var full = null
	for s in shots.slice(0, 5):
		var b: Dictionary = s.duplicate(); b.erase("sfx"); b.erase("hap")
		var pk: PackedByteArray = e.encode(b, {sfx=s.sfx, hap=s.hap})
		full = d.decode(bytes_to_var(pk), pk.size())
		e.ack = d.last
	var incomplete: Dictionary = full.duplicate(true)
	incomplete.F[1].erase("id")
	var last_x: float = game.F[0].x
	ok(not NetSync.apply(game, incomplete) and game.F[0].x == last_x, "an incomplete roster leaves both fighters unchanged")
	ok(NetSync.apply(game, full), "apply a complete fight state")
	ok(game.F[0].x == shots[4].F[0].x, "the rebuilt snapshot drives the fighters (x %.1f)" % game.F[0].x)
	print("NETCODEC TEST " + ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(0 if fails == 0 else 1)

func _bot_input() -> Dictionary:
	var I = {l=false, r=false, up=false, b=false, bs=false, pp=false, kp=false, sp=false, ul=false, q=false, gb=false, fin=false, mx=false, spell=-1}
	var f = game.F[0]
	var o = game.F[1]
	var r := randf()
	if absf(o.x - f.x) > 90: I.r = o.x > f.x; I.l = o.x < f.x
	elif r < .3: I.pp = true
	elif r < .45: I.kp = true
	elif r < .5: I.up = true
	elif r < .6: I.b = true
	if f.en >= 100: I.sp = true
	if f.ul >= 100: I.ul = true
	return I

## Streams the snapshots through one encoder / decoder pair, losing packets (and acks) at random.
## Returns the average packet size.
func _stream(shots: Array, mode: String, loss: float) -> float:
	seed(1234)
	var e = Codec.Enc.new()
	e.mode = mode
	var d = Codec.Dec.new()
	var bytes := 0
	var sent := 0
	var shown := 0
	var bad := 0
	var maxsz := 0
	for i in shots.size():
		var s: Dictionary = shots[i]
		var body := s.duplicate()
		body.erase("sfx"); body.erase("hap")
		var pk: PackedByteArray = e.encode(body, {sfx=s.sfx, hap=s.hap})
		if pk.is_empty():
			continue
		sent += 1
		bytes += pk.size()
		maxsz = maxi(maxsz, pk.size())
		if randf() < loss:
			continue
		var m = bytes_to_var(pk)
		var full = d.decode(m, pk.size())
		if full == null:
			continue
		shown += 1
		var want := body.duplicate()
		want["sfx"] = s.sfx; want["hap"] = s.hap
		var why := _same(full, want, "")
		if why != "":
			bad += 1
			if bad <= 3: print("  differs at ", why)
		if randf() >= loss: e.ack = d.last   # the ack rides on player 2's input, which can be lost too
	var avg := float(bytes) / maxf(1, sent)
	ok(bad == 0 and d.missed == 0 and shown >= int(sent * (1.0 - loss) * .9),
		"%s, %d%% lost: %d/%d shown, all equal to the host's (%d wrong, %d missing base), avg %.0f B, max %d B, %d keyframes, %d deltas, %d zstd" %
		[mode, int(loss * 100), shown, sent, bad, d.missed, avg, maxsz, e.keys, e.deltas, e.zipped])
	return avg

## "" when a and b hold the same values (key order and the sign of a zero do not matter), else the first path that differs.
func _same(a, b, path: String) -> String:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return path + " (keys %s vs %s)" % [a.keys(), b.keys()]
		for k in b:
			if not a.has(k): return path + "/" + str(k) + " missing"
			var w := _same(a[k], b[k], path + "/" + str(k))
			if w != "": return w
		return ""
	if a is Array and b is Array:
		if a.size() != b.size(): return path + " (size %d vs %d)" % [a.size(), b.size()]
		for i in a.size():
			var w := _same(a[i], b[i], path + "/" + str(i))
			if w != "": return w
		return ""
	if typeof(a) != typeof(b) or a != b:
		return path + " (%s vs %s)" % [str(a), str(b)]
	return ""

func _unit() -> void:
	var arena := '<map id="snow" tod="night"><fighter side="0" char="1"/><fighter side="1" char="2"/><prop type="&quot;snowball&quot;" x="230.0"/></map>'
	var parsed := NetSync.parse_map(arena)
	ok(parsed.get("sel") == [1, 2] and parsed.props[0].type == "snowball", "read the existing XML format")
	ok(NetSync.parse_map(arena.replace('side="1"', 'side="0"')).is_empty(), "each side appears exactly once")
	var receiver := Codec.Dec.new()
	var frame := {q=1, b=-1, s={points=[1, 2]}}
	ok(receiver.decode(frame, 128) != null, "accept a complete frame")
	ok(receiver.decode({q=2, p=PackedByteArray(), n=0}, 24) == null, "ignore an incomplete packet")
	ok(receiver.decode({q=2, p=PackedByteArray(), n=Codec.MAX_FRAME+1}, 24) == null, "check the frame size limit")
	ok(receiver.last == 1 and receiver.store.size() == 1, "invalid frames leave the last good base intact")
	ok(not Codec.Delta.valid([1], {"@a": {2: 0}}), "indices must belong to the base array")
	var a = {x=1.0, F=[{hp=100, st="idle", grab=null}, {hp=90, list=[1, 2, 3]}], gone=5, sub={k={z=1}}}
	var b = {x=2.0, F=[{hp=95, st="idle", grab={"@f": 1}}, {hp=90, list=[1, 2]}], sub={k={z=2}, n=null}, add="new"}
	var dd = Codec.diff(a, b, 3)
	var back = Codec.patch(a, dd)
	ok(_same(back, b, "") == "", "delta + patch rebuild the value exactly")
	ok(a.x == 1.0 and a.F[0].hp == 100 and a.has("gone"), "patch leaves the base untouched")
	var c = {v=3, w=null}
	var d2 = Codec.diff({v=3, w=7}, c, 3)
	ok(Codec.patch({v=3, w=7}, d2).w == null, "a value that becomes null is sent as null")
	ok(Codec.diff(a, a.duplicate(true), 3) == null, "no change, no delta")

func _half() -> void:
	var e = Codec.Enc.new()
	e.link(220.0, .15)
	var n := 0
	for i in 20:
		if not e.encode({a=i}, {}).is_empty(): n += 1
	ok(e.half and n == 10, "slow, lossy link: every second frame only (%d of 20)" % n)
	e.link(30.0, .0)
	ok(not e.half, "good link again: full rate")
	e.link(60.0, .07)
	ok(not e.half and e.loss > .05, "7 % loss: still full rate, more keyframes")
