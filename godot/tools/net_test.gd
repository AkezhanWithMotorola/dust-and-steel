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
## Add "old" to both: player 2 plays a device without the Oasis arena (an XML file) and without the newest fighter:
## the host sends the arena file, the newest fighter cannot be picked, and the match is played on the Oasis.
## Every run checks the bot sharing: player 2 uploads its bot's data, the host checks and merges it, trains on the
## match and sends the trained model back.
## Add "original" to the guest: player 2 asks for whole, uncompressed snapshots instead of the adaptive link.
## Every run checks the multiplayer loading steps (assets, player data, the map, the wait for the host) and the
## snapshot link: the mode player 2 chose, deltas and compression, and that the match AI is the host's.
## Add "coop" to both: both players against a voted boss (twice its HP), with nicknames from the profile.

var game
var net
var role := ""
var arena := ""

func _initialize() -> void:
	role = "guest" if "guest" in OS.get_cmdline_user_args() else "host"
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for m in game.Maps.ids():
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
	if "coop" in OS.get_cmdline_user_args():
		root.get_node("Save").set_value("nick", "Host1" if role == "host" else "Guest2")
		if role == "host": await _coop_host()
		else: await _coop_guest()
		root.get_node("Save").set_value("nick", "")
	elif role == "host":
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
	if "old" in OS.get_cmdline_user_args():
		if not await until(func(): return "oasis" in net.peer_maps, 600):
			return fail("the Oasis arena file never reached the guest")
		say("arena file sent: %s  peer chars %d, can pick newest: %s" % [net.sync_note, net.peer_chars, net.can_pick(game.D.CHARS.size() - 1)])
		if net.can_pick(game.D.CHARS.size() - 1):
			return fail("a fighter the guest lacks can be picked")
		arena = "oasis"
	if not await until(func(): return "объедин" in net.bot_note, 600):
		return fail("player 2's bot data never arrived: " + net.bot_note)
	say("bot data: " + net.bot_note)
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
	say("snapshot packet: %d bytes (%s), link %s" % [net.last_size, net.enc.last_kind, net.link_line()])
	say("encoder: %d keyframes, %d deltas, %d zstd, %d B sent for %d B of whole snapshots, rtt %d ms, loss %.1f%%" %
		[net.enc.keys, net.enc.deltas, net.enc.zipped, net.enc.sent_bytes, net.enc.full_bytes, net.enc.rtt, net.enc.loss * 100])
	say("player 2 reported loading steps: %s" % [net.mp_load])
	if not (net.mp_load.get("map", false) and net.mp_load.get("pdata", false)):
		return fail("player 2 never confirmed the map and the player data")
	if net.link_mode == "adaptive" and (net.enc.deltas < 10 or net.enc.ratio() < 2.0):
		return fail("the adaptive link sent no deltas or saved nothing")
	if net.link_mode == "original" and net.enc.deltas > 0:
		return fail("original mode sent deltas")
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
	say("bot: " + net.bot_note)
	if not await until(func(): return not net.connected, 5000):
		return fail("guest did not leave")
	say("guest left, err=" + net.err + " ph=" + game.ph)
	say("NET TEST HOST OK")
	quit(0)

