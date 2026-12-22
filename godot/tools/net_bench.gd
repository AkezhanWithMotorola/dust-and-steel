extends SceneTree
## How multiplayer feels to player 2, in numbers. Two copies, in real time, through tools/bad_wifi.py:
##   godot --headless --path . -s tools/net_bench.gd -- host [fps=60]
##   python3 tools/bad_wifi.py 9083 PORT wifi        (PORT: the one the host prints, 83 or 8383)
##   godot --headless --path . -s tools/net_bench.gd -- guest [fps=60] [secs=14] [fight] [log]
## Player 2 walks left and right and jumps; the host's fighter does the same by itself. The guest prints:
## frozen frames (a fighter that is walking did not move on the screen), jumps (moved over 3 times its usual step),
## the time from a press to the first movement, and the cost of each part of a frame on both sides.

var game
var net
var role := ""
var fps := 60
var secs := 14.0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a in ["host", "guest"]: role = a
		if a.begins_with("fps="): fps = int(a.substr(4))
		if a.begins_with("secs="): secs = float(a.substr(5))
	Engine.max_fps = fps
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	net = root.get_node("Net")
	_run()

func until(cond: Callable, ms := 25000) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > ms: return false
		await process_frame
	return true

func _run() -> void:
	for i in 10: await process_frame
	game.ui.show_mp()
	if role == "host": await _host()
	else: await _guest()

func _host() -> void:
	if not net.host(): print("no port"); quit(1); return
	print("[host] port ", net.port)
	if not await until(func(): return net.connected, 25000): print("no guest"); quit(1); return
	await until(func(): return not net.peer_maps.is_empty())
	net.pick(3)
	await until(func(): return net.stage == "vote")
	net.vote("snow")
	if not await until(func(): return game.mp_playing and game.ph == "fight" and game.loading == null): print("no match"); quit(1); return
	# the host's fighter walks to and fro on its side
	var t0 := Time.get_ticks_msec()
	var fight: bool = "fight" in OS.get_cmdline_user_args()
	var last_n := 0
	game.autopilot = func(_dt):
		var I = game._empty_input()
		if fight and Time.get_ticks_msec() - t0 > 16000:   # after the walking part: stands and hits back now and then
			var n := int((Time.get_ticks_msec() - t0) / 500)
			I.pp = n != last_n and n % 3 == 0
			I.kp = n != last_n and n % 3 == 1
			last_n = n
			return I
		var k := int((Time.get_ticks_msec() - t0) / 700) % 2
		I.l = k == 0
		I.r = k == 1
		return I
	var c := {snap=[], enc=[]}
	while net.connected and game.mp_playing:
		await process_frame
		for f in game.F: f.hp = f.hpmax
		game.timer = 60
		if Engine.get_process_frames() % 20 == 0:
			var a := Time.get_ticks_usec()
			var s = game.NetSync.snapshot(game)
			c.snap.append(Time.get_ticks_usec() - a)
			var e = net.Codec.Enc.new()
			e.hist[0] = c.get("prev", s); e.ack = 0; e.since_key = 0; e.seq = 1
			a = Time.get_ticks_usec()
			e.encode(s, {sfx=[], hap=[]})
			c.enc.append(Time.get_ticks_usec() - a)
			c["prev"] = s
	print("[host] fps %.0f  snapshot() %d us, encode() %d us" % [Engine.get_frames_per_second(), _med(c.snap), _med(c.enc)])
	print("[host] packets %d (%d keyframes), sent %d B, rtt %d ms, loss %.1f %%" % [net.enc.seq, net.enc.keys, net.enc.sent_bytes, net.enc.rtt, net.enc.loss * 100])
	quit(0)

func _med(a: Array) -> int:
	if a.is_empty(): return 0
	a.sort()
	return a[a.size() / 2]

func _p(a: Array, k: float) -> float:
	if a.is_empty(): return 0.0
	a.sort()
	return a[mini(a.size() - 1, int(a.size() * k))]

