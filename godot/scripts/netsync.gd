extends RefCounted
## What travels over the network during a multiplayer match (see net.gd):
## - map_xml / parse_map: the arena the host chose, as XML (arena, time of day, fighters, arena objects);
## - snapshot / apply: the host's frame: player 1's movement and buttons, the buttons player 2 may use,
##   the bots' movements and the rest of the fight state;
## - guest_input / host_input: player 2's movement (X/Y) and pressed buttons.

const Fighter := preload("res://scripts/fighter.gd")
const D := preload("res://scripts/data.gd")
const Maps := preload("res://scripts/maps.gd")

## Fight state the guest draws from. Fighters, the sea and the bots go separately.
const GAME_VARS := ["ph", "pT", "round_n", "wins", "timer", "msg", "msg_t", "msg_kind", "cut", "grab", "fin", "fin_fx",
	"drops", "ult_ko", "ult_used", "day_p", "puddles", "clk", "loading", "sel", "rate", "first_hit", "parts", "pops",
	"calls", "shake", "hitstop", "slow", "white", "blur", "map", "match_map", "props", "spikes", "strikes", "flash_t",
	"boss_fight", "proj", "quake", "shock", "tod_mode", "waves", "shells", "coop", "boss_tgt", "coop_down", "bot_live",
	"spfx", "clash", "clash_end_t", "stopper", "stop_left"]
## Purely cosmetic game fields dropped on heavily congested links (tier 2).
const GAME_COSMETIC := ["parts", "pops", "calls", "blur", "white", "puddles", "shake"]
## Bots: everything that moves on its own besides the two players.
const SEA_BOTS := ["gulls", "eggs", "chicks", "fish"]
const GAME_BOTS := ["lizard", "pilot", "boxes", "turrets", "golems"]
const FIGHTER_SKIP := ["i", "ch", "ch0", "alt"]
## Fighter fields recomputed locally by draw.gd or purely decorative (skipped in compact/delta tiers).
const FIGHTER_COSMETIC := ["hand_pos", "head_pos", "sh_pos", "trail"]
const BUTTONS := ["left", "right", "jump", "block", "punch", "kick", "special", "ultra", "swap", "grab", "maximum"]
const TOD_MODES := ["cycle", "morning", "sunset", "night"]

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

static func _valid_char(id: int) -> bool:
	return (id >= 0 and id < D.CHARS.size()) or (id in D.BOSS_IDS)

## Safe value parser for XML prop attributes: accepts only primitives (null/bool/int/float/String/Vector2/Color),
## never calls str_to_var() so untrusted network XML cannot instantiate GDScript or Object resources.
static func _parse_safe_var(raw: String):
	var s := raw.strip_edges()
	if s == "" or s == "null":
		return null
	if s == "true":
		return true
	if s == "false":
		return false
	if s.length() >= 2 and s.begins_with("\"") and s.ends_with("\""):
		return s.substr(1, s.length() - 2).c_unescape()
	if s.is_valid_int():
		return int(s)
	if s.is_valid_float():
		return float(s)
	if s.begins_with("Vector2(") and s.ends_with(")"):
		var parts := s.substr(8, s.length() - 9).split(",")
		if parts.size() == 2 and parts[0].strip_edges().is_valid_float() and parts[1].strip_edges().is_valid_float():
			return Vector2(float(parts[0]), float(parts[1]))
		return null
	if s.begins_with("Color(") and s.ends_with(")"):
		var parts := s.substr(6, s.length() - 7).split(",")
		if parts.size() in [3, 4]:
			var nums := []
			for pt in parts:
				var t := pt.strip_edges()
				if not t.is_valid_float():
					return null
				nums.append(float(t))
			return Color(nums[0], nums[1], nums[2], nums[3] if nums.size() == 4 else 1.0)
		return null
	return null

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
	if xml.length() > 65536:
		return out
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
				var mid := str(a.get("id", "canyon")).strip_edges()
				out.id = mid if mid.length() > 0 and mid.length() <= 24 else "canyon"
				var tod := str(a.get("tod", "cycle"))
				out.tod = tod if tod in TOD_MODES else "cycle"
				out.day = clampf(float(a.get("day", "0")), 0.0, 4.0)
				out.round = clampi(int(a.get("round", "1")), 1, 99)
				var b := int(a.get("boss", "-1"))
				out.boss = b if b in D.BOSS_IDS else -1
			"fighter":
				if a.has("side") and a.has("char"):
					var side := clampi(int(a.side), 0, 1)
					var cid := int(a.char)
					if _valid_char(cid):
						out.sel[side] = cid
			"prop":
				if out.props.size() >= 32:
					continue
				var p = {}
				for k in a:
					var val = _parse_safe_var(a[k])
					if val != null:
						p[k] = val
				var pt = p.get("type", "")
				if pt is String and pt in Maps.PROP_TYPES:
					out.props.append(p)
	return out