func _guest() -> void:
	if "old" in OS.get_cmdline_user_args():
		net.fake_old = true
		game.Maps.forget_user()
		game.Maps.defs.erase("oasis")
		arena = "oasis"
		say("pretending to be an old device: arenas %s" % [net.my_maps()])
	net.set_link("original" if "original" in OS.get_cmdline_user_args() else "adaptive", false)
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
	if not await until(func(): return "принято" in net.bot_note, 600):
		return fail("player 1 never checked my bot's data: " + net.bot_note)
	say("bot data: " + net.bot_note)
	if "old" in OS.get_cmdline_user_args():
		if not await until(func(): return game.Maps.is_xml("oasis"), 600):
			return fail("no arena file from the host")
		say("arena file: %s, saved %s" % [net.sync_note, FileAccess.file_exists("user://maps/oasis.xml")])
	await frames(20)
	net.pick(7)
	if not await until(func(): return net.stage == "vote", 900):
		return fail("no vote stage")
	net.vote(arena if arena != "" else "bamboo")
	if not await until(func(): return game.mp_playing, 900):
		return fail("no start")
	say("arena XML parsed: map=%s sel=%s props=%d" % [game.match_map, game.sel, game.props.size()])
	if arena != "" and game.match_map != arena: return fail("wrong arena on guest")
	var seen := {}
	var order := []
	while game.loading != null and seen.size() < 50000:
		for k in ["map", "pdata", "wait"]:
			if game.mp_steps.get(k, false) and not seen.has(k):
				seen[k] = true
				order.append(k)
		if float(game.mp_steps.get("assets", 0.0)) >= 1.0 and not seen.has("assets"):
			seen["assets"] = true
			order.append("assets")
		await process_frame
	say("loading steps in order: %s" % [order])
	if not (seen.has("map") and seen.has("pdata") and seen.has("assets") and seen.has("wait")) or order.back() != "wait":
		return fail("the loading did not go through assets, player data and map, then wait for the host")
	say("match AI from the host: %s" % [net.host_ai])
	if net.host_ai.get("lvl", "") == "":
		return fail("player 2 never learned which AI the host runs")
	if not await until(func(): return game.ph == "fight", 1800):
		return fail("no fight, ph=" + game.ph)
	if "drop" in OS.get_cmdline_user_args():
		if not await until(func(): return not game.mp_playing, 3000):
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
	var want_mode := "original" if "original" in OS.get_cmdline_user_args() else "adaptive"
	say("link: %s, %d packets, %d bytes, %d with a missing base, last rebuild %d us" % [net.link_line(), net.dec.got, net.dec.got_bytes, net.dec.missed, net.dec.decode_us])
	if net.dec.mode != want_mode or net.dec.missed > 0:
		return fail("snapshots did not arrive the way player 2 asked (%s, wanted %s)" % [net.dec.mode, want_mode])
	say("P1 x seen from %d to %d, last %d" % [xs[0], xs[1], xs[2]])
	say("saw P1 move: %s, avail during the fight: %s" % [moved, game.avail])
	if not moved:
		return fail("player 1's movement never arrived")
	say("over: " + net.result + " stage=" + net.stage)
	if not await until(func(): return "применена" in net.bot_note, 300):
		return fail("the trained model never arrived: " + net.bot_note)
	say("bot: " + net.bot_note)
	var bn = game.brain.net
	if bn == null or bn.sizes != game.brain.LAYERS or bn.n_params() != bn.copy().n_params():
		return fail("the bot's neural network did not come with the model")
	say("bot network after the match: %s, %d weights, trained on %d samples" % [bn.sizes, bn.n_params(), bn.samples])
	say("bot watched %d moves, learned %d answers" % [game.brain.watched, game.brain.lessons])
	await frames(30)
	net.leave()
	await frames(10)
	say("NET TEST GUEST OK")
	quit(0)

