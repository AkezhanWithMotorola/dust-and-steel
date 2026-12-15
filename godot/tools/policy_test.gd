extends SceneTree
var fails := 0

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var brain = load("res://scripts/ai.gd").new(false)
	var fighter = load("res://scripts/fighter.gd")
	check(brain.valid_policy(brain.policy), "bundled neural weights load")
	if fails:
		quit(1)
		return
	var model = brain.policy
	check(model.meta.rounds == 1000 and model.meta.decisions > 0, "completed training series")
	var p = fighter.new(0, 0)
	var b = fighter.new(1, 5)
	var pr = brain.predict("n")
	p.x = b.x - 75
	var x = brain.features(pr.p, b, p, 180)
	check(x.size() == brain.INPUTS and brain.activate(x).all(func(v): return is_finite(v)), "finite game features and hidden state")
	var bad = model.duplicate(true)
	bad.hidden[0].pop_back()
	check(not brain.valid_policy(bad) and not brain.valid_policy({}), "incompatible models rejected")
	# Force a high score to verify that inference affects choices but cannot bypass legality.
	var allowed = func(r): return r in ["block", "kick"]
	model.output[brain.RESP.find("grab")][-1] = 200.0
	model.output[brain.RESP.find("block")][-1] = 100.0
	check(brain.choose(pr, 0.0, allowed, x) == "block", "network only selects legal responses")
	brain.policy = {}
	for a in brain.ACTS: brain.q[a].kick = 2.0
	check(brain.choose(pr, 0.0, allowed, x) == "kick", "fallback uses the Q-table")
	quit(1 if fails else 0)
