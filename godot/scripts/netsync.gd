extends RefCounted
## What travels over the network during a multiplayer match (see net.gd):
## - map_xml / parse_map: the arena the host chose, as XML (arena, time of day, fighters, arena objects);
## - snapshot / apply: the host's frame: player 1's movement and buttons, the buttons player 2 may use,
##   the bots' movements and the rest of the fight state;
## - guest_input / host_input: player 2's movement (X/Y) and pressed buttons.

const D := preload("res://scripts/data.gd")
const Maps := preload("res://scripts/maps.gd")
const Fighter := preload("res://scripts/fighter.gd")

## Fight state the guest draws from. Fighters, the sea and the bots go separately.
const GAME_VARS := ["ph", "pT", "round_n", "wins", "timer", "msg", "msg_t", "msg_kind", "cut", "grab", "fin", "fin_fx",
	"drops", "ult_ko", "ult_used", "day_p", "puddles", "clk", "loading", "sel", "rate", "first_hit", "parts", "pops",
	"calls", "shake", "hitstop", "slow", "white", "blur", "map", "match_map", "props", "spikes", "strikes", "flash_t",
	"boss_fight", "proj", "quake", "shock", "tod_mode", "waves", "shells", "coop", "boss_tgt", "coop_down", "bot_live",
	"spfx", "clash", "clash_end_t", "stopper", "stop_left", "max_cd", "max_uses",
	"view_map", "view_from", "view_k"]
## Bots: everything that moves on its own besides the two players.
const SEA_BOTS := ["gulls", "eggs", "chicks", "fish"]
const GAME_BOTS := ["lizard", "pilot", "boxes", "turrets", "golems"]
const FIGHTER_SKIP := ["i", "ch", "ch0", "alt"]
const BUTTONS := ["left", "right", "jump", "block", "punch", "kick", "special", "ultra", "swap", "grab", "maximum", "board"]

# ---------------------------------------------------------------- values
## Fighters are sent as {"@f": index}; other engine objects (sound players) are dropped.
static func enc(v, F: Array):
	match typeof(v):
		TYPE_OBJECT:
			for i in F.size():
				if is_same(F[i], v):
					return {"@f": i}
			return null
		TYPE_DICTIONARY:
			var o = {}
			for k in v:
				o[k] = enc(v[k], F)
			return o
		TYPE_ARRAY:
			var a = []
			for x in v:
				a.append(enc(x, F))
			return a
	return v

static func dec(v, F: Array):
	match typeof(v):
		TYPE_DICTIONARY:
			if v.size() == 1 and v.has("@f"):
				if not v["@f"] is int: return null
				var i = int(v["@f"])
				return F[i] if i >= 0 and i < F.size() else null
			var o = {}
			for k in v:
				o[k] = dec(v[k], F)
			return o
		TYPE_ARRAY:
			var a = []
			for x in v:
				a.append(dec(x, F))
			return a
	return v

static var _names := {}   # script -> its variables: the property list is slow to build, and it never changes

static func _vars(obj: Object, skip: Array) -> Array:
	var id := [obj.get_script().resource_path, skip.size()]
	if _names.has(id): return _names[id]
	var out = []
	for p in obj.get_script().get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not (p.name in skip):
			out.append(p.name)
	_names[id] = out
	return out

# ---------------------------------------------------------------- map
## Keep the existing XML format. The guest reads only the known primitive fields.
static func map_xml(g) -> String:
	var x = '<?xml version="1.0" encoding="UTF-8"?>\n'
	x += '<map id="%s" tod="%s" day="%s" round="%d" boss="%d">\n' % [_esc(g.match_map), _esc(g.tod_mode), str(g.day_p), g.round_n, g.boss_id if g.coop else -1]
	for i in 2:
		x += '  <fighter side="%d" char="%d"/>\n' % [i, g.sel[i]]
	for p in g.props:
		x += "  <prop"
		for k in p:
			x += ' %s="%s"' % [k, _esc(var_to_str(p[k]))]
		x += "/>\n"
	x += "</map>\n"
	return x

static func _esc(s: String) -> String:
	return s.xml_escape(true)

