extends RefCounted
## Static game data: fighters, attacks, weapons, items, time-of-day palettes.

const W := 960.0
const H := 540.0
const GY := 468.0
const BOOT := Color("#e0344a")

static func c(h: String) -> Color:
	return Color(h)

static var CHARS: Array = [
	{key="fox", g="m", side=0, org=true, head="fox", tail="fox", main=Color("#ff7b22"), mainD=Color("#c4521a"), leg=Color("#1d6b6a"), legD=Color("#134847"), skin=Color("#f1c08e"), acc=Color("#2fd1b8"), bar=[Color("#ffb25c"), Color("#ff7b22")], hp=100.0, dm=1.0, spd=1.0, jmp=1.0, wp=""},
	{key="wolf", g="m", side=0, org=true, head="wolf", tail="fox", main=Color("#6f86a8"), mainD=Color("#47587a"), leg=Color("#2e3a52"), legD=Color("#1d2538"), skin=Color("#dde7f3"), acc=Color("#9fe8ff"), bar=[Color("#bfe4ff"), Color("#6f86a8")], hp=92.0, dm=1.2, spd=1.02, jmp=1.0, wp=""},
	{key="crane", g="m", side=0, org=true, head="bird", tail="feather", main=Color("#ece7dc"), mainD=Color("#b3ad9f"), leg=Color("#2a7f7a"), legD=Color("#1b5350"), skin=Color("#fffdf7"), acc=Color("#ffcf3a"), bar=[Color("#fff0b8"), Color("#e8d27a")], hp=86.0, dm=0.85, spd=1.3, jmp=1.25, wp=""},
	{key="boulder", g="m", side=0, org=true, head="stone", tail="", main=Color("#8d8577"), mainD=Color("#5f594e"), leg=Color("#4a4238"), legD=Color("#2f2a23"), skin=Color("#cac3b5"), acc=Color("#ffb25c"), bar=[Color("#ffd9a0"), Color("#9c8f74")], hp=132.0, dm=1.25, spd=0.76, jmp=0.85, wp=""},
	{key="spark", g="f", side=0, org=true, head="spark", tail="", main=Color("#f2c531"), mainD=Color("#c0900f"), leg=Color("#3a2d6b"), legD=Color("#241b46"), skin=Color("#ffeab0"), acc=Color("#7df3ff"), bar=[Color("#fff0a0"), Color("#f2c531")], hp=90.0, dm=0.95, spd=1.2, jmp=1.1, wp="gloves"},
	{key="guard", g="m", side=1, fl=Color("#5fd0ff"), org=false, head="box", tail="", main=Color("#c98f42"), mainD=Color("#8e5e26"), leg=Color("#5b4a3b"), legD=Color("#3a2e24"), skin=Color("#d9a75a"), acc=Color("#5ff3ff"), bar=[Color("#8ffff0"), Color("#2fb8d1")], hp=100.0, dm=1.0, spd=1.0, jmp=1.0, wp=""},
	{key="hammer", g="m", side=1, fl=Color("#ffa23a"), org=false, head="heavy", tail="", main=Color("#9c5a3a"), mainD=Color("#6b3a24"), leg=Color("#4a3a30"), legD=Color("#2d231c"), skin=Color("#b5785a"), acc=Color("#ff8f3a"), bar=[Color("#ffc08f"), Color("#c2663a")], hp=110.0, dm=1.08, spd=0.78, jmp=0.85, wp="club"},
	{key="phantom", g="m", side=1, fl=Color("#c08cff"), org=false, head="slim", tail="", main=Color("#45405e"), mainD=Color("#282438"), leg=Color("#1c1828"), legD=Color("#110f1c"), skin=Color("#6a6388"), acc=Color("#c08cff"), bar=[Color("#dcb6ff"), Color("#8a5cd0")], hp=84.0, dm=0.92, spd=1.3, jmp=1.2, wp=""},
	{key="boiler", g="m", side=1, fl=Color("#7dffb0"), org=false, head="dome", tail="", main=Color("#4f7f6a"), mainD=Color("#33584a"), leg=Color("#2b3f38"), legD=Color("#1a2823"), skin=Color("#74a893"), acc=Color("#9bffd8"), bar=[Color("#9bffd8"), Color("#2f9c78")], hp=126.0, dm=1.1, spd=0.84, jmp=0.9, wp=""},
	{key="blade", g="m", side=1, fl=Color("#ff6a7d"), org=false, head="blade", tail="", main=Color("#9aa6b4"), mainD=Color("#6b7684"), leg=Color("#3b4450"), legD=Color("#242b34"), skin=Color("#aeb8c4"), acc=Color("#ff5a6e"), bar=[Color("#d6e2f0"), Color("#8aa0b8")], hp=90.0, dm=1.05, spd=1.12, jmp=1.05, wp="sword"},
	# --- new fighters (ids 10-13): Tiger and Mantis for the player, Volt and Knight for the enemy side
	{key="tiger", g="m", side=0, org=true, head="tiger", tail="tiger", main=Color("#f08a24"), mainD=Color("#b85e12"), leg=Color("#3a2a20"), legD=Color("#221810"), skin=Color("#fff1dc"), acc=Color("#ffd23a"), bar=[Color("#ffd0a0"), Color("#f08a24")], hp=104.0, dm=1.0, spd=1.05, jmp=1.05, wp="", berserk=true},
	{key="mantis", g="m", side=0, org=true, head="mantis", tail="", main=Color("#7fd04a"), mainD=Color("#4f9a2a"), leg=Color("#3e7a2a"), legD=Color("#24501a"), skin=Color("#c8f08a"), acc=Color("#ff4fa0"), bar=[Color("#d8ff9a"), Color("#7fd04a")], hp=82.0, dm=0.8, spd=1.55, jmp=1.15, wp="", aspd=1.65},
	{key="volt", g="m", side=1, fl=Color("#7fdcff"), org=false, head="volt", tail="", main=Color("#2f3d6e"), mainD=Color("#1c2648"), leg=Color("#232c50"), legD=Color("#141a33"), skin=Color("#4a5c9a"), acc=Color("#7fe8ff"), bar=[Color("#c8f6ff"), Color("#3fa8e0")], hp=88.0, dm=0.95, spd=1.15, jmp=1.55, wp="", zap=true},
	{key="knight", g="m", side=1, fl=Color("#ffd27a"), org=false, head="knight", tail="", main=Color("#9aa4b2"), mainD=Color("#646e7c"), leg=Color("#4a5260"), legD=Color("#2c323c"), skin=Color("#b8c0cc"), acc=Color("#d8323a"), bar=[Color("#e6ecf4"), Color("#9aa4b2")], hp=118.0, dm=1.0, spd=0.86, jmp=0.85, wp="crossbow"},
	# --- 1.11 (ids 14-17): turret gunners for both sides, and two fighters bought with Bunty
	# Gunner / Sentry: Special sets up a turret that fires at the enemy until the ammo runs out; magazines then drop from the sky.
	{key="gunner", g="m", side=0, org=true, head="goggles", tail="", main=Color("#7a8a3c"), mainD=Color("#55622a"), leg=Color("#4a4030"), legD=Color("#2e281e"), skin=Color("#e8b88a"), acc=Color("#ffb02a"), bar=[Color("#e2ec9a"), Color("#7a8a3c")], hp=96.0, dm=0.9, spd=0.95, jmp=0.95, wp="", turret=true},
	{key="sentry", g="m", side=1, fl=Color("#ff8a5a"), org=false, head="sentry", tail="", main=Color("#5a6470"), mainD=Color("#3a424c"), leg=Color("#2e343c"), legD=Color("#1c2026"), skin=Color("#7a8490"), acc=Color("#ff6a3a"), bar=[Color("#ffc0a0"), Color("#d85a3a")], hp=98.0, dm=0.9, spd=0.92, jmp=0.9, wp="", turret=true},
	# Panda: a heavy brawler that heals itself back up when it is left alone for a moment.
	{key="panda", g="m", side=0, org=true, head="panda", tail="", main=Color("#f4f1ea"), mainD=Color("#c8c2b6"), leg=Color("#2a2a2e"), legD=Color("#18181c"), skin=Color("#2a2a2e"), acc=Color("#6ad86a"), bar=[Color("#e8ffe0"), Color("#4aa84a")], hp=128.0, dm=1.12, spd=0.84, jmp=0.88, wp="", regen=true, price=250},
	# Raven: light and quick, jumps a second time in the air.
	{key="raven", g="f", side=0, org=true, head="raven", tail="raven", main=Color("#2c2a3e"), mainD=Color("#1a1828"), leg=Color("#3a3450"), legD=Color("#221e32"), skin=Color("#4a4462"), acc=Color("#a87aff"), bar=[Color("#dcc8ff"), Color("#7a4ad8")], hp=86.0, dm=0.98, spd=1.28, jmp=1.18, wp="", djump=true, price=350},
	# --- 1.13 (id 18): Chrysanthemum, a free plant fighter. Grab = vines root the enemy in place,
	# Special = two strong plant golems, and a thorn breaker that pushes everyone away when she is pinned.
	{key="chrys", g="f", side=0, org=true, head="chrys", tail="", main=Color("#4f9a3a"), mainD=Color("#2f6a24"), leg=Color("#3a6a2a"), legD=Color("#244a1a"), skin=Color("#8fd06a"), acc=Color("#ff6ab0"), bar=[Color("#ffd0e8"), Color("#ff6ab0")], hp=104.0, dm=0.95, spd=0.96, jmp=1.0, wp="", vine=true, golems=true, thorns=true},
	# --- 1.15 (id 19): Aquarius, a free water fighter. Grab = water binds and freezes the enemy, then he flows
	# round behind it and strikes. Special = he melts into a puddle that roams the arena and dodges on its own
	# (a small trained network), then gathers back into a body.
	{key="aqua", g="m", side=0, org=true, head="aqua", tail="", main=Color("#2f8fd0"), mainD=Color("#1d5f94"), leg=Color("#235a86"), legD=Color("#163c5c"), skin=Color("#9fe0ff"), acc=Color("#7ff3ff"), bar=[Color("#c8f6ff"), Color("#2f8fd0")], hp=98.0, dm=0.98, spd=1.05, jmp=1.0, wp="", aqua=true},
	{key="deimas", g="m", side=0, org=true, head="deimas", tail="", main=Color("#25895a"), mainD=Color("#105341"), leg=Color("#253749"), legD=Color("#162733"), skin=Color("#f0ad78"), acc=Color("#ffcf76"), bar=[Color("#94f1be"), Color("#208463")], hp=96.0, dm=.95, spd=1.08, jmp=1.1, wp=""},
]