func _guest() -> void:
	net.join("127.0.0.1", 9083)
	if not await until(func(): return net.connected): print("no host"); quit(1); return
	await until(func(): return not net.peer_maps.is_empty())
	net.pick(5)
	await until(func(): return net.stage == "vote")
	net.vote("snow")
	if not await until(func(): return game.mp_playing and game.ph == "fight" and game.loading == null): print("no fight"); quit(1); return
	await create_timer(1.0).timeout
	var t0 := Time.get_ticks_msec()
	var side := ""
	var pressed_at := 0
	var lat := []
	var gaps := []
	var last_in: int = net.snaps_in
	var last_at := Time.get_ticks_usec()
	var froz := [0, 0]
	var jump := [0, 0]
	var walk := [0, 0]
	var step := [[], []]
	var px := [game.F[0].x, game.F[1].x]
	var dec := []
	while Time.get_ticks_msec() - t0 < secs * 1000:
		var want := "left" if int((Time.get_ticks_msec() - t0) / 900) % 2 == 0 else "right"
		if want != side:
			if side != "": Input.action_release(side)
			Input.action_press(want)
			side = want
			pressed_at = Time.get_ticks_usec()
		await process_frame
		if net.snaps_in != last_in:
			var now := Time.get_ticks_usec()
			gaps.append((now - last_at) / 1000.0)
			last_at = now
			last_in = net.snaps_in
			dec.append(net.dec.decode_us)
		for i in 2:
			var f = game.F[i]
			var d: float = f.x - px[i]
			px[i] = f.x
			if f.st == "walk" and absf(f.vx) > 60 and f.x > 90 and f.x < 1190:
				walk[i] += 1
				step[i].append(absf(d))
				if absf(d) < .05: froz[i] += 1
			if i == 1 and pressed_at > 0 and absf(d) > .05 and (d < 0) == (side == "left"):
				lat.append((Time.get_ticks_usec() - pressed_at) / 1000.0)
				pressed_at = 0
	for i in 2:
		var m := _p(step[i].duplicate(), .5)
		for d in step[i]:
			if d > maxf(m, 2.0) * 3.0: jump[i] += 1
	Input.action_release(side)
	print("[guest] fps %.0f, %d snapshots in %.0f s, gap between them: median %.0f, p95 %.0f, max %.0f ms" % [Engine.get_frames_per_second(), gaps.size(), secs, _p(gaps, .5), _p(gaps, .95), _p(gaps, 1.0)])
	for i in 2:
		print("[guest] %s: %d walking frames, frozen %.1f %%, jumps %.1f %%" % ["opponent " if i == 0 else "my fighter", walk[i], 100.0 * froz[i] / maxi(1, walk[i]), 100.0 * jump[i] / maxi(1, walk[i])])
	print("[guest] press -> movement: median %.0f, p95 %.0f ms (%d)" % [_p(lat, .5), _p(lat, .95), lat.size()])
	print("[guest] decode %d us, link %s" % [_med(dec), net.link_line()])
	if "fight" in OS.get_cmdline_user_args(): await _guest_fight()
	net.leave()
	for i in 20: await process_frame
	quit(0)

## "fight" (both sides): player 2 walks up, punches, kicks, jumps and blocks while the host's fighter hits back.
## Counts what looks wrong: a strike that starts, vanishes and starts again; my fighter jumping more than 45 px
## in a frame; a pressed strike that has not begun on the screen 100 ms later.
func _guest_fight() -> void:
	var t0 := Time.get_ticks_msec()
	var acts := ["punch", "punch", "kick", "jump", "block", "punch"]
	var n := 0
	var down := ""
	var redo := 0
	var hops := 0
	var lat := []
	var ended := 0
	var was_atk := ""
	var pressed := 0
	var last_x: float = game.F[1].x
	var seen := {}
	var log := []
	while Time.get_ticks_msec() - t0 < 14000 and game.mp_playing:
		var now := Time.get_ticks_msec()
		var f = game.F[1]
		var o = game.F[0]
		var far: bool = absf(o.x - f.x) > 80
		for d in ["left", "right"]:
			if far and (d == "left") == (o.x < f.x): Input.action_press(d)
			else: Input.action_release(d)
		if int((now - t0) / 260) != n:
			n = int((now - t0) / 260)
			if down != "": Input.action_release(down); down = ""
			if not far:
				down = acts[n % acts.size()]
				Input.action_press(down)
				if down in ["punch", "kick"] and f.st in ["idle", "walk"] and f.y >= 0: pressed = Time.get_ticks_usec()
		await process_frame
		now = Time.get_ticks_msec()
		seen[f.st] = seen.get(f.st, 0) + 1
		if f.atk != "" and was_atk == "":
			if now - ended < 90 and ended > 0: redo += 1
			if pressed > 0: lat.append((Time.get_ticks_usec() - pressed) / 1000.0)
			pressed = 0
		if f.atk == "" and was_atk != "": ended = now
		was_atk = f.atk
		if absf(f.x - last_x) > 45: hops += 1
		last_x = f.x
		log.append("%d %s %s %.2f x%.0f y%.0f %s hp%.0f | %s x%.0f" % [now - t0, f.st, f.atk, f.t, f.x, f.y, "P" if net.play.steering else "-", f.hp, o.st, o.x])
	for a in ["left", "right", "punch", "kick", "jump", "block"]: Input.action_release(a)
	print("[guest] fight: press -> strike: median %.0f, p95 %.0f ms (%d); strikes that flickered %d, hops %d; states %s; largest correction %.0f px" % [_p(lat, .5), _p(lat, .95), lat.size(), redo, hops, seen, net.play.stats.fix])
	if "log" in OS.get_cmdline_user_args(): print("\n".join(log))