# ---------------------------------------------------------------- host -> guest
static func _quant(v, step: float):
	match typeof(v):
		TYPE_FLOAT:
			return snappedf(v, step)
		TYPE_VECTOR2:
			return Vector2(snappedf(v.x, step), snappedf(v.y, step))
		TYPE_DICTIONARY:
			var o = {}
			for k in v:
				o[k] = _quant(v[k], step)
			return o
		TYPE_ARRAY:
			var a = []
			for x in v:
				a.append(_quant(x, step))
			return a
	return v

static func snapshot(g, tier := 0) -> Dictionary:
	var F: Array = g.F
	var s = {t="snap", F=[]}
	var fskip: Array = FIGHTER_SKIP if tier == 0 else FIGHTER_SKIP + FIGHTER_COSMETIC
	for f in F:
		var fs = {}
		for k in _vars(f, fskip):
			var v = enc(f.get(k), F)
			if tier >= 2:
				v = _quant(v, 0.05 if k == "pose" else 0.5)
			fs[k] = v
		if tier >= 1:
			fs["trail"] = []
		s.F.append(fs)
	for k in GAME_VARS:
		if tier >= 2 and k in GAME_COSMETIC:
			var cur = g.get(k)
			s[k] = [] if cur is Array else (0.0 if cur is float else (0 if cur is int else cur))
		else:
			var v = enc(g.get(k), F)
			s[k] = _quant(v, 0.5) if tier >= 2 else v
	var sea = {}
	for k in _vars(g.sea, ["g"] + SEA_BOTS):
		var v = enc(g.sea.get(k), F)
		sea[k] = _quant(v, 0.5) if tier >= 2 else v
	s["sea"] = sea
	var bots = {}
	for k in SEA_BOTS:
		var v = enc(g.sea.get(k), F)
		bots[k] = _quant(v, 0.5) if tier >= 2 else v
	for k in GAME_BOTS:
		var v = enc(g.get(k), F)
		bots[k] = _quant(v, 0.5) if tier >= 2 else v
	s["bots"] = bots
	var a = F[0]
	s["p1"] = {x=a.x, y=a.y, vx=a.vx, vy=a.vy, face=a.face, keys=g.held.duplicate()}
	var p2 = F[2] if g.coop and F.size() > 2 else F[1]
	s["avail"] = g.avail_of(p2, g.foe(p2))
	s["sfx"] = g.sfx_out
	s["hap"] = g.hap_out
	return s

## Computes a delta snapshot against `prev` (a previous keyframe). Only changed fields are included.
static func delta(cur: Dictionary, prev: Dictionary, seq: int, base_seq: int) -> Dictionary:
	var d = {t="dsnap", seq=seq, base=base_seq}
	var curF: Array = cur.get("F", [])
	var prevF: Array = prev.get("F", [])
	if curF.size() != prevF.size():
		d["F"] = curF
	else:
		var df = []
		var any_f := false
		for i in curF.size():
			var cf: Dictionary = curF[i]
			var pf: Dictionary = prevF[i]
			var fd = {}
			for k in cf:
				if not pf.has(k) or cf[k] != pf[k]:
					if k == "pose" and cf[k] is Dictionary and pf.get(k) is Dictionary:
						var pd = {}
						for pk in cf[k]:
							if pf[k].get(pk) != cf[k][pk]:
								pd[pk] = cf[k][pk]
						if not pd.is_empty():
							fd["pose"] = pd
					else:
						fd[k] = cf[k]
			if not fd.is_empty():
				any_f = true
			df.append(fd)
		if any_f:
			d["F"] = df
	for k in GAME_VARS:
		if cur.has(k) and (not prev.has(k) or cur[k] != prev[k]):
			d[k] = cur[k]
	for sub in ["sea", "bots", "avail", "p1"]:
		var cs = cur.get(sub)
		var ps = prev.get(sub)
		if cs is Dictionary and ps is Dictionary:
			var sd = {}
			for k in cs:
				if not ps.has(k) or cs[k] != ps[k]:
					sd[k] = cs[k]
			if not sd.is_empty():
				d[sub] = sd
		elif cs != ps:
			d[sub] = cs
	var sfx = cur.get("sfx", [])
	if sfx is Array and not sfx.is_empty():
		d["sfx"] = sfx
	var hap = cur.get("hap", [])
	if hap is Array and not hap.is_empty():
		d["hap"] = hap
	return d

