extends RefCounted
## Beach and ship life.
## Beach: gulls fly over and drop eggs (a cracked egg on the head wounds and slows), sometimes a chick hatches
## and runs off, and a ship sails in and docks. It waits BOARD_WAIT seconds: whoever presses "Board!" (the player,
## player 2, or the bot when it feels like it) takes the fight aboard. Nobody presses: the ship sails away.
## Ship: the deck rocks (fighters slide to the low side), big waves shake everyone, fish jump onto the deck
## and make fighters slip, and whoever goes over the side loses the round.

const D := preload("res://scripts/data.gd")
const GY := D.GY
const DECK_L := 150.0
const DECK_R := 810.0
const WATER_Y := 64.0          # how far below the deck the water line is
const DOCK_X := 640.0          # where the ship stops on the beach
const PLANK_X := 760.0         # foot of the gangplank on the sand
const BOARD_WAIT := 6.0        # how long the docked ship waits for someone to press "Board!"
const LEAVE_T := 5.0           # how long it takes to sail out of sight

var g                          # the game
var gulls: Array = []
var eggs: Array = []
var chicks: Array = []
var fish: Array = []
var splashes: Array = []
var gull_t = 3.0
var fish_t = 4.0
var wave_t = 9.0
var wave_k = 0.0               # 0..1 size of the current big wave
var tilt = 0.0                 # deck angle, radians
var heave = 0.0                # deck bob, pixels
var sway_side = 0              # last sway extreme (for haptics)
var drift = 0.0                # sailing scroll for the background
var ship = {}                  # beach ship event: {st, x, t, at, init}
var voyage_t = 0.0
var falling: Array = []        # fighters going overboard: {f, t, vy}

func _init(game) -> void:
	g = game

## A new match: the ship has not come yet.
func new_match() -> void:
	ship = {st="none", x=1300.0, t=0.0, at=8.0 + randf() * 9.0, init=-1}

## A new round on the current map.
func reset() -> void:
	gulls = []; eggs = []; chicks = []; fish = []; splashes = []; falling = []
	gull_t = 2.0 + randf() * 2.0
	fish_t = 3.0 + randf() * 2.0
	wave_t = 7.0 + randf() * 4.0
	wave_k = 0.0
	if g.map == "beach" and ship.get("st", "none") == "none":
		ship.st = "wait"

# ------------------------------------------------------------------ main step (after the fighters moved)
func step(dt: float) -> void:
	for s in splashes: s.t += dt
	splashes = splashes.filter(func(s): return s.t < s.l)
	if g.map == "beach":
		_gulls(dt)
		_eggs(dt)
		_chicks(dt)
		_ship_event(dt)
	elif g.map == "ship":
		drift += dt
		_rock(dt)
		_fish(dt)
		_gulls(dt)
		_eggs(dt)
		_overboard(dt)

# ------------------------------------------------------------------ gulls and eggs
func _live() -> bool:
	return g.ph == "fight" and g.cut == null and g.fin == null and g.grab == null

func _gulls(dt: float) -> void:
	var fight: bool = _live()
	gull_t -= dt
	if gull_t <= 0 and gulls.size() < 3:
		gull_t = 3.5 + randf() * 4.0
		var from_l = randf() < .5
		var tgt = g.F[randi() % 2]
		gulls.append({x=-60.0 if from_l else D.W + 60.0, y=70.0 + randf() * 70.0, vx=(150.0 + randf() * 70.0) * (1 if from_l else -1), ph=randf() * 6.0,
			tgt=tgt, egg=fight and randf() < .85, cry=randf() * 1.5})
		g.sfx("gull", {x=-60.0 if from_l else D.W + 60.0, y=100.0}, -10.0)
	for q in gulls:
		q.x += q.vx * dt
		q.y += sin(g.now * 2.0 + q.ph) * 14.0 * dt
		q.cry -= dt
		if q.cry <= 0:
			q.cry = 2.0 + randf() * 2.0
			g.sfx("gull", q, -12.0)
		# drop the egg a little ahead of the target so it lands on the head
		if q.egg and fight:
			var f = q.tgt
			var lead: float = f.x + f.vx * .45
			if absf(q.x - lead) < 18.0 and not f.hidden:
				q.egg = false
				eggs.append({x=q.x, y=q.y + 8.0, vx=q.vx * .25, vy=40.0, r=0.0, land=false, t=0.0})
				g.sfx("whoosh", q, -14.0)
	gulls = gulls.filter(func(q): return q.x > -100 and q.x < D.W + 100)

