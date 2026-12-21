extends RefCounted
## The caster keeps his identity, inventory and network slot in every form. A form (a copy of the rival, the fox,
## the raven) has its own health (form_hp): blows taken in the form wear the form down, never Deimas himself.
## When the form's health runs out it breaks and Deimas is back with the health he had. Hamilion's own
## changes of form (it copies bosses) do not work this way: it keeps one health bar.
const D := preload("res://scripts/data.gd")
const Specials := preload("res://scripts/specials.gd")
const ID := 20
const NAMES := ["dm_shaman", "dm_zeus", "dm_soul", "dm_time", "n_fox", "n_raven"]
const SOUL := 15.0
const STOP := 5.0
const CARD_W := 106
const TOP := 114
const LEFT := (D.W - CARD_W * 6) / 2
const GOLD := Color("#ffd681")
const JADE := Color("#80f4bd")
const SKY := Color("#9ddfff")

static func ready(g, f) -> bool:
	return (f.id == ID and f.hp > 0 and not f.overboard and g.ph == "fight" and g.loading == null
		and g.cut == null and g.grab == null and g.fin == null and g.stopper < 0)

static func restore(f) -> void:
	f.sigil.form = -1
	f.sigil.life = 0.0
	var keep: Dictionary = f.sigil.get("keep", {})
	if not keep.is_empty():
		# back in his own body: his own health, untouched by what the form took
		f.hpmax = float(keep.hpmax)
		f.hp = float(keep.hp)
		f.lag = f.hp
		f.leak = 0.0
		f.sigil.keep = {}
	f.refresh_form()

## The health of a form: 60 % of the copied fighter's, between 40 and 80.
static func form_hp(form_id: int) -> float:
	return clampf(float(D.char_of(form_id).hp) * .6, 40.0, 80.0)

## True when f wears a form with its own health.
static func in_form(f) -> bool:
	return f.id == ID and not f.sigil.get("keep", {}).is_empty()

## A form whose health ran out breaks instead of knocking Deimas out. Returns true when it broke.
static func guard(g, f) -> bool:
	if not in_form(f) or f.hp > 0:
		return false
	restore(f)
	f.atk = ""
	f.vx = -f.face * 160.0
	g.set_st(f, "hurt")
	g.sparks(f.x, D.GY - 100, JADE, 26, f.face)
	g.sfx("whoosh", f)
	g.callout(f, Lang.t("dm_form_broken"), JADE)
	if f.i == 0: Haptics.play("hurt_heavy")
	return true

static func controls(g, f, input: Dictionary, dt: float) -> void:
	if f.id != ID or g.stopper >= 0: return
	var s: Dictionary = f.sigil
	s.menu = maxf(0, s.menu - dt)
	if s.life > 0:
		s.life = maxf(0, s.life - dt)
		if s.life == 0:
			restore(f)
			g.sparks(f.x, D.GY - 90, JADE, 12, f.face)
		else:
			return
	if not ready(g, f) or f.roots_t > 0 or f.hidden or f.st not in ["idle", "walk", "block", "atk"]:
		s.queue = 0.0
		return
	if input.pp and not input.get("fin", false):
		s.menu = 3.2
	var choice := int(input.get("spell", -1))
	if choice >= 0 and choice < NAMES.size():
		s.choice = choice
		s.menu = 1.1
	if input.sp and f.en >= 100:
		s.queue = .65
	if s.queue > 0:
		s.queue = maxf(0.0, s.queue - dt)
		input.sp = false
		if f.y >= 0 and f.atk == "" and not input.b and not input.up:
			cast(g, f, g.foe(f))
	elif input.sp:
		s.menu = 3.2
		input.sp = false

static func cast(g, f, o) -> void:
	var s: Dictionary = f.sigil
	s.queue = 0.0
	if not ready(g, f) or f.en < 100 or f.hidden or f.roots_t > 0 or f.y < 0 or o.hidden or o.overboard or o.hp <= 0:
		return
	if s.choice == 3 and (s.used or o.shield_t > 0):
		g.callout(f, Lang.t("dm_unavailable"), GOLD)
		return
	f.en = 0.0
	s.menu = 0.0
	f.vx = 0.0
	g.sfx("whoosh", f)
	g.sparks(f.x, D.GY - 95, JADE, 22, f.face)
	g.callout(f, Lang.t(NAMES[s.choice]), JADE)
	match int(s.choice):
		0, 1:
			s.echo = {kind=s.choice, x=f.x, face=f.face, t=0.0, cd=.65, left=3, flash=0.0, target=o.x}
		2, 4, 5:
			s.form = o.id if s.choice == 2 else (0 if s.choice == 4 else 17)
			s.life = SOUL
			# the form gets its own health; his own waits until the form ends
			if s.get("keep", {}).is_empty():
				s.keep = {hp=f.hp, hpmax=f.hpmax}
			f.hpmax = form_hp(s.form)
			f.hp = f.hpmax
			f.lag = f.hp
			f.leak = 0.0
			f.refresh_form()
			if f.ch.get("turret", false): f.ammo = D.TURRET.ammo
		3:
			s.used = true
			g.stopper = f.i
			g.stop_left = STOP
			g.sfx("crank", f)
			return
	g.set_st(f, "spec")
	f.spk = "echo"
	f.spx = {}
	f.atk = ""

