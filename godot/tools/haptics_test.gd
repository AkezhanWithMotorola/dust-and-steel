extends SceneTree
var fails := 0

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: fails += 1

func _initialize() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	var h = root.get_node("Haptics")
	var previous = h.enabled
	h.enabled = true
	h.stop()
	h.play("ko")
	var start: int = h._next_ms - 150
	check(h._queue.size() == 3, "first beat is immediate")
	h.play("tap")
	check(h._queue.size() == 3, "tap cannot cancel KO")
	h._advance(start + 220)
	check(h._next_ms == start + 250 and h._queue.size() == 2, "a late frame skips an expired beat")
	h._advance(start + 260)
	check(h._next_ms == start + 320, "deadlines do not drift")
	h.set_enabled(false)
	check(h._queue.is_empty() and h._busy_until == 0, "disabling cancels pending beats")
	h.set_enabled(true)
	h._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	h.play("wave")
	check(h._queue.is_empty(), "no rumble in background")
	h._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	h.enabled = false
	game.ph = "intro"
	game.start_round()
	game.ph = "fight"
	var a = game.F[0]
	var b = game.F[1]
	game.start_atk(b, "p", 1)
	game.upd(b, a, {}, .08)
	check(not b.beat_done, "miss has no impact beat")
	a.x = b.x - 60
	game.upd(b, a, {}, .01)
	check(b.beat_done and h.played.back() == "foe_beat1", "late contact gives one combo beat")
	game._guest_feel()
	b.st = "block"
	b.hp -= 1
	game._guest_feel()
	check(h.played.back() == "block", "guest feels a block for chip damage")
	h.set_enabled(previous)
	quit(1 if fails else 0)