## Rebuilds a full snapshot dictionary by merging a delta `d` onto `base` (the keyframe).
static func merge_delta(base: Dictionary, d: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	out["t"] = "snap"
	if d.has("seq"):
		out["seq"] = d["seq"]
	if d.has("F") and d["F"] is Array:
		var df: Array = d["F"]
		var bf: Array = out.get("F", [])
		if df.size() == bf.size():
			for i in df.size():
				if df[i] is Dictionary and bf[i] is Dictionary:
					for k in df[i]:
						if k == "pose" and df[i][k] is Dictionary and bf[i].get("pose") is Dictionary:
							for pk in df[i][k]:
								bf[i]["pose"][pk] = df[i][k][pk]
						else:
							bf[i][k] = df[i][k]
		else:
			out["F"] = df
	for k in GAME_VARS:
		if d.has(k):
			out[k] = d[k]
	for sub in ["sea", "bots", "avail", "p1"]:
		if d.has(sub):
			if d[sub] is Dictionary and out.get(sub) is Dictionary:
				for k in d[sub]:
					out[sub][k] = d[sub][k]
			else:
				out[sub] = d[sub]
	out["sfx"] = d.get("sfx", [])
	out["hap"] = d.get("hap", [])
	return out

static func apply(g, s: Dictionary) -> void:
	var sf = s.get("F", null)
	if not (sf is Array):
		return
	var n: int = sf.size()
	if n < 2 or n > 4:
		return
	g.F.resize(n)
	for i in n:
		if not (sf[i] is Dictionary):
			return
		var id := int(sf[i].get("id", 0))
		if not _valid_char(id):
			id = 0
		if g.F[i] == null or g.F[i].id != id:
			g.F[i] = Fighter.new(i, id)
	if n > 2:
		if g.F[0].id == g.F[2].id: g.F[2].make_alt()
	elif g.F[0].id == g.F[1].id: g.F[1].make_alt()
	var f_allowed := _vars(g.F[0], FIGHTER_SKIP)
	for i in n:
		var fs: Dictionary = sf[i]
		for k in fs:
			if k in f_allowed:
				g.F[i].set(k, dec(fs[k], g.F))
		if not g.F[i].sigil.is_empty(): g.F[i].refresh_form()
	for k in GAME_VARS:
		if s.has(k):
			g.set(k, dec(s[k], g.F))
	var s_sea = s.get("sea", null)
	if s_sea is Dictionary:
		var sea_allowed := _vars(g.sea, ["g"] + SEA_BOTS)
		for k in s_sea:
			if k in sea_allowed:
				g.sea.set(k, dec(s_sea[k], g.F))
	var s_bots = s.get("bots", null)
	if s_bots is Dictionary:
		for k in s_bots:
			if k in SEA_BOTS: g.sea.set(k, dec(s_bots[k], g.F))
			elif k in GAME_BOTS: g.set(k, dec(s_bots[k], g.F))
	var av = s.get("avail", null)
	if av is Dictionary:
		g.avail = av

# ---------------------------------------------------------------- guest -> host
## Held buttons, plus a press counter per button: a press survives a lost packet.
static func guest_input(g, held: Dictionary, cnt: Dictionary, seq: int) -> Dictionary:
	var f = g.F[g.me()]
	var mx = (1 if held.get("right", false) else 0) - (1 if held.get("left", false) else 0)
	var my = (-1 if held.get("jump", false) else 0) + (1 if held.get("block", false) else 0)
	return {t="in", seq=seq, h=held.duplicate(), c=cnt.duplicate(), mx=mx, my=my, x=f.x, y=f.y}

## Turns player 2's latest input into the same dictionary the local controls give.
static func host_input(m, last_cnt: Dictionary) -> Dictionary:
	var I = {l=false, r=false, up=false, b=false, bs=false, pp=false, kp=false, sp=false, ul=false, q=false, gb=false, fin=false}
	if not (m is Dictionary):
		return I
	var h = m.get("h", null)
	var c = m.get("c", null)
	if not (h is Dictionary) or not (c is Dictionary):
		return I
	var e = func(a: String) -> bool: return int(c.get(a, 0)) > int(last_cnt.get(a, 0))
	var hb := bool(h.get("block", false))
	var hp := bool(h.get("punch", false))
	I = {l=bool(h.get("left", false)), r=bool(h.get("right", false)), up=e.call("jump"), b=hb, bs=e.call("block"), pp=e.call("punch"), kp=e.call("kick"),
		sp=e.call("special"), ul=e.call("ultra"), q=e.call("swap"), gb=e.call("grab"),
		fin=(hb and e.call("punch")) or (hp and e.call("block")), mx=e.call("maximum"),
		tap=clampi(int(c.get("tap", 0)) - int(last_cnt.get("tap", 0)), 0, 6)}
	I.spell = int(c.get("choice", -1)) if e.call("spell") else -1
	last_cnt.merge(c, true)
	return I