const ATK := {
	"p": {d=.26, a0=.07, a1=.13, r=80.0, dm=6.0, kb=150.0},
	"k": {d=.44, a0=.15, a1=.23, r=98.0, dm=10.0, kb=260.0},
	"s": {d=.62, a0=.14, a1=.40, r=86.0, dm=10.0, kb=480.0},
}
const KICK3 := {d=.5, a0=.16, a1=.27, r=108.0, dm=15.0, kb=420.0}
const WP := {
	"stick": {d=.32, a0=.1, a1=.17, r=108.0, dm=9.0, kb=200.0, len=66.0, uses=2},
	"sword": {d=.36, a0=.11, a1=.19, r=122.0, dm=13.0, kb=230.0, len=80.0, uses=0},
	"club": {d=.48, a0=.19, a1=.28, r=106.0, dm=16.0, kb=360.0, len=66.0, uses=0},
	"dagger": {d=.2, a0=.05, a1=.11, r=92.0, dm=7.0, kb=110.0, len=40.0, uses=0},
}
const ITEM_DUR := 12.0
const DROPS := ["stick", "sword", "club", "dagger", "stick", "boots", "gloves", "dagger", "crossbow", "medkit"]
## Medicine: drunk on pickup, restores `hp` over `t` seconds (smoothly, a little every frame), never above max HP.
const MEDKIT := {hp=32.0, t=4.0}
## MAXIMUM button: in a boss fight the boss loses half of the HP it has left. Then it recharges: cd seconds of
## fighting the first time, cd_step more after each further use.
const MAXIMUM := {k=.5, cd=25.0, cd_step=10.0}
## Chrysanthemum: vines hold the grabbed enemy for `root` s (bosses `root_boss`); golems; thorn breaker.
const VINE := {root=2.6, root_boss=1.3, dm=4.0, cd=9.0}
const GOLEM := {hp=3, life=12.0, spd=150.0, dm=12.0, kbx=420.0, kby=-260.0, cd=1.1, cost=100.0, every=14.0}
const BREAKER := {r=190.0, kbx=540.0, kby=-280.0, dm=5.0, cd=8.0}
const POSE_KEYS := ["lean", "bUa", "bFa", "fUa", "fFa", "bTh", "bSh", "fTh", "fSh"]

