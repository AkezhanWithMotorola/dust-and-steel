extends SceneTree
## godot --headless --fixed-fps 60 -s tools/deimas_test.gd
const DT := 1.0 / 60
var g
var f
var o
var failures := 0

func _initialize() -> void:
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	run()

func check(ok: bool, name: String) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok: failures += 1

func fresh(rival := 5) -> void:
	g.ui.hide_all()
	g.sel = [20, rival]
	g.wins = [0,0]
	g.round_n = 1
	g.match_map = "canyon"
	g.ph = "intro"
	g.start_round()
	g.ph = "fight"
	g.ai.passive = true
	g.drop_t = 90
	f = g.F[0]
	o = g.F[1]
	f.en = 100.0
	f.x = 330.0
	o.x = 610.0

func step(n: int) -> void:
	for i in n: g.step(DT)

func press(action: String) -> void:
	Input.action_press(action)
	step(1)
	Input.action_release(action)
	step(1)

func cast(slot: int) -> void:
	g.spell_pick = slot
	press("special")

func run() -> void:
	for i in 5: await process_frame
	g.set_process(false)
	seed(705)
	fresh()
	check(g.owns(20) and f.ch.key == "deimas" and g.D.roster(0).has(20), "free fighter and stable id")
	press("punch")
	check(f.sigil.menu > 0 and f.atk == "p", "punch still works and reveals the selector")
	var touch := InputEventScreenTouch.new()
	touch.position = Vector2(320,140)
	touch.pressed = true
	g.ui._input(touch)
	press("special")
	step(35)
	check(not f.sigil.echo.is_empty() and f.sigil.echo.kind == 1 and f.en < 100, "tap Zeus, buffered cast")
	step(270)
	check(o.hp < o.hpmax and f.sigil.echo.is_empty(), "Zeus hits and expires")
	fresh()
	cast(0)
	step(51)
	check(o.roots_t > 0 and o.hp < o.hpmax, "Shaman roots a grounded foe")
	fresh()
	f.hp -= 18
	var before: float = f.hp
	cast(2)
	step(897)
	check(f.ch.key == "guard" and f.id == 20 and f.hpmax == g.Deimas.form_hp(o.id) and f.sigil.keep.hp == before and f.sigil.keep.hpmax == 96,
		"stolen form has its own health (%d) and keeps identity; his own waits (%d)" % [f.hpmax, f.sigil.keep.hp])
	check(g.Specials.kind(f) == "stance", "stolen form uses opponent special")
	var snap = g.NetSync.snapshot(g)
	step(3)
	check(f.ch.key == "deimas" and f.sigil.form == -1 and f.hp == before and f.hpmax == 96, "form expires at 15 s, his own health is back")
	g.NetSync.apply(g, snap)
	check(g.F[0].ch.key == "guard", "network snapshot restores copied form")
	for k in [4,5]:
		fresh()
		cast(k)
		check(f.ch.key == ("fox" if k == 4 else "raven"), "selected form %d" % k)
	fresh()
	o.vx = -155.0
	var t: float = g.timer
	var phase: float = g.pT
	var anim: float = o.anim
	var x: float = o.x
	cast(3)
	Input.action_press("right")
	step(58)
	Input.action_release("right")
	press("punch")
	step(237)
	check(g.stopper == 0 and is_equal_approx(o.anim, anim) and o.x == x and t == g.timer and g.pT == phase, "freeze holds enemy, arena and clock")
	check(f.x > 400 and o.hp < o.hpmax, "caster moves and lands a hit")
	check(not g.avail_of(o, f).punch and g.avail_of(f, o).kick and not g.avail_of(f, o).grab, "only the caster has active controls")
	step(1)
	check(g.stopper == -1 and g.stop_left == 0, "time resumes at five seconds")
	step(5)
	check(o.anim > anim and g.timer < t, "opponent and clock resume")
	f.en = 100.0
	cast(3)
	check(g.stopper == -1 and f.en == 100, "time stop once per round without wasting energy")
	fresh()
	cast(3)
	fresh()
	check(g.stopper == -1 and not f.sigil.used, "round reset clears all spells")
	o.shield_t = 1
	cast(3)
	check(g.stopper == -1 and not f.sigil.used and f.en == 100, "protected target does not waste time stop")
	fresh()
	var packet := {h={left=false, right=false, block=false, punch=false}, c={spell=1, choice=1, special=1}}
	var last := {}
	var event = g.NetSync.host_input(packet, last)
	check(event.spell == 1 and event.sp and g.NetSync.host_input(packet, last).spell == -1, "guest selection arrives exactly once")
	fresh()
	o.x = f.x + 68
	o.hp = 5
	cast(3)
	press("punch")
	step(16)
	check(g.stopper == -1 and o.hp <= 0, "a knockout releases time")
	fresh()
	o.x = f.x + 70
	o.hp = 4
	g.start_finish(f, o)
	step(180)
	check(g.fin == null and o.hp <= 0, "Last Second finishes the round")
	fresh()
	g.loading = {ph="hold", n=0, t=1.0, done=.4}
	var original = g.Render.Ink.tip(g)
	touch.position = Vector2(480, 430)
	g.ui._input(touch)
	check(original != g.Render.Ink.tip(g), "eligible tap changes loading tip")
	check(g.loading.t == 1.0 and g.loading.done == .4, "changing tips does not skip loading")
	print("DEIMAS TEST ", "OK" if failures == 0 else "FAILED")
	quit(1 if failures else 0)