# ---------------------------------------------------------------- co-op
func _coop_host() -> void:
	if not net.host():
		return fail("no port")
	if not await until(func(): return net.connected, 1800):
		return fail("guest never came")
	net.set_mode("coop")
	net.pick(0)
	if not await until(func(): return net.stage == "vote" and net.nicks[1] != "", 900):
		return fail("guest never picked")
	say("mode %s picks %s nicks %s" % [net.mode, net.picks, net.nicks])
	net.vote("106")
	if not await until(func(): return game.mp_playing and game.ph == "fight", 2400):
		return fail("co-op match did not start, ph=" + game.ph)
	var b = game.F[1]
	say("fight: F=%d map=%s boss=%s hp %d/%d (base %d) coop=%s" % [game.F.size(), game.map, b.bkey, b.hp, b.hpmax, b.ch.hp, game.coop])
	if game.F.size() != 3 or not b.boss or b.hpmax < b.ch.hp * 1.9:
		return fail("not a co-op boss fight")
	if game.F[0].nick != "Host1" or game.F[2].nick != "Guest2":
		return fail("nicknames missing: %s / %s" % [game.F[0].nick, game.F[2].nick])
	var x2 = game.F[2].x
	var furthest = x2
	var hp0 = b.hp
	# Keep both players up until the scripted knockout. A boss combo can
	# otherwise KO the partner just as we start the single-player revive test.
	for k in 10:
		for frame in 60:
			for i in [0, 2]:
				game.F[i].hp = maxf(game.F[i].hp, 50.0)
			await process_frame
			furthest = maxf(furthest, game.F[2].x)
		say("  t%d P2 x=%d st=%s hp=%d  boss x=%d st=%s hp=%d  P1 hp=%d" % [k, game.F[2].x, game.F[2].st, game.F[2].hp, game.F[1].x, game.F[1].st, game.F[1].hp, game.F[0].hp])
		if game.F[1].hp < hp0 - 4: break
	say("P2 x %d -> %d, boss hp %d -> %d, boss after player %d" % [x2, game.F[2].x, hp0, game.F[1].hp, game.boss_tgt])
	if furthest - x2 < 20:
		return fail("player 2 did not move")
	# player 1 goes down: the partner fights on, player 1 gets up again
	game.F[0].hp = 0.0
	game.set_st(game.F[0], "ko")
	await frames(30)
	say("P1 down: ph=%s down=%s tgt=%d" % [game.ph, game.coop_down, game.boss_tgt])
	if game.ph != "fight" or game.boss_tgt != 2:
		return fail("co-op ended when one player fell")
	var t0 = Time.get_ticks_msec()
	while game.F[0].hp <= 0 and Time.get_ticks_msec() - t0 < 16000 and game.ph == "fight":
		game.F[2].hp = maxf(game.F[2].hp, 50.0)   # the partner holds on meanwhile
		await process_frame
	if game.F[0].hp <= 0:
		return fail("player 1 never got up: ph=%s down=%s P2 hp=%d st=%s" % [game.ph, game.coop_down, game.F[2].hp, game.F[2].st])
	say("P1 back: hp %d st %s" % [game.F[0].hp, game.F[0].st])
	game.F[2].hp = game.F[2].hpmax
	var bh = game.F[1].hp
	t0 = Time.get_ticks_msec()
	while game.F[1].hp >= bh and Time.get_ticks_msec() - t0 < 8000:
		game.F[2].hp = maxf(game.F[2].hp, 50.0)
		await process_frame
	say("boss hp %d -> %d (players' hits)" % [bh, game.F[1].hp])
	game.F[1].hp = 1.0
	game.knock_out(game.F[2], game.F[1])
	if not await until(func(): return not game.mp_playing, 1800):
		return fail("boss death did not end the match")
	say("over: " + net.result + " stage=" + net.stage + " coop=" + str(game.coop) + " F=" + str(game.F.size()))
	if not await until(func(): return not net.connected, 5000):
		return fail("guest did not leave")
	say("NET TEST HOST OK")
	quit(0)

func _coop_guest() -> void:
	net.join("127.0.0.1")
	if not await until(func(): return net.connected, 900):
		return fail("could not connect")
	if not await until(func(): return net.mode == "coop", 900):
		return fail("mode never switched")
	net.pick(14)
	if not await until(func(): return net.stage == "vote", 900):
		return fail("no vote stage")
	net.vote("106")
	if not await until(func(): return game.mp_playing and game.ph == "fight", 2400):
		return fail("no fight, ph=" + game.ph)
	say("me=%d F=%d boss=%s map=%s nick=%s" % [game.me(), game.F.size(), game.F[1].bkey, game.map, game.F[2].nick])
	if game.me() != 2 or game.F.size() != 3:
		return fail("guest is not player 2 of a co-op fight")
	Input.action_press("right")
	var n = 0
	while absf(game.F[2].x - game.F[1].x) > 90 and n < 300 and game.mp_playing:
		await process_frame
		n += 1
	Input.action_release("right")
	while game.mp_playing:
		Input.action_press("punch")
		await frames(3)
		Input.action_release("punch")
		await frames(12)
	say("over: " + net.result + " avail=" + str(game.avail.get("punch")))
	await frames(30)
	net.leave()
	await frames(10)
	say("NET TEST GUEST OK")
	quit(0)