## Time-of-day palettes. The night palette was rebuilt: moonlit blue-grey instead of the old
## violet, softer contrast, and a campfire that lights the fighters through the light shader.
static var TODS := {
	"morning": {sky=[Color("#6fb7e8"), Color("#a9daf0"), Color("#ffe6c2"), Color("#ffd39a")], far=Color("#c98f95"), mid=Color("#da8f60"), strata=Color("#c3754d"), gr=[Color("#f4c890"), Color("#e0a468"), Color("#9c5c36")], cac=Color("#2f6e4f"), cacL=Color("#1f4d37"), rock=Color("#7a4232"), cloud=Color(1, 1, 1, .85), dust=Color(1, .97, .88, .4), bird=1.0, star=0.0,
		amb=Color(1.0, 1.0, 1.0), rim=Color(1.0, .96, .82), rim_k=.55, shade=Color(.55, .38, .32), fire=0.0},
	"sunset": {sky=[Color("#24113d"), Color("#7c2a63"), Color("#e0594f"), Color("#ffb25c")], far=Color("#9a4064"), mid=Color("#b44a3e"), strata=Color("#8f3533"), gr=[Color("#e8a061"), Color("#c8733f"), Color("#6e3220")], cac=Color("#1f4d4a"), cacL=Color("#143533"), rock=Color("#4a1f1a"), cloud=Color(1, .6, .54, .47), dust=Color(1, .85, .63, .33), bird=1.0, star=.6,
		amb=Color(.98, .86, .82), rim=Color(1.0, .62, .3), rim_k=.85, shade=Color(.42, .18, .28), fire=.25},
	"night": {sky=[Color("#070b24"), Color("#111b45"), Color("#1f3265"), Color("#30477a")], far=Color("#283460"), mid=Color("#2f3c66"), strata=Color("#243056"), gr=[Color("#56638c"), Color("#3d4870"), Color("#1d2340")], cac=Color("#1f4a50"), cacL=Color("#143338"), rock=Color("#1a1d36"), cloud=Color(.32, .38, .6, .55), dust=Color(.75, .9, 1.0, .22), bird=0.0, star=1.0,
		amb=Color(.66, .72, .92), rim=Color(.72, .84, 1.0), rim_k=.7, shade=Color(.12, .14, .3), fire=1.0},
}
const TORD := ["morning", "sunset", "night"]
const FIRE_POS := Vector2(118, 438)