static func parse_map(xml: String) -> Dictionary:
	if xml.length() > Maps.MAX_BYTES: return {}
	var out := {id="", tod="cycle", day=0.0, round=1, sel=[-1, -1], props=[], boss=-1}
	var xp := XMLParser.new()
	var bytes := xml.to_utf8_buffer()
	if bytes.size() > Maps.MAX_BYTES or xp.open_buffer(bytes) != OK: return {}
	while true:
		var err := xp.read()
		if err == ERR_FILE_EOF: break
		if err != OK: return {}
		if xp.get_node_type() != XMLParser.NODE_ELEMENT: continue
		var a := {}
		for i in xp.get_attribute_count():
			a[xp.get_attribute_name(i)] = xp.get_attribute_value(i).xml_unescape()
		match xp.get_node_name():
			"map":
				if out.id != "": return {}
				if not a.get("boss", "-1").is_valid_int() or not a.get("round", "1").is_valid_int(): return {}
				if not a.get("day", "0").is_valid_float(): return {}
				out.id = a.get("id", "")
				out.tod = a.get("tod", "cycle")
				out.day = float(a.get("day", "0"))
				out.round = int(a.get("round", "1"))
				out.boss = int(a.get("boss", "-1"))
				if out.tod != "cycle" and not out.tod in D.TORD: return {}
				if not is_finite(out.day) or out.day < 0 or out.day > 10000: return {}
				if out.round < 1 or out.round > 1000: return {}
				if out.boss == -1:
					if not out.id in Maps.ids() and out.id != "ship": return {}
				elif not out.boss in D.BOSS_IDS or out.id != D.char_of(out.boss).arena: return {}
			"fighter":
				if not a.get("side", "") in ["0", "1"] or not a.get("char", "").is_valid_int(): return {}
				var side := int(a.side)
				var id := int(a.char)
				if id < 0 or id >= D.CHARS.size() or out.sel[side] != -1: return {}
				out.sel[side] = id
			"prop":
				# The wire format uses quoted names and primitive attributes only.
				var kind: String = a.get("type", "").trim_prefix('"').trim_suffix('"')
				if not kind in Maps.PROP_TYPES or out.props.size() >= 6: return {}
				if not a.get("x", "").is_valid_float(): return {}
				var x := float(a.x)
				if not is_finite(x) or x < 0 or x > D.W: return {}
				var prop := {type=kind, x=x, hz=D.HAZARD.has(kind)}
				for key in ["broken", "taken"]: prop[key] = a.get(key, "false") == "true"
				for key in ["rt", "cd", "wob", "ft"]:
					if key == "ft" and not a.has(key): continue
					var value := float(a.get(key, "0"))
					if not is_finite(value) or absf(value) > 1000: return {}
					prop[key] = value
				out.props.append(prop)
	return out if out.id != "" and not -1 in out.sel else {}

# ---------------------------------------------------------------- host -> guest
## `light` (player 2 runs 1.26 or newer): sparks and damage numbers are left out. They only fly and fade, so they
## are sent once, when they appear (see spawned), and player 2's device moves them itself.
static func snapshot(g, light := false) -> Dictionary:
	var F: Array = g.F
	var s = {t="snap", F=[]}
	for f in F:
		var fs = {}
		for k in _vars(f, FIGHTER_SKIP):
			fs[k] = enc(f.get(k), F)
		s.F.append(fs)
	for k in GAME_VARS:
		if light and k in ONCE: continue
		s[k] = enc(g.get(k), F)
	var sea = {}
	for k in _vars(g.sea, ["g"] + SEA_BOTS):
		sea[k] = enc(g.sea.get(k), F)
	s["sea"] = sea
	var bots = {}
	for k in SEA_BOTS:
		bots[k] = enc(g.sea.get(k), F)
	for k in GAME_BOTS:
		bots[k] = enc(g.get(k), F)
	s["bots"] = bots
	var a = F[0]
	s["p1"] = {x=a.x, y=a.y, vx=a.vx, vy=a.vy, face=a.face, keys=g.held.duplicate()}
	var p2 = F[2] if g.coop and F.size() > 2 else F[1]
	s["avail"] = g.avail_of(p2, g.foe(p2))
	s["sfx"] = g.sfx_out
	s["hap"] = g.hap_out
	return s

const ONCE := ["parts", "pops"]
const PART_NEEDS := {"cloud": ["cl"], "chunk": ["r", "w"], "coco": ["r", "sp"], "conf": ["r", "ph"], "crow": ["ph"]}

## Sparks (or damage numbers) that appeared since the last call. They are marked with "_n" once taken.
static func spawned(list: Array, most: int) -> Array:
	var out := []
	for p in list:
		if p.has("_n"): continue
		p["_n"] = true
		if out.size() >= most: continue
		var q: Dictionary = p.duplicate()
		q.erase("_n")
		out.append(q)
	return out

## A spark from the network, usable by the drawing code as it is.
static func good_part(p) -> bool:
	if not p is Dictionary or not p.get("k") is String or not p.get("c") is Color: return false
	for key in ["x", "y", "vx", "vy", "l", "t"] + PART_NEEDS.get(p.k, []):
		var v = p.get(key)
		if not (v is float or v is int) or not is_finite(float(v)): return false
	return float(p.l) > 0

static func good_pop(p) -> bool:
	if not p is Dictionary or not p.get("txt") is String or not p.get("c") is Color: return false
	for key in ["x", "y", "t"]:
		var v = p.get(key)
		if not (v is float or v is int) or not is_finite(float(v)): return false
	return p.txt.length() < 80

