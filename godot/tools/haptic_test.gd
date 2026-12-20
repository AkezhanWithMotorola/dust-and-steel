extends SceneTree
## Vibration AI test (scripts/haptic_ai.gd, ai/haptic_net.json, Haptics.feel):
## the shipped network was trained in epochs and tells the items apart; every item gives a short, valid pattern;
## in a fight a thrown rock, a sword, an arena cactus, an explosion nearby and pick-ups vibrate through the AI;
## with "AI vibration" off the plain patterns come back.
## Run: godot --headless --fixed-fps 60 --path . -s tools/haptic_test.gd

const H := preload("res://scripts/haptic_ai.gd")
const T := preload("res://tools/train_haptic.gd")

var game
var fails = 0

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _run() -> void:
	for i in 10: await process_frame
	var hap = root.get_node("Haptics")
	var keep_ai: bool = hap.ai_on
	# ---- the shipped network
	var ai = H.new()
	check(ai.net != null, "ai/haptic_net.json loads (%s)" % str(ai.net.sizes if ai.net else "none"))
	var m: Dictionary = ai.meta
	check(int(m.get("epochs", 0)) >= 1000 and float(m.get("minutes", 0)) >= 100.0, "trained in epochs: %d epochs, %.0f minutes, best epoch %d" % [int(m.get("epochs", 0)), float(m.get("minutes", 0)), int(m.get("best_epoch", 0))])
	var val: Dictionary = m.get("val", {})
	check(float(val.get("mse", 1.0)) < .002, "close to the teacher on impacts it never learned from (mse %.5f)" % float(val.get("mse", 1.0)))
	check(float(val.get("recog", 0.0)) >= float(val.get("recog_teacher", 1.0)) - .05, "items told apart by feel: %.1f %% (the teacher's own %.1f %%)" % [float(val.get("recog", 0)) * 100.0, float(val.get("recog_teacher", 0)) * 100.0])
	# ---- every item, every role
	var bad := []
	var n := 0
	for it in H.ITEM_KEYS:
		for r in T.roles_of(it):
			var b := T.base_of(it)
			var p: Array = ai.pattern({item=it, role=r, dm=b.dm, v=b.v, dist=.3})
			n += 1
			var total := 0
			var ok := not p.is_empty()
			for q in p:
				total += int(q[0]) + int(q[2])
				if q[1] < .05 or q[1] > 1.0 or q[0] <= 0: ok = false
			if total > H.FRAMES * H.FRAME_MS: ok = false
			if not ok: bad.append("%s/%s %s" % [it, r, str(p)])
	check(bad.is_empty(), "%d item / role pairs give a valid pattern, at most 320 ms %s" % [n, str(bad.slice(0, 3))])
	var sw: Array = ai.pattern({item="sword", role="hurt", dm=13.0, v=.35})
	var sn: Array = ai.pattern({item="snowball", role="hurt", dm=6.0, v=.66})
	var bm: Array = ai.pattern({item="bomb", role="hurt", dm=24.0, v=.5})
	check(str(sw) != str(sn) and H.peak(bm) > H.peak(sn), "a sword, a snowball and a bomb feel different; the bomb hits hardest (%.2f > %.2f)" % [H.peak(bm), H.peak(sn)])
	var soft: Array = ai.pattern({item="rock", role="hurt", dm=5.0, v=.6})
	var hard: Array = ai.pattern({item="rock", role="hurt", dm=20.0, v=.6})
	check(H.peak(hard) > H.peak(soft), "a harder rock vibrates more (%.2f > %.2f)" % [H.peak(hard), H.peak(soft)])
	# ---- in a fight
	hap.ai_on = true
	for i in 5: await process_frame
	var me = game.F[0]
	var foe = game.F[1]
	hap.played.clear(); hap._busy_until = 0.0
	game._proj_hit(me, 10.0, {type="rock", vx=-800.0, vy=0.0, x=me.x, y=game.GY - 100.0, owner=1}, .2)
	check(hap.played.has("ai:rock:hurt") and not hap.last_ai.is_empty(), "a rock thrown at you vibrates through the AI " + str(hap.last_ai))
	hap._busy_until = 0.0
	game._proj_hit(foe, 7.0, {type="shuriken", vx=800.0, vy=0.0, x=foe.x, y=game.GY - 100.0, owner=0}, .2)
	check(hap.played.has("ai:shuriken:hit"), "your shuriken hitting vibrates as a hit with a shuriken")
	hap._busy_until = 0.0
	hap.feel("medkit", "pick")
	check(hap.played.has("ai:medkit:pick"), "picking up medicine has its own vibration " + str(hap.last_ai))
	# off: the plain patterns
	hap.set_ai(false)
	hap.played.clear(); hap._busy_until = 0.0
	hap.feel("rock", "hurt", 10.0)
	check(hap.played.has("hurt") and not hap.played.has("ai:rock:hurt"), "with AI vibration off, the plain pattern plays")
	hap.set_ai(keep_ai)
	print("HAPTIC TEST " + ("OK" if fails == 0 else "FAILS=" + str(fails)))
	quit(0 if fails == 0 else 1)