# ------------------------------------------------------------------ boss
const BOSS_ID := 100     # bosses use ids 100+ so the roster can grow
## "Inferno": a horned lava demon. Twice the HP of a regular enemy, permanently fast,
## hits twice as hard. Not in the roster: it bursts into a random round.
static var BOSS: Dictionary = {key="boss", g="n", side=2, fl=Color("#ff8a1a"), org=false, head="demon", tail="demon",
	main=Color("#3b1514"), mainD=Color("#240b0b"), leg=Color("#2c0f0e"), legD=Color("#1a0707"), skin=Color("#5a1d1a"),
	acc=Color("#ff7a1a"), bar=[Color("#ffb347"), Color("#d62a10")], hp=200.0, dm=2.0, spd=1.0, jmp=1.0, wp="", scale=1.3,
	arena="hell", tint=Color("#7a1e2c"), death="flee"}

## Three more bosses, each with its own arena, mechanics and death.
const BOSS_IDS := [100, 101, 102, 103, 104, 105, 106, 107]
## Bosses that can burst into a regular match (Hamilion only lives in the Bosses menu).
const BOSS_RANDOM := [100, 101, 102, 103, 105, 106, 107]
static var BOSS2: Array = [
	# Frost: ice golem. Ice spikes along the ground (jump), frontal ice armour, shatters when beaten.
	{key="frost", g="m", side=2, fl=Color("#e8fdff"), org=false, head="golem", tail="",
		main=Color("#8ec9e2"), mainD=Color("#4f86a8"), leg=Color("#6aa2c0"), legD=Color("#3a6a8a"), skin=Color("#d8f4ff"),
		acc=Color("#7ff3ff"), bar=[Color("#e0fbff"), Color("#4fb8e8")], hp=220.0, dm=1.8, spd=.85, jmp=.9, wp="", scale=1.38,
		arena="snow", tint=Color("#9cc8ee"), death="shatter"},
	# Shade: ninja. Teleports behind the player, throws kunai fans from the air, dissolves into crows.
	{key="shade", g="f", side=2, fl=Color("#ffffff"), org=true, head="ninja", tail="scarf",
		main=Color("#2c2636"), mainD=Color("#18131f"), leg=Color("#241e2c"), legD=Color("#120e17"), skin=Color("#3d3448"),
		acc=Color("#ff3b5c"), bar=[Color("#ff9bb0"), Color("#c21d43")], hp=180.0, dm=1.7, spd=1.45, jmp=1.25, wp="", scale=1.12,
		arena="bamboo", tint=Color("#3c1a48"), death="crows"},
	# Thunder: steam mech. Charges across the arena (jump over it), calls lightning, the pilot ejects.
	{key="thunder", g="m", side=2, fl=Color("#7fdcff"), org=false, head="mech", tail="",
		main=Color("#b8892f"), mainD=Color("#7a5a1c"), leg=Color("#5b4a3a"), legD=Color("#3b2f24"), skin=Color("#d9b45a"),
		acc=Color("#7fdcff"), bar=[Color("#c8f2ff"), Color("#3aa8e0")], hp=240.0, dm=2.0, spd=.9, jmp=.8, wp="", scale=1.42,
		arena="port", tint=Color("#3e5470"), death="eject"},
	# Hamilion: chameleon. Copies every boss's specials and the fighters' combos and finishers, sheds its skin when beaten.
	{key="chameleon", g="m", side=2, fl=Color("#c6ff6a"), org=true, head="lizard", tail="curl",
		main=Color("#5fae5a"), mainD=Color("#3b7a3e"), leg=Color("#4a8a48"), legD=Color("#2c5a30"), skin=Color("#9ad86a"),
		acc=Color("#ffd23a"), bar=[Color("#d8ff8a"), Color("#3fa85a")], hp=230.0, dm=1.8, spd=1.15, jmp=1.1, wp="", scale=1.3,
		arena="canyon", tint=Color("#3f8a5a"), death="molt"},
	# Confetti: a circus clown. Winds up and throws chattering-teeth boxes, shoots a toy blaster that fires lasers,
	# goes off like a balloon when beaten.
	{key="confetti", g="m", side=2, fl=Color("#fff27a"), org=true, head="clown", tail="",
		main=Color("#e8443a"), mainD=Color("#a8282a"), leg=Color("#3a72d8"), legD=Color("#22489a"), skin=Color("#fbe6d4"),
		acc=Color("#ffd23a"), bar=[Color("#ffe98a"), Color("#ff4a9a")], hp=210.0, dm=1.7, spd=1.2, jmp=1.15, wp="", scale=1.2,
		arena="circus", tint=Color("#6a2a7a"), death="deflate"},
	# Riptide: a shark man of the beach. Dives into the sand and comes up under you as a fin, rolls a wave across
	# the shore (jump it), slides back into the sea when beaten.
	{key="shark", g="m", side=2, fl=Color("#bff4ff"), org=true, head="shark", tail="shark",
		main=Color("#5a7f9a"), mainD=Color("#3a5a72"), leg=Color("#2e4658"), legD=Color("#1c2e3c"), skin=Color("#e8f0f4"),
		acc=Color("#4ae0ff"), bar=[Color("#c8f6ff"), Color("#2a8ab8")], hp=220.0, dm=1.8, spd=1.1, jmp=1.0, wp="", scale=1.32,
		arena="beach", tint=Color("#1e5a6e"), death="sink"},
	# Captain Squall: rules the ship. Calls cannon fire on the deck, throws an anchor on a chain, goes overboard when beaten.
	{key="captain", g="m", side=2, fl=Color("#ffd27a"), org=true, head="pirate", tail="coat",
		main=Color("#2a3a6a"), mainD=Color("#1a2448"), leg=Color("#3a2a22"), legD=Color("#22180f"), skin=Color("#e0a878"),
		acc=Color("#ffc23a"), bar=[Color("#ffe6a0"), Color("#c8902a")], hp=230.0, dm=1.8, spd=1.0, jmp=.95, wp="", scale=1.28,
		arena="ship", tint=Color("#2a3a5a"), death="plunge"},
]
const MIMIC_FORMS := ["boss", "frost", "shade", "thunder"]
const MIMIC_ID := {"boss": 100, "frost": 101, "shade": 102, "thunder": 103}