static func _fighter_id(id) -> bool:
	return id is int and (id in D.BOSS_IDS or (id >= 0 and id < D.CHARS.size()))

static func apply(g, s: Dictionary) -> bool:
	if not s.get("F") is Array or not s.F.size() in [2, 3]: return false
	for name in ["sea", "bots", "avail"]:
		if not s.get(name) is Dictionary: return false
	for name in ["sfx", "hap"]:
		if not s.get(name) is Array: return false
	for name in ["map", "match_map"]:
		var arena = s.get(name)
		if not arena is String or (arena != "hell" and not D.MAPS.has(arena)): return false
	for f in s.F:
		if not f is Dictionary or not _fighter_id(f.get("id")) or not f.get("st") is String: return false
		for name in ["hp", "hpmax", "x", "y", "vx", "vy", "face"]:
			var value = f.get(name)
			if not (value is float or value is int) or not is_finite(float(value)): return false
		var sigil = f.get("sigil", {})
		if not sigil is Dictionary: return false
		if not sigil.is_empty():
			var form = sigil.get("form")
			if not form is int or (form != -1 and not _fighter_id(form)): return false
	for e in s.get("sfx", []):
		if not e is Array or e.size() != 3 or not e[0] is String: return false
		if not (e[2] is float or e[2] is int) or not is_finite(float(e[2])): return false
	for effect in s.get("hap", []):
		if not effect is String: return false
	var n: int = s.F.size()
	g.F.resize(n)
	for i in n:
		var id = int(s.F[i].id)
		if g.F[i] == null or g.F[i].id != id:
			g.F[i] = Fighter.new(i, id)
	if n > 2:
		if g.F[0].id == g.F[2].id: g.F[2].make_alt()
	elif g.F[0].id == g.F[1].id: g.F[1].make_alt()
	var fighter_fields := _vars(g.F[0], FIGHTER_SKIP)
	for i in n:
		var fs: Dictionary = s.F[i]
		for k in fighter_fields:
			if not fs.has(k): continue
			g.F[i].set(k, dec(fs[k], g.F))
		if not g.F[i].sigil.is_empty(): g.F[i].refresh_form()
	for k in GAME_VARS:
		if s.has(k):
			g.set(k, dec(s[k], g.F))
	for k in _vars(g.sea, ["g"] + SEA_BOTS):
		if not s.sea.has(k): continue
		g.sea.set(k, dec(s.sea[k], g.F))
	for k in s.bots:
		if k in SEA_BOTS: g.sea.set(k, dec(s.bots[k], g.F))
		elif k in GAME_BOTS: g.set(k, dec(s.bots[k], g.F))
	g.avail = s.avail
	return true

# ---------------------------------------------------------------- guest -> host
## Held buttons, plus a press counter per button: a press survives a lost packet.
static func guest_input(g, held: Dictionary, cnt: Dictionary, seq: int) -> Dictionary:
	var f = g.F[g.me()]
	var mx = (1 if held.right else 0) - (1 if held.left else 0)
	var my = (-1 if held.jump else 0) + (1 if held.block else 0)
	return {t="in", seq=seq, h=held.duplicate(), c=cnt.duplicate(), mx=mx, my=my, x=f.x, y=f.y}

## Turns player 2's latest input into the same dictionary the local controls give.
static func host_input(m, last_cnt: Dictionary) -> Dictionary:
	var I = {l=false, r=false, up=false, b=false, bs=false, pp=false, kp=false, sp=false, ul=false, q=false, gb=false, fin=false}
	if not m is Dictionary or not m.get("h") is Dictionary or not m.get("c") is Dictionary: return I
	var h: Dictionary = m.h
	for key in ["left", "right", "block", "punch"]:
		if not h.get(key) is bool: return I
	var c := {}
	for key in BUTTONS + ["tap", "spell", "choice"]:
		if not m.c.has(key): continue
		var count = m.c[key]
		if not count is int or count < 0 or count > 2147483647: return I
		if key == "choice" and count > 5: return I
		c[key] = count
	var e = func(a: String) -> bool: return int(c.get(a, 0)) > int(last_cnt.get(a, 0))
	I = {l=h.left, r=h.right, up=e.call("jump"), b=h.block, bs=e.call("block"), pp=e.call("punch"), kp=e.call("kick"),
		sp=e.call("special"), ul=e.call("ultra"), q=e.call("swap"), gb=e.call("grab"),
		fin=(h.block and e.call("punch")) or (h.punch and e.call("block")), mx=e.call("maximum"), bd=e.call("board"),
		tap=clampi(int(c.get("tap", 0)) - int(last_cnt.get("tap", 0)), 0, 6)}
	I.spell = int(c.get("choice", -1)) if e.call("spell") else -1
	last_cnt.merge(c, true)
	return I