func _eggs(dt: float) -> void:
	for e in eggs:
		e.t += dt
		if e.land:
			continue
		e.vy += 900.0 * dt
		e.x += e.vx * dt
		e.y += e.vy * dt
		e.r += dt * 8.0
		# head hit
		for f in g.F:
			if not _live() or f.hidden or f.st == "ko" or f.boss or f.shield_t > 0:
				continue
			var sc: float = f.ch.get("scale", 1.0)
			var hy: float = GY + f.y - 150.0 * sc
			if absf(e.x - f.x) < 26.0 * sc and e.y > hy - 16 and e.y < hy + 30:
				_egg_hit(f, e)
				break
		if not e.land and e.y >= GY - 6:
			e.y = GY - 6; e.land = true; e.t = 0.0
			g.sfx("splat", e, -6.0)
			g.sparks(e.x, GY - 6, Color("#ffe27a"), 6, 1.0, 6.3)
			# sometimes the egg was a live one: a chick pops out and runs away
			if randf() < .35:
				var away: float = -1.0 if e.x < D.W / 2 else 1.0
				chicks.append({x=e.x, vx=away * (130.0 + randf() * 60.0), t=0.0, hop=0.0, wait=.7})
				g.sfx("peep", e, -4.0)
	eggs = eggs.filter(func(e): return not (e.land and e.t > 3.0) and not e.get("hit", false))

func _egg_hit(f, e: Dictionary) -> void:
	e["hit"] = true
	var o = g.foe(f)
	f.hp -= 5.0
	f.flash = .1
	f.yolk_t = 4.0
	f.slow_t = max(f.slow_t, 1.2)
	if f.atk == "" and f.st != "grab" and f.st != "grabbed" and not f.st.begins_with("fin"):
		g.set_st(f, "hurt")
		f.hurt_v = "high"
		f.stun = .45
	g.pop(f.x, GY + f.y - 240, Lang.t("egg_hit"), Color("#ffe27a"))
	g.sfx("splat", f)
	g.sparks(e.x, e.y, Color("#ffe27a"), 14, 1.0, 6.3)
	g.sparks(e.x, e.y, Color("#fffaf0"), 6, 1.0, 6.3)
	if f.i == 0: Haptics.play("egg")
	if f.hp <= 0:
		g.knock_out(o, f)

func _chicks(dt: float) -> void:
	for c in chicks:
		c.t += dt
		if c.wait > 0:
			c.wait -= dt
			continue
		c.x += c.vx * dt
		c.hop += dt * 16.0
	chicks = chicks.filter(func(c): return c.x > -40 and c.x < D.W + 40)

## A random chick wanders out of the dunes now and then.
func stray_chick() -> void:
	var from_l = randf() < .5
	chicks.append({x=-20.0 if from_l else D.W + 20.0, vx=(110.0 + randf() * 50) * (1 if from_l else -1), t=0.0, hop=0.0, wait=0.0})