## Finishers: available from round 2 when the opponent has 25% HP or less. Punch + Block together.
const FIN_HP := .25
const FIN_ROUND := 2
const FIN_T := 2.0
const FIN_KEYS := ["fox", "wolf", "crane", "boulder", "spark", "guard", "hammer", "phantom", "boiler", "blade", "tiger", "mantis", "volt", "knight", "gunner", "sentry", "panda", "raven", "chrys", "aqua", "deimas"]

static func roster(side: int) -> Array:
	var out = []
	for id in CHARS.size():
		if CHARS[id].side == side: out.append(id)
	return out

static func char_of(id: int) -> Dictionary:
	if id == BOSS_ID:
		return BOSS
	if id > BOSS_ID and id <= BOSS_ID + BOSS2.size():
		return BOSS2[id - BOSS_ID - 1]
	return CHARS[id]

## Throwables that fall from the sky during the boss fight. They only hurt the boss.
const THROW := {
	"rock": {n=1, dm=10.0, v=820.0, g=900.0},
	"snowball": {n=1, dm=6.0, v=900.0, g=600.0, slow=1.6},
	"pot": {n=1, dm=9.0, v=800.0, g=900.0},
	"barrel": {n=1, dm=14.0, v=0.0, g=1300.0, r=110.0},
	"kunai": {n=3, dm=6.0, v=1000.0, g=0.0},
	"crossbow": {n=6, dm=8.0, v=1350.0, g=120.0},
	"coconut": {n=1, dm=9.0, v=760.0, g=900.0},
	"zap": {n=1, dm=7.0, v=1050.0, g=0.0, stun=.35},
	"knives": {n=3, dm=9.0, v=950.0, g=250.0},
	"shuriken": {n=3, dm=7.0, v=800.0, g=120.0},
	"bomb": {n=2, dm=24.0, v=0.0, g=1300.0, r=125.0},
	"laser": {n=1, dm=6.0, v=1250.0, g=0.0, stun=.25},
	"bullet": {n=1, dm=2.5, v=1250.0, g=0.0, stun=.12},
	"anchor": {n=1, dm=14.0, v=900.0, g=0.0, stun=.5},
	# fighters' Specials
	"sparkball": {n=1, dm=11.0, v=720.0, g=0.0, stun=.5},
	"boomer": {n=1, dm=9.0, v=820.0, g=0.0, stun=.35},
	"crow": {n=1, dm=3.5, v=640.0, g=0.0, stun=.18},
	"rocket": {n=1, dm=6.0, v=780.0, g=0.0, stun=.3},
}
## Each fighter's own Special (scripts/specials.gd) and the distance at which the bot uses it.
const SPEC := {
	"fox": {k="flame", rmin=0.0, rmax=200.0}, "wolf": {k="howl", rmin=0.0, rmax=240.0},
	"crane": {k="dive", rmin=110.0, rmax=380.0}, "boulder": {k="quake", rmin=60.0, rmax=420.0},
	"spark": {k="ball", rmin=140.0, rmax=600.0}, "guard": {k="stance", rmin=0.0, rmax=170.0},
	"hammer": {k="boomer", rmin=120.0, rmax=420.0}, "phantom": {k="blink", rmin=120.0, rmax=520.0},
	"boiler": {k="steam", rmin=0.0, rmax=140.0}, "blade": {k="iaido", rmin=60.0, rmax=300.0},
	"tiger": {k="claws", rmin=0.0, rmax=170.0}, "mantis": {k="sweep", rmin=0.0, rmax=150.0},
	"volt": {k="bolt", rmin=120.0, rmax=700.0}, "knight": {k="charge", rmin=80.0, rmax=360.0},
	"gunner": {k="turret", rmin=110.0, rmax=900.0}, "sentry": {k="turret", rmin=110.0, rmax=900.0},
	"panda": {k="roll", rmin=80.0, rmax=420.0}, "raven": {k="flock", rmin=150.0, rmax=650.0},
	"deimas": {k="echo", rmin=0.0, rmax=500.0},
	"chrys": {k="golems", rmin=0.0, rmax=900.0}, "aqua": {k="water", rmin=0.0, rmax=260.0},
}
## Aquarius's grab: water wraps the enemy and freezes it, Aquarius flows round behind it and strikes.
const AQUA := {freeze=1.5, freeze_boss=.8, dm=14.0, cd=10.0}
## Confetti's wind-up teeth box: hops towards the target and bites; any strike smashes it.
const TEETH := {v=150.0, dm=9.0, life=5.5, r=42.0}
const THROW_A := {d=.38, a0=.17, a1=.2, r=0.0, dm=0.0, kb=0.0}
## Gunner / Sentry turret: set up with Special, fires bursts at the enemy, eats the owner's ammo. Three strikes smash it.
const TURRET := {ammo=24, mag=12, burst=3, gap=.1, cd=.95, dm=2.5, v=1250.0, hp=3, range=620.0, redo=5.0, mag_every=2.5}
## Captain's cannon fire (marked spots, like Thunder's lightning) and anchor; Riptide's wave and fin.
const CANNON := {warn=1.0, r=50.0, dm=13.0}
const WAVE := {v=430.0, dm=12.0, h=70.0}
const FIN := {v=520.0, dm=16.0, life=2.2}
const BOSS_DROPS := ["knives", "shuriken", "bomb", "shuriken", "knives", "bomb", "medkit"]

