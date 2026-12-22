extends RefCounted
## Arenas described by data alone: an XML file with the palette, the parallax hills, the sun, the clouds and the
## arena objects. They are drawn by Landscapes.generic, so a new arena needs no new code.
##
## They come from res://maps/*.xml (shipped with the game) and user://maps/*.xml (received from a host).
## In multiplayer the host sends every XML arena the guest does not have before the match (see net.gd):
## the guest checks the file, saves it under user://maps and can vote for it and play on it at once.
## Fighters and built-in arenas are program code: those still need the game itself to be updated.

const D := preload("res://scripts/data.gd")
const DIR_RES := "res://maps"
const DIR_USER := "user://maps"
const MAX_BYTES := 32768
const USER_LIMIT := 64
## Arena objects an XML arena may place (they all exist in every version that can read XML arenas).
const PROP_TYPES := ["cactus", "rock", "hay", "pot", "crystal", "crates", "barrel", "lantern", "snowman", "snowball", "palm", "coconut"]

static var defs := {}      # id -> parsed definition (see parse)
static var _loaded := false

## Every arena that can be voted for: the built-in ones, then the XML ones.
static func ids() -> Array:
	load_all()
	var out: Array = D.MAP_IDS.duplicate()
	var extra: Array = defs.keys()
	extra.sort()
	for id in extra:
		if not id in out: out.append(id)
	return out

static func is_xml(id: String) -> bool:
	load_all()
	return defs.has(id)

static func load_all() -> void:
	if _loaded:
		return
	_loaded = true
	for dir in [DIR_RES, DIR_USER]:
		for fn in _list(dir):
			var f := FileAccess.open(dir.path_join(fn), FileAccess.READ)
			if not f or f.get_length() > MAX_BYTES: continue
			var d := parse(f.get_as_text())
			if d.is_empty(): continue
			if dir == DIR_USER and (fn != d.id + ".xml" or defs.has(d.id)): continue
			register(d)

static func _list(dir: String) -> Array:
	var out: Array = []
	var da := DirAccess.open(dir)
	if da == null:
		return out
	for fn in da.get_files():
		# exported builds list the file itself (no .remap for plain text files)
		if fn.ends_with(".xml") and not da.is_link(fn): out.append(fn)
		if dir == DIR_USER and out.size() >= USER_LIMIT: break
	out.sort()
	return out

## The XML of an arena, exactly as it was read (sent to the guest as it is).
static func xml_of(id: String) -> String:
	load_all()
	return defs[id].xml if defs.has(id) else ""