# ------------------------------------------------------------------ the ship sails in (beach)
func _ship_event(dt: float) -> void:
	if g.boss_mode or g.boss_fight:
		return
	var st: String = ship.st
	if st == "wait":
		if g.ph == "fight" and 60.0 - g.timer >= ship.at:
			ship.st = "sail"; ship.t = 0.0; ship.x = 1300.0
			g.sfx("horn", {x=900.0, y=300.0}, -6.0)
			g.say("ship_sail")
		elif g.ph == "fight" and randf() < dt * .05:
			stray_chick()
	elif st == "sail":
		ship.t += dt
		var k: float = clampf(ship.t / 6.5, 0, 1)
		ship.x = lerpf(1300.0, DOCK_X, 1.0 - pow(1.0 - k, 3.0))
		if k >= 1.0:
			ship.st = "dock"; ship.t = 0.0
			g.sfx("thud", {x=DOCK_X, y=380.0}, -4.0)
			g.sfx("creak", {x=DOCK_X, y=380.0})
	elif st == "dock":
		ship.t += dt
		if ship.t > 1.2 and g.ph == "fight" and g.cut == null and g.grab == null and g.fin == null and g.F[0].st != "ko" and g.F[1].st != "ko" and g.F[0].hp > 0 and g.F[1].hp > 0:
			# the ship waits: the "Board!" button is up for BOARD_WAIT seconds
			ship.st = "call"; ship.t = 0.0; ship.t2 = 0.0; ship.init = -1
			# the bot: decides after a moment whether it wants to settle it aboard (more often when it is losing)
			var bot_wants: float = .35 + (.3 if g.F[1].hp < g.F[0].hp else 0.0)
			ship.bot_t = 1.2 + randf() * 3.6
			ship.bot_go = not g.mp_playing and randf() < bot_wants
			g.sfx("horn", {x=DOCK_X, y=330.0})
			g.say("ship_wait")
	elif st == "call":
		ship.t += dt
		if ship.init < 0:
			if ship.bot_go and ship.t >= ship.bot_t:
				press_board(1)
			elif ship.t >= BOARD_WAIT:
				# nobody wanted it: the ship pulls up the gangplank and sails away
				ship.st = "leave"; ship.t = 0.0
				g.sfx("horn", {x=DOCK_X, y=330.0}, -4.0)
				g.sfx("creak", {x=DOCK_X, y=380.0})
				g.say("ship_left")
		else:
			ship.t2 += dt
			if ship.t2 > 1.0 and g.ph == "fight" and g.cut == null and g.grab == null and g.fin == null:
				ship.st = "board"; ship.t = 0.0
				g.ph = "voyage"; g.pT = 0.0
				voyage_t = 0.0
				for f in g.F:
					f.atk = ""
				Haptics.play("wave")
	elif st == "leave":
		ship.t += dt
		var k: float = clampf(ship.t / LEAVE_T, 0, 1)
		ship.x = lerpf(DOCK_X, 1400.0, k * k)
		if k >= 1.0:
			ship.st = "gone"

## The docked ship is waiting for someone to press "Board!".
func can_board() -> bool:
	return ship.get("st", "") == "call" and int(ship.get("init", -1)) < 0 and g.ph == "fight"

## Seconds left before the ship leaves without anyone.
func board_left() -> float:
	return maxf(0.0, BOARD_WAIT - float(ship.get("t", 0.0)))

## Fighter i pressed "Board!" (the player, player 2 or the bot): the fight moves aboard.
func press_board(i: int) -> void:
	if not can_board():
		return
	ship.init = i
	ship.t2 = 0.0
	var f = g.F[i]
	g.callout(f, Lang.t("ship_call_e" if i == 1 else "ship_call_p"), Color("#8ad8ff"))
	g.sfx("horn", {x=DOCK_X, y=330.0})
	Haptics.play("select")

## The fighters run up the gangplank while the camera glides to the ship, then the ship loading screen wipes in.
func voyage(dt: float) -> void:
	voyage_t += dt
	var leader = g.F[max(0, ship.init)]
	for f in g.F:
		var tx: float = PLANK_X + (0.0 if f == leader else -70.0)
		if voyage_t < (.0 if f == leader else .35):
			continue
		var d: float = tx - f.x
		if absf(d) > 8:
			f.face = signf(d)
			if f.st != "walk": g.set_st(f, "walk")
			f.x += signf(d) * min(absf(d), 300.0 * dt)
		elif f.st == "walk":
			g.set_st(f, "idle")
	if voyage_t > 1.7 and g.loading == null:
		g.loading = {t=0.0, ph="in", n=randi() % Lang.arr("ship_tips").size(), done=0.0, ship=true}

