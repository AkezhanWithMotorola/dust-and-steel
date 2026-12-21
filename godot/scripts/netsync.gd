extends RefCounted
## What travels over the network during a multiplayer match (see net.gd):
## - map_xml / parse_map: the arena the host chose, as XML (arena, time of day, fighters, arena objects);
## - snapshot / apply: the host's frame: player 1's movement and buttons, the buttons player 2 may use,
##   the bots' movements and the rest of the fight state;
## - guest_input / host_input: player 2's movement (X/Y) and pressed buttons.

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

static func _vars(obj: Object, skip: Array) -> Array:
	var out = []
	for p in obj.get_script().get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not (p.name in skip):
			out.append(p.name)
	return out

# ---------------------------------------------------------------- map
## The arena as XML. Values keep their Godot type (var_to_str), so the guest rebuilds them exactly.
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
	var out = {id="canyon", tod="cycle", day=0.0, round=1, sel=[0, 5], props=[], boss=-1}
	var xp = XMLParser.new()
	if xp.open_buffer(xml.to_utf8_buffer()) != OK:
		return out
	while xp.read() == OK:
		if xp.get_node_type() != XMLParser.NODE_ELEMENT:
			continue
		var a = {}
		for i in xp.get_attribute_count():
			a[xp.get_attribute_name(i)] = xp.get_attribute_value(i).xml_unescape()
		match xp.get_node_name():
			"map":
				out.id = a.get("id", "canyon")
				out.tod = a.get("tod", "cycle")
				out.day = float(a.get("day", "0"))
				out.round = int(a.get("round", "1"))
				out.boss = int(a.get("boss", "-1"))
			"fighter":
				out.sel[int(a.side)] = int(a.char)
			"prop":
				var p = {}
				for k in a:
					p[k] = str_to_var(a[k])
				out.props.append(p)
	return out

# ---------------------------------------------------------------- host -> guest
static func snapshot(g) -> Dictionary:
	var F: Array = g.F
	var s = {t="snap", F=[]}
	for f in F:
		var fs = {}
		for k in _vars(f, FIGHTER_SKIP):
			fs[k] = enc(f.get(k), F)
		s.F.append(fs)
	for k in GAME_VARS:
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

static func apply(g, s: Dictionary) -> void:
	var n: int = s.F.size()
	g.F.resize(n)
	for i in n:
		var id = int(s.F[i].id)
		if g.F[i] == null or g.F[i].id != id:
			g.F[i] = Fighter.new(i, id)
	if n > 2:
		if g.F[0].id == g.F[2].id: g.F[2].make_alt()
	elif g.F[0].id == g.F[1].id: g.F[1].make_alt()
	for i in n:
		var fs: Dictionary = s.F[i]
		for k in fs:
			g.F[i].set(k, dec(fs[k], g.F))
		if not g.F[i].sigil.is_empty(): g.F[i].refresh_form()
	for k in GAME_VARS:
		if s.has(k):
			g.set(k, dec(s[k], g.F))
	for k in s.sea:
		g.sea.set(k, dec(s.sea[k], g.F))
	for k in s.bots:
		if k in SEA_BOTS: g.sea.set(k, dec(s.bots[k], g.F))
		else: g.set(k, dec(s.bots[k], g.F))
	g.avail = s.avail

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
	if m == null:
		return I
	var h: Dictionary = m.h
	var c: Dictionary = m.c
	var e = func(a: String) -> bool: return int(c.get(a, 0)) > int(last_cnt.get(a, 0))
	I = {l=h.left, r=h.right, up=e.call("jump"), b=h.block, bs=e.call("block"), pp=e.call("punch"), kp=e.call("kick"),
		sp=e.call("special"), ul=e.call("ultra"), q=e.call("swap"), gb=e.call("grab"),
		fin=(h.block and e.call("punch")) or (h.punch and e.call("block")), mx=e.call("maximum"), bd=e.call("board"),
		tap=clampi(int(c.get("tap", 0)) - int(last_cnt.get("tap", 0)), 0, 6)}
	I.spell = int(c.get("choice", -1)) if e.call("spell") else -1
	last_cnt.merge(c, true)
	return I