## Reads and checks an arena file. Returns {} when anything is wrong: unknown or missing fields are
## replaced by safe defaults, numbers are clamped, and only known arena objects are accepted.
static func parse(xml: String) -> Dictionary:
	if xml.length() == 0 or xml.length() > MAX_BYTES:
		return {}
	var xp := XMLParser.new()
	var bytes := xml.to_utf8_buffer()
	if bytes.size() > MAX_BYTES or xp.open_buffer(bytes) != OK:
		return {}
	var d := {id="", names={}, pal={}, hills=[], props=[], sun={}, clouds=8, xml=xml}
	var seen_arena := false
	while true:
		var r := xp.read()
		if r == ERR_FILE_EOF:
			break
		if r != OK:
			return {}
		if xp.get_node_type() != XMLParser.NODE_ELEMENT:
			continue
		var a := {}
		for i in xp.get_attribute_count():
			a[xp.get_attribute_name(i)] = xp.get_attribute_value(i).xml_unescape()
		match xp.get_node_name():
			"arena":
				seen_arena = true
				d.id = str(a.get("id", ""))
				d.clouds = clampi(int(a.get("clouds", "8")), 0, 20)
			"name":
				var lg := str(a.get("lang", "en"))
				if lg in ["en", "ru"]: d.names[lg] = str(a.get("text", "")).strip_edges().left(24)
			"sky":
				d.pal["sky"] = [_col(a, "top", "#4a6a9a"), _col(a, "high", "#7a9ac0"), _col(a, "low", "#c8d8e8"), _col(a, "horizon", "#e8eef4")]
				d.pal["star"] = clampf(float(a.get("stars", "0")), 0, 1)
			"ground":
				d.pal["gr"] = [_col(a, "top", "#c8a070"), _col(a, "mid", "#a07a50"), _col(a, "low", "#6a4a30")]
			"light":
				d.pal["amb"] = _col(a, "ambient", "#ffffff")
				d.pal["rim"] = _col(a, "rim", "#fff0d0")
				d.pal["rim_k"] = clampf(float(a.get("rim_k", ".8")), 0, 1.2)
				d.pal["shade"] = _col(a, "shade", "#3a2a4a")
				d.pal["ldir"] = Vector2(clampf(float(a.get("dir_x", ".3")), -1, 1), -1.0)
				d.pal["dust"] = _col(a, "dust", "#ffffff60")
			"sun":
				d.sun = {x=clampf(float(a.get("x", "700")), -100, 1060), y=clampf(float(a.get("y", "200")), -100, 430),
					r=clampf(float(a.get("r", "50")), 0, 160), c=_col(a, "color", "#fff1ab")}
			"hill":
				if d.hills.size() < 8:
					d.hills.append({y=clampf(float(a.get("y", "330")), 150, 430), amp=clampf(float(a.get("amp", "30")), 0, 120),
						seed=clampf(float(a.get("seed", "1")), -50, 50), c=_col(a, "color", "#806050"), par=clampf(float(a.get("parallax", ".05")), 0, .3)})
			"prop":
				var t := str(a.get("type", ""))
				if t in PROP_TYPES and d.props.size() < 6:
					d.props.append({type=t, x=clampf(float(a.get("x", "480")), 60, 900)})
	if not seen_arena or not _good_id(d.id) or d.id in D.MAP_IDS or d.id in ["ship", "hell", "circus"]:
		return {}
	if not d.names.has("en"): d.names["en"] = d.id.capitalize()
	if not d.names.has("ru"): d.names["ru"] = d.names.en
	# the palette every arena needs (the lighting shader and the HUD read these)
	var hz: Color = d.pal.get("sky", [Color("#4a6a9a")])[-1]
	var defaults := {sky=[Color("#4a6a9a"), Color("#7a9ac0"), Color("#c8d8e8"), Color("#e8eef4")],
		gr=[Color("#c8a070"), Color("#a07a50"), Color("#6a4a30")], star=0.0, amb=Color(1, 1, 1), rim=Color(1, .94, .8),
		rim_k=.8, shade=Color(.25, .18, .3), ldir=Vector2(.3, -1), dust=Color(1, 1, 1, .35)}
	for k in defaults:
		if not d.pal.has(k): d.pal[k] = defaults[k]
	var hl: Array = d.hills
	d.pal["far"] = hl[0].c if hl.size() > 0 else hz.darkened(.3)
	d.pal["mid"] = hl[-1].c if hl.size() > 0 else hz.darkened(.5)
	d.pal["fire"] = 0.0
	d.pal["glow"] = Vector2(d.sun.x, d.sun.y) if not d.sun.is_empty() else Vector2(480, -300)
	d.pal["glow_k"] = .3 if not d.sun.is_empty() else 0.0
	d.pal["glow_c"] = d.sun.get("c", Color(1, .9, .7))
	return d

static func _good_id(id: String) -> bool:
	if id.length() < 3 or id.length() > 16:
		return false
	for ch in id:
		if not (ch in "abcdefghijklmnopqrstuvwxyz0123456789_"):
			return false
	return id[0] in "abcdefghijklmnopqrstuvwxyz"

static func _col(a: Dictionary, k: String, def: String) -> Color:
	var s := str(a.get(k, def)).strip_edges()
	if not s.begins_with("#") or not s.substr(1).is_valid_hex_number() or not s.length() in [7, 9]:
		s = def
	return Color(s)

## Makes a parsed arena playable: palette, objects and its name in both languages.
static func register(d: Dictionary) -> void:
	defs[d.id] = d
	D.MAPS[d.id] = d.pal
	D.PROPS[d.id] = d.props
	var L = Engine.get_main_loop().root.get_node_or_null("Lang") if Engine.get_main_loop() is SceneTree else null
	if L != null:
		L.extra["map_" + d.id] = d.names

## Guest: an arena file from the host. Checked, saved under user://maps and registered. Returns the id or "".
static func receive(xml: String) -> String:
	var d := parse(xml)
	if d.is_empty():
		return ""
	load_all()
	if defs.has(d.id):
		return d.id if defs[d.id].xml == xml else ""
	if _list(DIR_USER).size() >= USER_LIMIT: return ""
	if DirAccess.make_dir_recursive_absolute(DIR_USER) != OK: return ""
	var path: String = DIR_USER.path_join(d.id + ".xml")
	if FileAccess.file_exists(path): return ""
	var f := FileAccess.open(path + ".part", FileAccess.WRITE)
	if not f: return ""
	var ok := f.store_string(xml)
	f.close()
	if not ok or DirAccess.rename_absolute(path + ".part", path) != OK:
		DirAccess.remove_absolute(path + ".part")
		return ""
	register(d)
	return d.id

## Test helper: forget arenas received from a host (and their files).
static func forget_user() -> void:
	for fn in _list(DIR_USER):
		DirAccess.remove_absolute(DIR_USER + "/" + fn)
	for id in defs.keys():
		if not FileAccess.file_exists(DIR_RES + "/" + id + ".xml"):
			defs.erase(id)