## Behind the loading screen: the match continues on the deck, out at sea.
func board() -> void:
	g.match_map = "ship"
	g.map = "ship"
	g.props = g._make_props("ship")
	reset()
	tilt = 0.0; heave = 0.0; drift = 0.0; sway_side = 0
	g.F[0].x = 330.0; g.F[1].x = 630.0
	g.F[0].face = 1.0; g.F[1].face = -1.0
	for f in g.F:
		f.vx = 0.0; f.vy = 0.0; f.y = 0.0; f.atk = ""
		f.hidden = false
		g.set_st(f, "idle")
	g.drops = []; g.proj = []
	g.timer = max(g.timer, 40.0)
	g.ph = "fight"; g.pT = 0.0
	g.say("ship_go")
	ship.st = "gone"

# ------------------------------------------------------------------ ship: rocking deck, waves, fish
func _rock(dt: float) -> void:
	var t: float = drift  # start level on boarding, independent of loading time
	wave_k = max(0.0, wave_k - dt * .5)
	tilt = sin(t * .62) * .045 + sin(t * 1.37 + 1.0) * .015 + sin(t * 3.1) * .02 * wave_k
	heave = sin(t * .9) * 6.0 + sin(t * 2.2) * 2.0 + sin(t * 5.0) * 7.0 * wave_k
	# a gentle rumble on every roll, stronger when the deck leans further
	var side = 1 if tilt > .035 else (-1 if tilt < -.035 else 0)
	if side != 0 and side != sway_side:
		Haptics.play("sway")
		g.sfx("creak", {x=480.0, y=300.0}, -10.0)
	if side != 0: sway_side = side
	if not _live():
		return
	# fighters standing on the deck slide towards the low side
	for f in g.F:
		if f.hidden or f.y < 0 or f.st in ["ko", "grab", "grabbed", "fin", "fin_d"]:
			continue
		f.x += sin(tilt) * (210.0 if f.st == "hurt" else 120.0) * dt
	wave_t -= dt
	if wave_t <= 0:
		wave_t = 8.0 + randf() * 6.0
		big_wave()

func big_wave() -> void:
	wave_k = 1.0
	g.shake = max(g.shake, 10.0)
	g.sfx("wave", {x=480.0, y=480.0})
	Haptics.play("wave")
	var dir = 1.0 if randf() < .5 else -1.0
	for f in g.F:
		if f.hidden or f.st in ["ko", "grab", "grabbed", "fin", "fin_d"]:
			continue
		if f.y >= 0:
			f.vy = -220.0
			f.vx += dir * 260.0
	var sx: float = DECK_L - 20 if dir > 0 else DECK_R + 20
	for k in 30:
		g.parts.append({x=sx + (randf() - .5) * 60, y=GY - 10 - randf() * 30, vx=dir * (100 + randf() * 400), vy=-200 - randf() * 400, l=.9, t=0.0, c=Color(.75, .9, 1, .9), k="spark"})
	g.pop(480.0, 150.0, Lang.t("ship_wave"), Color("#8ad8ff"))

func _fish(dt: float) -> void:
	if _live():
		fish_t -= dt
		if fish_t <= 0 and fish.size() < 4:
			fish_t = 3.0 + randf() * 3.5
			var from_l = randf() < .5
			var tx: float = clampf(g.F[randi() % 2].x + (randf() - .5) * 160, DECK_L + 40, DECK_R - 40)
			var x0: float = DECK_L - 70 if from_l else DECK_R + 70
			var tt = .9 + randf() * .3
			fish.append({x=x0, y=GY + WATER_Y, vx=(tx - x0) / tt, vy=-(WATER_Y + 260.0) / tt * 1.6, air=true, t=0.0, life=9.0, flop=0.0, r=0.0,
				c=[Color("#6fb8e0"), Color("#e0a04f"), Color("#b0c4cc")][randi() % 3]})
			splash(x0, 1)
	for q in fish:
		q.t += dt
		if q.air:
			q.vy += 1100.0 * dt
			q.x += q.vx * dt
			q.y += q.vy * dt
			q.r = atan2(q.vy, q.vx)
			# a flying fish slaps whoever it meets
			for f in g.F:
				if not _live() or f.hidden or f.st == "ko" or f.shield_t > 0:
					continue
				if absf(q.x - f.x) < 26 and q.y > GY + f.y - 170 and q.y < GY + f.y - 20 and q.t > .2:
					slip(f, signf(q.vx), true)
					q.vx *= -.3; q.vy = -200
			if q.y >= GY - 6 and q.vy > 0 and q.x > DECK_L and q.x < DECK_R:
				q.y = GY - 6; q.air = false; q.vx = 0.0; q.r = 0.0
				g.sfx("flop", q)
			elif q.y > GY + WATER_Y + 20:
				q.life = -1.0
				splash(q.x, 1)
		else:
			q.life -= dt
			q.flop -= dt
			if q.flop <= 0:
				q.flop = .25 + randf() * .4
				q.r = (randf() - .5) * .9
				g.sfx("flop", q, -12.0)
			q.x += sin(tilt) * 60.0 * dt
			if q.x < DECK_L - 10 or q.x > DECK_R + 10:
				q.air = true; q.vy = 100.0; q.vx = signf(q.x - 480) * 80
			# stepping on a fish: down you go
			for f in g.F:
				if not _live() or f.shield_t > 0 or f.hidden or f.y < 0 or f.st in ["ko", "hurt", "grab", "grabbed", "fin", "fin_d", "leave", "win"]:
					continue
				var moving: bool = f.st == "walk" or absf(f.vx) > 60 or f.atk != ""
				if moving and absf(f.x - q.x) < 22:
					slip(f, f.face if absf(f.vx) < 30 else signf(f.vx), false)
					q.air = true; q.vy = -380.0; q.vx = -signf(f.vx + .01) * 160
					break
	fish = fish.filter(func(q): return q.life > 0)