## Hell map palette (same keys as TODS so the rest of the code just works).
static var HELL: Dictionary = {sky=[Color("#120204"), Color("#2c0608"), Color("#5e1208"), Color("#a52c0a")], far=Color("#1c0606"), mid=Color("#140404"),
	strata=Color("#3a0c08"), gr=[Color("#3a1a16"), Color("#24100d"), Color("#120807")], cac=Color("#140404"), cacL=Color("#000000"), rock=Color("#0e0404"),
	cloud=Color(.12, .05, .05, .7), dust=Color(.5, .35, .3, .3), bird=0.0, star=0.0,
	amb=Color(.9, .66, .6), rim=Color(1.0, .52, .16), rim_k=1.0, shade=Color(.28, .05, .04), fire=0.0,
	ldir=Vector2(.2, 1.0), glow=Vector2(480, 590), glow_k=.9, glow_c=Color(1, .55, .2)}
const LAVA_GLOW := Vector2(480, 590)

# ------------------------------------------------------------------ maps
const MAP_IDS := ["canyon", "snow", "bamboo", "port", "beach", "steppe", "grotto"]   # "ship" is reached from the beach
static var MAPS: Dictionary = {
	"steppe": {sky=[Color("#717fb0"), Color("#eea497"), Color("#ffd487"), Color("#ffda8e")],
		far=Color("#b06458"), mid=Color("#8c4551"), gr=[Color("#e5a04b"), Color("#cf7946"), Color("#77374a")],
		dust=Color(1, .9, .54, .48), star=0.0, amb=Color(1.04, .97, .93), rim=Color(1, .85, .48),
		rim_k=.8, shade=Color(.38, .18, .32), fire=0.0, ldir=Vector2(.46, -1),
		glow=Vector2(678, 232), glow_k=.25, glow_c=Color(1, .74, .38)},
	"grotto": {sky=[Color("#10132e"), Color("#24537c"), Color("#75ddd3"), Color("#357585")],
		far=Color("#376e8a"), mid=Color("#254866"), gr=[Color("#49868d"), Color("#375774"), Color("#171939")],
		dust=Color(.4, .94, 1, .32), star=0.0, amb=Color(.82, .9, 1.02), rim=Color(.42, 1, .95),
		rim_k=.95, shade=Color(.16, .12, .35), fire=0.0, ldir=Vector2(-.34, -1),
		glow=Vector2(230, 350), glow_k=.55, glow_c=Color(.2, .94, 1)},
	"snow": {sky=[Color("#2a4468"), Color("#5a80a6"), Color("#a6c3da"), Color("#e2ecf3")], far=Color("#93b2ca"), mid=Color("#4f6f8c"),
		strata=Color("#c9dbe8"), gr=[Color("#f3f8fc"), Color("#d3e3ef"), Color("#a9c2d6")], cac=Color("#2f4a3a"), cacL=Color("#3e5e4a"), rock=Color("#6d7f90"),
		cloud=Color(1, 1, 1, .5), dust=Color(1, 1, 1, .5), bird=0.0, star=0.0,
		amb=Color(.95, .98, 1.05), rim=Color(.8, .92, 1.0), rim_k=.75, shade=Color(.32, .42, .58), fire=0.0,
		ldir=Vector2(-.45, -1.0), glow=Vector2(480, -300), glow_k=0.0, glow_c=Color(.7, .9, 1)},
	"bamboo": {sky=[Color("#120a1c"), Color("#2a1430"), Color("#57213a"), Color("#8a3a3a")], far=Color("#2a1830"), mid=Color("#1c1424"),
		strata=Color("#3a2440"), gr=[Color("#4a4636"), Color("#353226"), Color("#211f17")], cac=Color("#1f3a22"), cacL=Color("#2e5232"), rock=Color("#2a2630"),
		cloud=Color(.3, .12, .2, .6), dust=Color(.8, .5, .5, .3), bird=0.0, star=1.0,
		amb=Color(.78, .74, .9), rim=Color(1.0, .42, .4), rim_k=.9, shade=Color(.18, .08, .2), fire=0.0,
		ldir=Vector2(.5, -1.0), glow=Vector2(118, 420), glow_k=.55, glow_c=Color(1, .7, .35)},
	"port": {sky=[Color("#151c28"), Color("#28364a"), Color("#4a5a6e"), Color("#7a8590")], far=Color("#2c3644"), mid=Color("#1e2632"),
		strata=Color("#3a4656"), gr=[Color("#7a5c3e"), Color("#5c4530"), Color("#3a2c1e")], cac=Color("#1a2028"), cacL=Color("#2a323e"), rock=Color("#2a323e"),
		cloud=Color(.22, .26, .32, .75), dust=Color(.7, .75, .8, .3), bird=0.0, star=0.0,
		amb=Color(.82, .87, .96), rim=Color(.6, .82, 1.0), rim_k=.8, shade=Color(.16, .2, .3), fire=0.0,
		ldir=Vector2(-.3, -1.0), glow=Vector2(880, 300), glow_k=.35, glow_c=Color(1, .85, .5)},
	"beach": {sky=[Color("#3f8fd8"), Color("#6fb6ea"), Color("#aedcf4"), Color("#e8f6fb")], far=Color("#6aa0b8"), mid=Color("#4f8aa0"),
		strata=Color("#e8d6a8"), gr=[Color("#f2dfa8"), Color("#e2c98a"), Color("#c8aa6a")], cac=Color("#3f7a3a"), cacL=Color("#5a9a4a"), rock=Color("#a08a6a"),
		cloud=Color(1, 1, 1, .8), dust=Color(1, .95, .8, .4), bird=0.0, star=0.0,
		amb=Color(1.05, 1.02, .96), rim=Color(1.0, .95, .8), rim_k=.6, shade=Color(.36, .42, .55), fire=0.0,
		ldir=Vector2(-.4, -1.0), glow=Vector2(800, -200), glow_k=0.0, glow_c=Color(1, .95, .7)},
	"circus": {sky=[Color("#1a0c2a"), Color("#3a1650"), Color("#6a2a6a"), Color("#a8486a")], far=Color("#2a1440"), mid=Color("#1c0e2c"),
		strata=Color("#4a2a5a"), gr=[Color("#c8a070"), Color("#a07a50"), Color("#6a4a30")], cac=Color("#2a1a3a"), cacL=Color("#3a2a4a"), rock=Color("#3a2a4a"),
		cloud=Color(.35, .2, .45, .6), dust=Color(1, .9, .6, .35), bird=0.0, star=1.0,
		amb=Color(1.0, .9, .95), rim=Color(1.0, .75, .4), rim_k=.85, shade=Color(.22, .1, .3), fire=0.0,
		ldir=Vector2(0, -1.0), glow=Vector2(480, 120), glow_k=.6, glow_c=Color(1, .85, .5)},
	"ship": {sky=[Color("#2f6fb8"), Color("#5a9ad6"), Color("#9ccbea"), Color("#d6ecf6")], far=Color("#5a8aa8"), mid=Color("#3a6a88"),
		strata=Color("#a07850"), gr=[Color("#b08458"), Color("#8a6440"), Color("#5c4028")], cac=Color("#3a5a3a"), cacL=Color("#4a7a4a"), rock=Color("#6a5a4a"),
		cloud=Color(1, 1, 1, .75), dust=Color(.9, .95, 1, .3), bird=0.0, star=0.0,
		amb=Color(1.0, 1.0, 1.02), rim=Color(.85, .95, 1.0), rim_k=.65, shade=Color(.3, .38, .52), fire=0.0,
		ldir=Vector2(.35, -1.0), glow=Vector2(480, -200), glow_k=0.0, glow_c=Color(1, .95, .8)},
}