static func echo_step(g, f, dt: float) -> void:
	if f.id != ID or f.sigil.echo.is_empty(): return
	var e: Dictionary = f.sigil.echo
	if f.hp <= 0 or g.ph != "fight":
		f.sigil.echo = {}
		return
	if g.cut != null or g.fin != null or g.grab != null: return
	var o = g.foe(f)
	e.t += dt
	e.flash = maxf(0.0, e.flash - dt)
	if e.t >= 6.5 or (e.left == 0 and e.flash <= 0):
		f.sigil.echo = {}
		return
	var edge := 180.0 if g.map == "ship" else 55.0
	e.face = 1.0 if o.x >= e.x else -1.0
	var shaman: bool = e.kind == 0
	var dest := clampf(o.x - e.face * (110 if shaman else 215), edge, D.W - edge)
	e.x = move_toward(e.x, dest, dt * 240)
	if e.cd > .22: e.target = o.x
	e.cd -= dt
	if e.cd > 0 or e.left <= 0 or o.hidden: return
	if shaman and absf(e.x - o.x) > 200:
		e.cd = .3
		return
	e.cd = 1.55
	e.flash = .28
	e.left -= 1
	var col := JADE if shaman else SKY
	g.sfx("crank" if shaman else "laser", f)
	g.sparks(e.target, D.GY - 30, col, 15, e.face)
	if absf(e.target - o.x) > (65 if shaman else 47) or (shaman and o.y < -50): return
	if Specials.hit(g, f, o, 5.0 if shaman else 8.0, e.face, 70, 0, .25, col, false, []):
		if shaman and o.st == "hurt": o.roots_t = .72

## The normal world step is suspended. Only the caster advances. Don't let
## grabs, parries or cutscenes acquire a second timeline while time is stopped.
static func frozen_step(g, raw: Dictionary, other: Dictionary, dt: float) -> void:
	var f = g.F[g.stopper]
	var o = g.foe(f)
	var action := raw if f.i == 0 else other
	for k in ["fin", "gb", "ul", "sp", "q", "mx"]: action[k] = false
	g.stop_left = maxf(0.0, g.stop_left - dt)
	g.upd(f, o, action, dt)
	if g.map == "ship": f.x = clampf(f.x, 164, D.W - 164)
	if absf(f.y - o.y) < 70 and absf(f.x - o.x) < 46:
		var dir := 1.0 if f.x > o.x else -1.0
		var edge := 164.0 if g.map == "ship" else 50.0
		if o.x + dir * 46 < edge or o.x + dir * 46 > D.W - edge: dir = -dir
		f.x = o.x + dir * 46
	g.hitstop = 0.0
	if g.stop_left <= .00001 or f.hp <= 0 or o.hp <= 0 or g.ph != "fight":
		g.stopper = -1
		g.stop_left = 0.0
		g.sfx("clang", f)

static func pick_at(pos: Vector2) -> int:
	if not Rect2(LEFT, TOP, CARD_W * 6, 61).has_point(pos): return -1
	return int((pos.x - LEFT) / CARD_W)

