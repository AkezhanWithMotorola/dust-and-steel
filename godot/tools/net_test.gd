extends SceneTree
## Multiplayer test: run two copies, one per role, on the same machine.
##   godot --headless --path . -s tools/net_test.gd -- host
##   godot --headless --path . -s tools/net_test.gd -- guest
## Run in real time (no --fixed-fps): the two copies must wait for each other on the clock.
## Add "ip" to the guest to skip the broadcast and type 127.0.0.1 (tries port 83, then the fallback).
## Add "drop" to both to test the host leaving in the middle of a fight.
## Optionally pass the same arena id (e.g. steppe) to both to check a specific map.
## The host opens port 83 (or the fallback), the guest finds the room by broadcast or connects to 127.0.0.1,
## both pick fighters and vote, then the guest walks at the host and punches; each side prints what it sees.

var game
var net
var role := ""
var arena := ""

func _initialize() -> void:
	role = "guest" if "guest" in OS.get_cmdline_user_args() else "host"
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for m in game.D.MAP_IDS:
		if m in OS.get_cmdline_user_args(): arena = m
	net = root.get_node("Net")
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 1200) -> bool:
	var i = 0
	while not cond.call() and i < limit:
		await process_frame
		i += 1
	return i < limit

func say(s: String) -> void:
	print("[", role, "] ", s)

func fail(s: String) -> void:
	say("FAIL " + s)
	quit(1)

func _run() -> void:
	await frames(10)
	root.get_node("Lang").set_lang("ru")
	game.ui.show_mp()
	if role == "host":
		await _host()
	else:
		await _guest()

func _host() -> void:
	if not net.host():
		return fail("no port")
	say("room open on port %d, ips %s" % [net.port, net.local_ips()])
	if not await until(func(): return net.connected, 1800):
		return fail("guest never came")
	say("guest connected")
	net.pick(3)
	if not await until(func(): return net.stage == "vote", 900):
		return fail("guest never picked")
	say("picks " + str(net.picks))
	net.vote(arena if arena != "" else "snow")
	if not await until(func(): return game.mp_playing and game.ph == "fight", 1800):
		return fail("match did not start, ph=" + game.ph)
	say("fight on map %s, sel %s" % [game.map, game.sel])
	if arena != "" and game.map != arena: return fail("wrong arena on host")
	if "drop" in OS.get_cmdline_user_args():
		await frames(60)
		game.quit_to_menu()
		say("host left mid-fight, ph=" + game.ph)
		await frames(60)
		say("NET TEST HOST OK")
		quit(0)
		return
	# The disconnect scenario has no guest input. Only wait for walking in a full match.
	if not await until(func(): return game.F[1].x < 600, 900):
		return fail("guest never started walking")
	say("guest walking: timer %.2f clk %.2f" % [game.timer, game.clk])
	var x1 = game.F[1].x
	var hp0 = game.F[0].hp
	# player 2 walks up and punches; then player 1 steps back
	await until(func(): return game.F[0].hp < hp0, 900)
	await frames(60)
	Input.action_press("left")
	await frames(40)
	Input.action_release("left")
	await frames(60)
	say("snapshot packet: %d bytes" % net.last_size)
	if net.last_size > 1392:
		say("WARN snapshot above one UDP datagram")
	say("P1 x=%d  P2 x %d -> %d  P1 hp %d -> %d  P2 st=%s" % [game.F[0].x, x1, game.F[1].x, hp0, game.F[0].hp, game.F[1].st])
	if absf(game.F[1].x - x1) < 20:
		return fail("player 2 did not move")
	if game.F[0].hp >= hp0:
		return fail("player 2's punches never landed")
	# end the match from here: two round wins for player 1
	game.wins = [2, 0]
	game.ph = "end"
	game.pT = 3.5
	if not await until(func(): return not game.mp_playing, 120):
		return fail("match did not end")
	say("over: " + net.result + " stage=" + net.stage)
	say("bot watched %d moves, learned %d answers" % [game.brain.watched, game.brain.lessons])
	if game.brain.watched < 3:
		return fail("the bot did not watch the multiplayer match")
	if not await until(func(): return not net.connected, 5000):
		return fail("guest did not leave")
	say("guest left, err=" + net.err + " ph=" + game.ph)
	say("NET TEST HOST OK")
	quit(0)

func _guest() -> void:
	net.browse()
	var found = false
	if not "ip" in OS.get_cmdline_user_args():
		found = await until(func(): return not net.rooms.is_empty(), 240)
	say("rooms by broadcast: " + str(net.rooms))
	if found:
		var ip = net.rooms.keys()[0]
		net.join(ip, net.rooms[ip].port)
	else:
		net.join("127.0.0.1")
	if not await until(func(): return net.connected, 900):
		return fail("could not connect")
	say("connected on port %d" % net.port)
	await frames(20)
	net.pick(7)
	if not await until(func(): return net.stage == "vote", 900):
		return fail("no vote stage")
	net.vote(arena if arena != "" else "bamboo")
	if not await until(func(): return game.mp_playing, 900):
		return fail("no start")
	say("arena XML parsed: map=%s sel=%s props=%d" % [game.match_map, game.sel, game.props.size()])
	if arena != "" and game.match_map != arena: return fail("wrong arena on guest")
	if not await until(func(): return game.ph == "fight", 1800):
		return fail("no fight, ph=" + game.ph)
	if "drop" in OS.get_cmdline_user_args():
		if not await until(func(): return not game.mp_playing, 600):
			return fail("guest never noticed the host left")
		say("host gone: ph=%s err=%s mp screen=%s" % [game.ph, net.err, game.ui.mp.visible])
		if game.ph != "menu" or net.err != "lost":
			return fail("guest not back in the menu")
		say("NET TEST GUEST OK")
		quit(0)
		return
	# watch player 1 for the whole fight: it walks in the host's copy only
	var xs = [game.F[0].x, game.F[0].x, game.F[0].x]   # min, max, last
	var watch = func():
		while game.mp_playing:
			xs[0] = minf(xs[0], game.F[0].x); xs[1] = maxf(xs[1], game.F[0].x); xs[2] = game.F[0].x
			await process_frame
	watch.call()
	# walk to player 1 and punch
	Input.action_press("left")
	var n = 0
	while absf(game.F[1].x - game.F[0].x) > 80 and n < 240:
		await process_frame
		n += 1
	Input.action_release("left")
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("user://net_guest.png")
		say("shot " + ProjectSettings.globalize_path("user://net_guest.png"))
	say("timer %.2f clk %.2f" % [game.timer, game.clk])
	for i in 8:
		Input.action_press("punch")
		await frames(3)
		Input.action_release("punch")
		await frames(14)
	while game.mp_playing:
		await process_frame
	await process_frame
	var moved: bool = xs[1] - xs[0] > 20
	say("snapshots received: %d" % net.snaps_in)
	say("P1 x seen from %d to %d, last %d" % [xs[0], xs[1], xs[2]])
	say("saw P1 move: %s, avail during the fight: %s" % [moved, game.avail])
	if not moved:
		return fail("player 1's movement never arrived")
	say("over: " + net.result + " stage=" + net.stage)
	say("bot watched %d moves, learned %d answers" % [game.brain.watched, game.brain.lessons])
	await frames(30)
	net.leave()
	await frames(10)
	say("NET TEST GUEST OK")
	quit(0)