# ------------------------------------------------------------------ arena objects
## Hazards hurt whoever is thrown or knocked into them; pickables are taken with Swap (Q) and thrown with Punch.
static var PROPS: Dictionary = {
	"steppe": [{type="hay", x=148.0}, {type="hay", x=812.0}, {type="pot", x=228.0}, {type="pot", x=732.0}],
	"grotto": [{type="crystal", x=98.0}, {type="crystal", x=862.0}, {type="rock", x=394.0}, {type="rock", x=566.0}],
	"canyon": [{type="cactus", x=112.0}, {type="cactus", x=848.0}, {type="rock", x=318.0}, {type="rock", x=652.0}],
	"snow": [{type="snowman", x=114.0}, {type="snowman", x=846.0}, {type="snowball", x=320.0}, {type="snowball", x=650.0}],
	"bamboo": [{type="lantern", x=112.0}, {type="lantern", x=848.0}, {type="pot", x=318.0}, {type="pot", x=652.0}],
	"port": [{type="crates", x=114.0}, {type="crates", x=846.0}, {type="barrel", x=320.0}, {type="barrel", x=650.0}],
	"beach": [{type="palm", x=110.0}, {type="palm", x=850.0}, {type="coconut", x=320.0}, {type="coconut", x=650.0}],
	"ship": [{type="barrel", x=250.0}, {type="crates", x=480.0}],
	"hell": [],
	"circus": [],
}
const HAZARD := {
	"hay": {dm=5.0, c=Color("#ffd065"), breaks=true},
	"crystal": {dm=8.0, c=Color("#65fff1"), breaks=true, slow=.65},
	"cactus": {dm=9.0, c=Color("#5f9a44"), breaks=false},
	"snowman": {dm=7.0, c=Color("#eef6ff"), breaks=true, slow=1.5},
	"lantern": {dm=10.0, c=Color("#ffb347"), breaks=true},
	"crates": {dm=9.0, c=Color("#a57a4c"), breaks=true},
	"palm": {dm=8.0, c=Color("#8a6a3a"), breaks=false},
}
const PICKABLE := ["rock", "snowball", "pot", "barrel", "coconut"]
const PROP_RESPAWN := 8.0