# Animated spirit silhouettes and their telegraphs are world-space, the selector is HUD-space.
static func echoes(g, pn) -> void:
	for f in g.F:
		if f.id != ID: continue
		if f.sigil.life > 0:
			pn.ellipse(Vector2(f.x, D.GY + f.y), 46, 6, Color(JADE, .4))
			pn.ring(Vector2(f.x, D.GY + f.y - 205), 10, JADE, 3, -PI/2, -PI/2 + TAU * f.sigil.life / SOUL)
		var e: Dictionary = f.sigil.echo
		if e.is_empty(): continue
		var shaman: bool = e.kind == 0
		var c := JADE if shaman else SKY
		var dark := Color("#184841") if shaman else Color("#283665")
		var h := Vector2(e.x, D.GY - 162 + 6 * sin(e.t * 3))
		pn.alpha = .92 * smoothstep(0.0, .3, e.t)
		pn.ellipse(h, 41, 58, Color(c, .13))
		pn.push(Transform2D(0, Vector2(e.face, 1), 0, h))
		pn.tri(Vector2(0, 2), Vector2(-43, 134), Vector2(28, 111), dark)
		for i in 4:
			var x := -31 + i * 14
			pn.tri(Vector2(x, 86), Vector2(x + 8, 125 + sin(e.t * 5 + i) * 14), Vector2(x + 15, 85), dark)
		pn.line(Vector2(-9, 26), Vector2(32, 47 - 90 * e.flash), dark, 19)
		pn.line(Vector2(-4, 20), Vector2(-18, 87), c, 3)
		pn.circ(Vector2(0, 0), 22, dark)
		if shaman:
			for i in 5:
				var d := Vector2.from_angle(-PI * .9 + i * PI * .2)
				pn.tri(d * 16 - d.orthogonal() * 5, d * (48 - abs(2-i) * 4), d * 16 + d.orthogonal() * 5, c)
			pn.line(Vector2(38, 110), Vector2(38, 0), c, 4)
			pn.ring(Vector2(38, -9), 10, c, 3)
			pn.tri(Vector2(-16, -7), Vector2(17, -7), Vector2(4, 26), GOLD)
		else:
			for i in 6:
				pn.circ(Vector2(-22 + i * 7, -12 - sin(i * .6) * 10), 11, Color("#f4f3eb"))
			pn.tri(Vector2(-15, 8), Vector2(17, 8), Vector2(4, 45), Color.WHITE)
			pn.polyline(PackedVector2Array([Vector2(51,-18), Vector2(30,41), Vector2(48,34), Vector2(32,84)]), GOLD, 6)
		pn.line(Vector2(1,0), Vector2(14,-3), dark if shaman else GOLD, 4)
		pn.pop()
		if e.cd < .22 or e.flash > 0:
			var p := Vector2(e.target, D.GY)
			pn.ellipse(p, 46, 7, Color(c, .65))
			if e.flash > 0:
				pn.alpha = e.flash / .28
				if shaman:
					for i in [-1, 0, 1]:
						pn.tri(p + Vector2(i*25-12,0), p + Vector2(i*17,-83), p + Vector2(i*25+12,0), c)
				else:
					var pts := PackedVector2Array([p])
					for i in range(1, 14): pts.append(p + Vector2(sin(i*9.4 + e.t * 60) * 21, -40*i))
					pn.polyline(pts, c, 15)
					pn.polyline(pts, Color.WHITE, 5)
		pn.alpha = 1.0

static func hud(g, pn, label: Callable) -> void:
	if g.ph != "fight" or g.loading != null: return
	if g.stopper >= 0:
		pn.rect(0, 0, D.W, D.H, Color(.06,.32,.35,.2))
		var center := Vector2(D.W/2, 158)
		pn.circ(center, 38, Color("#142936"))
		for j in 12:
			var v := Vector2.from_angle(j * PI / 6)
			pn.line(center + v * 30, center + v * 34, JADE, 2)
		pn.ring(center, 40, JADE, 4, -PI/2, -PI/2 + TAU * g.stop_left / STOP)
		label.call(pn.ci, center, "%.1f" % g.stop_left, 20, Color.WHITE)
		return
	var f = g.F[g.me()]
	if not ready(g, f): return
	var s: Dictionary = f.sigil
	if s.menu <= 0:
		var txt := Lang.t(NAMES[s.choice])
		if s.life > 0: txt = Lang.t("n_" + f.ch.key) + "  %.1f" % s.life
		elif s.choice == 3 and s.used: txt = Lang.t("dm_unavailable")
		label.call(pn.ci, Vector2(480, 105), txt, 15, JADE, 0, 4)
		return
	pn.rrect(LEFT-6, TOP-5, CARD_W * 6 + 12, 89, 12, Color(.06,.07,.12,.94))
	for i in NAMES.size():
		var x: float = LEFT + CARD_W * (i + .5)
		var active: bool = s.choice == i
		var ink := Color("#142631") if active else Color.WHITE
		var col := JADE if active else Color("#303042")
		if i == 3 and s.used: col = Color("#967979")
		pn.rrect(x - 51, TOP, 102, 56, 8, col)
		label.call(pn.ci, Vector2(x, TOP + 16), str(i+1) + "  " + Lang.t(NAMES[i]), 12, ink)
		var sub := Lang.t("dm_ally")
		if i == 3: sub = "—" if s.used else "5 " + Lang.t("dm_sec")
		elif i >= 2: sub = Lang.t("dm_copy") + " 15 " + Lang.t("dm_sec")
		label.call(pn.ci, Vector2(x, TOP+38), sub, 11, ink if active else GOLD)
	label.call(pn.ci, Vector2(480, TOP + 69), Lang.t("dm_cast") + "  ·  %d%%" % int(f.en), 13, Color.WHITE)