func slip(f, dir: float, slapped: bool) -> void:
	if f.boss:
		return
	var o = g.foe(f)
	f.atk = ""
	g.set_st(f, "hurt")
	f.hurt_v = "low"
	f.stun = .75
	f.vx = dir * 430.0
	f.vy = -260.0
	f.hp -= 3.0 if slapped else 2.0
	f.flash = .08
	g.pop(f.x, GY + f.y - 230, Lang.t("fish_slap" if slapped else "fish_slip"), Color("#8ad8ff"))
	g.sfx("flop", f); g.sfx("thud", f, -6.0)
	if f.i == 0: Haptics.play("slip")
	if f.hp <= 0:
		g.knock_out(o, f)

func splash(x: float, n: int) -> void:
	splashes.append({x=x, t=0.0, l=.8 + n * .3, n=n})
	g.sfx("splash", {x=x, y=GY + WATER_Y}, -8.0 if n <= 1 else 0.0)
	for k in 8 * n:
		g.parts.append({x=x + (randf() - .5) * 30, y=GY + WATER_Y - 4, vx=(randf() - .5) * 260, vy=-180 - randf() * 320 * n, l=.8, t=0.0, c=Color(.8, .93, 1, .9), k="spark"})

# ------------------------------------------------------------------ overboard
## Five ways a body goes under (drawn under the water by SeaDraw.sunk):
## 0 like a stone, face down; 1 floats on its back, bobs, then slips under; 2 spins down in a corkscrew;
## 3 feet first, arms up, like a dropped soldier; 4 drifts off sideways with one hand reaching up.
const SINK_N := 5
const SINK_POSE := [
	{lean=0.0, fUa=.3, fFa=.4, bUa=-.3, bFa=.3, bTh=.2, bSh=-.2, fTh=-.1, fSh=-.1},
	{lean=0.0, fUa=1.6, fFa=1.8, bUa=-1.6, bFa=-1.8, bTh=-.35, bSh=-.1, fTh=.35, fSh=.1},
	{lean=.6, fUa=1.5, fFa=2.2, bUa=1.4, bFa=2.1, bTh=1.4, bSh=-1.8, fTh=1.5, fSh=-1.9},
	{lean=0.0, fUa=3.0, fFa=3.1, bUa=2.9, bFa=3.0, bTh=0.0, bSh=0.0, fTh=0.05, fSh=0.0},
	{lean=-.3, fUa=2.8, fFa=2.9, bUa=.2, bFa=.4, bTh=.3, bSh=-.4, fTh=-.2, fSh=-.3},
]
const SINK_ROT := [-1.5, 1.5, 0.0, 0.0, .3]
const SINK_T := 3.2