# ------------------------------------------------------------------ boss specials
const SPIKE := {warn=.35, up=.5, step=.09, gap=58.0, dm=12.0, slow=1.2}
const STRIKE := {warn=.85, bolt=.25, r=44.0, dm=12.0}
const RUSH := {prep=.7, v=950.0, dm=18.0, stun=1.4}

# ------------------------------------------------------------------ named combos
## Three-hit strings that turn the last hit into a signature move (the key of the last hit stays p/k).
const COMBOS := {
	"whirl": {seq="ppk", d=.52, a0=.2, a1=.32, r=106.0, dm=14.0, kb=480.0},
	"ram": {seq="kkp", d=.5, a0=.12, a1=.34, r=96.0, dm=12.0, kb=640.0},
	"launch": {seq="pkk", d=.54, a0=.17, a1=.3, r=92.0, dm=13.0, kb=160.0},
	"hammer": {seq="kpp", d=.58, a0=.24, a1=.34, r=94.0, dm=16.0, kb=300.0},
}
## Strike variants (chosen at random on each press): damage / reach multipliers.
const P_VAR := [{dm=1.0, r=1.0}, {dm=1.1, r=.9}, {dm=1.2, r=.85}]     # straight, hook, uppercut
const K_VAR := [{dm=1.0, r=1.0}, {dm=.85, r=1.05}, {dm=1.2, r=.95}]   # mid, low sweep, high

# ------------------------------------------------------------------ boss leap
const LEAP := {prep=.6, air=.8, r=100.0, dm=22.0, cd_min=3.5, cd_max=6.0}

# ------------------------------------------------------------------ currency: Bunty
const BUNTY_START := 100
const REVIVE_PRICE := 50
const REVIVE_MAX := 2          # per match
const REVIVE_WAIT := 6.0       # countdown, seconds
const WP_PRICE := {"stick": 20, "dagger": 30, "club": 35, "sword": 50, "crossbow": 45}
const REWARD := {round=15, match=40, boss=60, dodge=5}
## Fighters bought with Bunty (CHARS entries with a price): locked until bought, saved in settings.
static func price(id: int) -> int:
	return int(CHARS[id].get("price", 0)) if id >= 0 and id < CHARS.size() else 0