## Under the water: depth below the water line and the body's turn, per way of sinking.
func _sink(q: Dictionary, dt: float) -> void:
	var f = q.f
	q.u += dt
	var u: float = q.u
	var depth := 0.0
	match f.sink_v:
		0:
			depth = 40.0 + u * 120.0
			q.rot = lerpf(q.rot, -1.5 * f.face, 1.0 - exp(-4.0 * dt))
		1:
			depth = 6.0 + sin(u * 5.0) * 5.0 if u < 1.2 else 6.0 + (u - 1.2) * 70.0
			q.rot = lerpf(q.rot, 1.5 * f.face, 1.0 - exp(-6.0 * dt))
		2:
			depth = 30.0 + u * 90.0
			q.rot += dt * (6.0 - u)
		3:
			depth = 20.0 + u * 170.0
			q.rot = lerpf(q.rot, 0.0, 1.0 - exp(-8.0 * dt))
		4:
			depth = 15.0 + u * 45.0
			f.x = q.x0 + signf(q.vx) * u * 26.0
			q.rot = sin(u * 2.0) * .3
	f.y = WATER_Y + depth
	if randf() < dt * (14.0 if u < 1.0 else 5.0):   # bubbles rising from the body
		g.parts.append({x=f.x + (randf() - .5) * 30, y=GY + f.y - 60 - randf() * 60, vx=(randf() - .5) * 20, vy=-90.0, l=.7, t=0.0, c=Color(.85, .95, 1, .7), k="bubble"})
	if u >= SINK_T:
		q.done = true

## The share of a sinking body still visible through the water (0 once it is gone).
static func sunk_alpha(q: Dictionary) -> float:
	return clampf(1.0 - q.u / SINK_T, 0, 1) * .75
## Off the deck while flying from a hit or a slip: into the sea, and the round is lost.
func off_deck(f) -> bool:
	return g.map == "ship" and (f.x < DECK_L - 6 or f.x > DECK_R + 6)

func _overboard(dt: float) -> void:
	for f in g.F:
		if f.overboard or f.hidden or f.boss:
			continue
		# a knocked-out body keeps flying after the round is decided: it can still go over the side, dead
		var dead_fly: bool = f.st == "ko" and g.ph in ["fight", "ko", "end", "revive"] and g.fin == null and g.cut == null
		if not _live() and not dead_fly:
			continue
		if off_deck(f) and (f.st == "hurt" or f.st == "ko"):
			f.overboard = true
			f.atk = ""
			f.sink_v = randi() % SINK_N
			falling.append({f=f, t=0.0, vy=max(f.vy, -150.0), vx=signf(f.x - 480.0) * max(absf(f.vx), 140.0), under=false, u=0.0, rot=0.0})
			if g.ph == "fight": g.callout(g.foe(f), Lang.t("ship_over"), Color("#8ad8ff"))
			if f.i == 0: Haptics.play("overboard")
	for q in falling:
		var f = q.f
		q.t += dt
		if q.under:
			_sink(q, dt)
			continue
		if f.hidden:
			continue
		q.vy += 1400.0 * dt
		f.x += q.vx * dt
		f.vy = q.vy
		f.y = min(WATER_Y + 40, f.y + q.vy * dt) if q.t > .02 else f.y
		if f.hp <= 0 or f.st == "ko":
			# a body already out cold falls the way it will sink
			f.pose = SINK_POSE[f.sink_v]
			q.rot = lerpf(q.rot, SINK_ROT[f.sink_v] * f.face, 1.0 - exp(-5.0 * dt)) + (dt * 7.0 if f.sink_v == 2 else 0.0)
		if f.y >= WATER_Y - 10:
			f.hidden = true
			q.under = true
			q.u = 0.0
			q["x0"] = f.x
			f.pose = SINK_POSE[f.sink_v]
			splash(f.x, 3)
			g.shake = max(g.shake, 14.0)
			f.hp = 0.0
			if g.ph == "fight" and g.coop:
				pass   # co-op: the partner fights on, this one climbs back aboard later (game.gd _coop_step)
			elif g.ph == "fight":
				var w = 1 - f.i
				g.set_st(g.F[w], "idle")
				g.end_round(w, Lang.t("ship_drown", {p=g.pname(f)}))
