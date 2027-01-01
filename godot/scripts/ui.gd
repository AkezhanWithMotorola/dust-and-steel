extends CanvasLayer
## Menus (main, fighter select, pause, result), language switch and touch controls.

const Deimas := preload("res://scripts/deimas.gd")
const D := preload("res://scripts/data.gd")
const Fighter := preload("res://scripts/fighter.gd")
const Pen := preload("res://scripts/pen.gd")
const Art := preload("res://scripts/draw.gd")
const Render := preload("res://scripts/render.gd")
const Maps := preload("res://scripts/maps.gd")

var game
var touch = false
var root: Control
var backdrop: ColorRect
var screen_fade: Tween
var menu: Control
var sel: Control
var bossm: Control
var pause: Control
var mp: Control              # multiplayer screens
var mp_box: VBoxContainer
var mp_view = "menu"         # menu, join (the rest follows Net's state)
var mp_ip = ""
var pause_btn: Button
var max_btn: Button
var board_btn: Button
var nn_l: Label
var pad: Node2D
var rev_box: HBoxContainer
var rev_yes: Button
var rev_no: Button
var rev_ad: Button
var noads_b: Button          # "No ads" in the menu
var offer_o: Control         # the card after a full-screen ad
var offer_b: Button
var offer_l: Label
var _offer_done := Callable()
var _fit := 1.0              # the menus shrink to leave room for the banner
var title_l: Label
var sub_l: Label
var mem_l: Label
var hint_l: Label
var go_b: Button
var result_mode = false
var result_title = ""
var result_text = ""
var rosters = [null, null]
var portraits: Array = []
var pause_line = ""
var shop_btns: Array = []   # [button, weapon type]
var price_lbls: Array = []  # [description label, fighter id] of fighters sold for Bunty
var flash_l: Label
var bal_l: Label
var _texts: Array = []   # [node, key] pairs refreshed on language change
var upd_ui               # update card and plate (scripts/update_ui.gd)
var _pads = [
	{a="swap", p=Vector2(46, 420), r=30, t="⇄"}, {a="jump", p=Vector2(120, 420), r=30, t="▲"},
	{a="left", p=Vector2(46, 494), r=30, t="◀"}, {a="right", p=Vector2(194, 494), r=30, t="▶"},
	{a="special", p=Vector2(837, 418), r=29, t="spec"}, {a="ultra", p=Vector2(913, 418), r=29, t="ult"},
	{a="block", p=Vector2(761, 491), r=33, t="blk"}, {a="grab", p=Vector2(761, 418), r=29, t="grb"}, {a="punch", p=Vector2(837, 491), r=33, t="pun"},
	{a="kick", p=Vector2(913, 491), r=33, t="kik"},
]

func _ready() -> void:
	layer = 10
	touch = DisplayServer.is_touchscreen_available()
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	# Share the dimming layer so switching cards never flashes the arena.
	backdrop = ColorRect.new()
	backdrop.color = Color(.07, .03, .1, .8)
	backdrop.modulate.a = 0.0
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	_build_menu()
	_build_select()
	_build_bosses()
	_build_pause()
	_build_pad()
	_build_revive()
	_build_mp()
	_build_offer()
	upd_ui = preload("res://scripts/update_ui.gd").new()
	add_child(upd_ui)
	upd_ui.setup(self)
	Net.changed.connect(_mp_rebuild)
	Lang.changed.connect(_refresh)
	_refresh()
	show_menu()

# ---------------------------------------------------------------- theme
func _sb(bg: Color, border: Color, r := 12, bw := 2) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(r)
	s.content_margin_left = 12; s.content_margin_right = 12
	s.content_margin_top = 6; s.content_margin_bottom = 6
	return s

func _theme() -> Theme:
	var th = Theme.new()
	th.default_font = ThemeDB.fallback_font
	th.default_font_size = 15
	th.set_stylebox("normal", "Button", _sb(Color("#3a1d45"), Color("#6b3a73")))
	th.set_stylebox("hover", "Button", _sb(Color("#4a2556"), Color("#8b5a93")))
	th.set_stylebox("pressed", "Button", _sb(Color("#ff7b22"), Color("#ffb25c")))
	th.set_stylebox("hover_pressed", "Button", _sb(Color("#ff8f3a"), Color("#ffcf6b")))
	th.set_stylebox("focus", "Button", _sb(Color(0, 0, 0, 0), Color("#2fd1b8"), 12, 3))
	th.set_color("font_color", "Button", Color("#fff3e4"))
	th.set_color("font_hover_color", "Button", Color("#ffffff"))
	th.set_color("font_pressed_color", "Button", Color("#1a0c22"))
	th.set_color("font_hover_pressed_color", "Button", Color("#1a0c22"))
	var card = _sb(Color("#22102b"), Color("#ff7b2255"), 18, 2)
	card.content_margin_left = 20; card.content_margin_right = 20
	card.content_margin_top = 14; card.content_margin_bottom = 14
	card.shadow_color = Color(0, 0, 0, .55)
	card.shadow_size = 24
	th.set_stylebox("panel", "PanelContainer", card)
	th.set_color("font_color", "Label", Color("#f3d9c4"))
	th.set_color("font_color", "CheckBox", Color("#f3d9c4"))
	th.set_color("font_hover_color", "CheckBox", Color("#ffffff"))
	th.set_color("font_pressed_color", "CheckBox", Color("#f3d9c4"))
	th.set_color("font_hover_pressed_color", "CheckBox", Color("#ffffff"))
	return th

func _overlay() -> Control:
	var o = Control.new()
	o.visible = false
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(o)
	return o

func _card(parent: Control, w: float) -> VBoxContainer:
	var cc = CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(cc)
	var pc = PanelContainer.new()
	pc.custom_minimum_size = Vector2(w, 0)
	cc.add_child(pc)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_child(v)
	return v

func _label(parent: Control, key: String, size := 13, col := Color("#c9a9c9")) -> Label:
	var l = Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	if key != "":
		_texts.append([l, key])
	return l

func _title(parent: Control, key: String) -> Label:
	var l = _label(parent, key, 36, Color("#ffb25c"))
	l.add_theme_font_override("font", Render.bold())
	l.add_theme_color_override("font_outline_color", Color("#7c2a63"))
	l.add_theme_constant_override("outline_size", 6)
	return l

func _button(parent: Control, key: String, cb: Callable, big := false) -> Button:
	var b = Button.new()
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(func():
		Sfx.play("up")
		Haptics.play("confirm" if big else "tap")
		cb.call())
	if big:
		b.add_theme_font_override("font", Render.bold())
		b.add_theme_font_size_override("font_size", 22)
		var s = _sb(Color("#e8703c"), Color("#ffcf6b"), 12, 2)
		s.content_margin_left = 34; s.content_margin_right = 34
		b.add_theme_stylebox_override("normal", s)
		b.add_theme_stylebox_override("hover", _sb(Color("#ff8f3a"), Color("#fff0b8")))
		b.add_theme_color_override("font_color", Color.WHITE)
	parent.add_child(b)
	if key != "":
		_texts.append([b, key])
	return b

func _seg(parent: Control, items: Array, current: String, cb: Callable) -> HBoxContainer:
	var h = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	parent.add_child(h)
	var grp = ButtonGroup.new()
	for it in items:
		var b = Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.custom_minimum_size = Vector2(0, 40)
		b.button_pressed = it[0] == current
		var val: String = it[0]
		b.pressed.connect(func():
			Sfx.play("up")
			Haptics.play("select")
			cb.call(val))
		h.add_child(b)
		_texts.append([b, it[1]])
	return h

# ---------------------------------------------------------------- screens
var foe_lv: Control       # the Bot's level row (hidden for the AI)
var foe_ai_l: Label       # what the AI / Bot was trained on

func _refresh_foe() -> void:
	if foe_lv == null: return
	var bot: bool = game.foe_mode != "ai"
	foe_lv.modulate.a = 1.0 if bot else 0.0
	for b in foe_lv.get_children():
		b.disabled = not bot
		b.mouse_filter = Control.MOUSE_FILTER_STOP if bot else Control.MOUSE_FILTER_IGNORE
	if mem_l != null: _refresh()

func _build_menu() -> void:
	menu = _overlay()
	var v = _card(menu, 720)
	title_l = _title(v, "")
	sub_l = _label(v, "", 14, Color("#f3d9c4"))
	sub_l.custom_minimum_size = Vector2(660, 0)
	var cols = HBoxContainer.new()
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	cols.add_theme_constant_override("separation", 22)
	v.add_child(cols)
	var c1 = VBoxContainer.new()
	var c2 = VBoxContainer.new()
	cols.add_child(c1)
	cols.add_child(c2)
	_label(c1, "language")
	_seg(c1, [["en", "lang_en"], ["ru", "lang_ru"]], Lang.lang, func(l): Lang.set_lang(l))
	# the opponent: the Bot with two levels, or the AI (no levels: press and it fights at its best)
	_label(c1, "opponent_k")
	_seg(c1, [["bot", "foe_bot"], ["ai", "foe_ai"]], game.foe_mode, func(m):
		game.set_opponent(m)
		_refresh_foe())
	# the Bot's level, right under it; for the AI the row fades out but keeps its place (nothing jumps)
	foe_lv = _seg(c1, [["0", "easy"], ["1", "medium"]], str(clampi(int(Save.get_value("diff", 1)), 0, 1)), func(d):
		game.set_opponent("bot", int(d))
		_refresh_foe())
	foe_ai_l = Label.new()
	foe_ai_l.add_theme_font_size_override("font_size", 12)
	foe_ai_l.add_theme_color_override("font_color", Color("#8ffff0"))
	foe_ai_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(c2, "tod")
	_seg(c2, [["cycle", "cycle"], ["morning", "morning"], ["sunset", "sunset"], ["night", "night"]], game.tod_mode, func(t):
		game.tod_mode = t
		game.day_p = 0.0 if t == "cycle" else float(D.TORD.find(t))
		Save.set_value("tod", t))
	var chk = CheckBox.new()
	chk.button_pressed = game.no_block
	chk.toggled.connect(func(on):
		game.no_block = on
		Save.set_value("noblock", on))
	var ch_box = CenterContainer.new()
	ch_box.custom_minimum_size = Vector2(0, 56)
	ch_box.add_child(chk)
	c2.add_child(ch_box)
	_texts.append([chk, "noblock"])
	var hchk = CheckBox.new()
	hchk.button_pressed = Haptics.enabled
	hchk.toggled.connect(func(on): Haptics.set_enabled(on))
	var hrow = HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 18)
	hrow.add_child(hchk)
	var hai = CheckBox.new()   # items vibrate by the vibration AI (scripts/haptic_ai.gd)
	hai.button_pressed = Haptics.ai_on
	hai.toggled.connect(func(on): Haptics.set_ai(on))
	hrow.add_child(hai)
	_texts.append([hai, "haptic_ai"])
	if Sfx.space != null:
		var h3 = CheckBox.new()   # sounds through a model of the head (best in headphones) or plain left-right
		h3.button_pressed = Sfx.headphones
		h3.toggled.connect(func(on): Sfx.set_headphones(on))
		hrow.add_child(h3)
		_texts.append([h3, "space3d"])
	var hbox = CenterContainer.new()
	hbox.add_child(hrow)
	c2.add_child(hbox)
	v.add_child(foe_ai_l)   # one line under the settings: what the opponent was trained on
	_refresh_foe()
	_texts.append([hchk, "haptics"])
	var gb = HBoxContainer.new()
	gb.alignment = BoxContainer.ALIGNMENT_CENTER
	gb.add_theme_constant_override("separation", 12)
	v.add_child(gb)
	go_b = _button(gb, "", _on_go, true)
	var open_mp = func():
		mp_view = "menu"
		Net.err = ""
		show_mp()
	_button(gb, "mp", open_mp, true).visible = Net.supported()
	noads_b = _button(gb, "", func(): Shop.buy())
	noads_b.visible = false
	var mh = HBoxContainer.new()
	mh.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(mh)
	mem_l = _label(mh, "", 13, Color("#8ffff0"))
	mem_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	var rb = _button(mh, "reset_mem", func():
		game.brain.reset()
		_refresh())
	rb.custom_minimum_size = Vector2(0, 34)
	rb.add_theme_font_size_override("font_size", 12)
	nn_l = _label(v, "", 12, Color("#b6ffb0"))
	nn_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	if touch:
		_label(v, "rotate", 13, Color("#ffcf6b"))
	hint_l = _label(v, "hint_touch" if touch else "hint_kb", 12)
	hint_l.custom_minimum_size = Vector2(660, 0)

# Keep the original card width in both languages, including the vote marker.
func _arena_button(b: Button) -> void:
	for state in ["normal", "pressed", "hover", "hover_pressed"]:
		var style: StyleBoxFlat = b.get_theme_stylebox(state).duplicate()
		style.content_margin_left = 8
		style.content_margin_right = 8
		b.add_theme_stylebox_override(state, style)

func _build_select() -> void:
	sel = _overlay()
	var v = _card(sel, 880)
	v.add_theme_constant_override("separation", 3)
	_title(v, "select_title").add_theme_font_size_override("font_size", 28)
	for side in 2:
		_label(v, "your_fighter" if side == 0 else "opponent")
		var h = HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 6)
		v.add_child(h)
		var grp = ButtonGroup.new()
		var btns = []
		var n: int = D.roster(side).size()
		var bw: float = min(112.0, floor((860.0 - 6.0 * (n - 1)) / n))
		for id in D.CHARS.size():
			if D.CHARS[id].side != side:
				continue
			btns.append(_roster_button(h, grp, side, id, bw))
		rosters[side] = btns
	# shop: buy a weapon for the arena with Bunty
	var shop = HBoxContainer.new()
	shop.alignment = BoxContainer.ALIGNMENT_CENTER
	shop.add_theme_constant_override("separation", 5)
	v.add_child(shop)
	bal_l = _label(shop, "", 13, Color("#ffd24a"))
	bal_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	var sg = ButtonGroup.new()
	for t in ["", "stick", "dagger", "club", "sword", "crossbow"]:
		var b = Button.new()
		b.toggle_mode = true
		b.button_group = sg
		b.custom_minimum_size = Vector2(0, 30)
		b.add_theme_font_size_override("font_size", 12)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			game.buy = t
			Sfx.play("coin" if t != "" else "up")
			_refresh())
		shop.add_child(b)
		shop_btns.append([b, t])
	flash_l = _label(v, "", 13, Color("#ffd24a"))
	flash_l.text = ""
	flash_l.custom_minimum_size = Vector2(0, 0)
	# arena choice
	var mrow = HBoxContainer.new()
	mrow.alignment = BoxContainer.ALIGNMENT_CENTER
	mrow.add_theme_constant_override("separation", 6)
	v.add_child(mrow)
	var ml = _label(mrow, "map", 13, Color("#c9a9c9"))
	ml.autowrap_mode = TextServer.AUTOWRAP_OFF
	var items = [["random", "map_random"]]
	for m in Maps.ids(): items.append([m, "map_" + m])
	_seg(mrow, items, game.map_mode, func(m):
		game.map_mode = m
		Save.set_value("map", m))
	for b in mrow.get_child(1).get_children():
		_arena_button(b)
		b.custom_minimum_size = Vector2(0, 30)
		b.add_theme_font_size_override("font_size", 12)
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	_button(row, "bosses", func():
		_fade_to(bossm))
	_button(row, "random", func():
		var r0 = D.roster(0).filter(func(i): return game.owns(i))
		var r1 = D.roster(1)
		_pick(0, r0[randi() % r0.size()])
		_pick(1, r1[randi() % r1.size()]))
	_button(row, "fight", _on_fight, true)
	_button(row, "back", func():
		game.ph = "menu"
		show_menu())

## Bosses menu: four cards with the boss, its arena and how to beat it.
func _build_bosses() -> void:
	bossm = _overlay()
	var v = _card(bossm, 920)
	_title(v, "boss_title").add_theme_font_size_override("font_size", 28)
	var pick_l = _label(v, "boss_pick", 13, Color("#f3d9c4"))
	pick_l.name = "BossPick"
	var h = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	var cw = min(168.0, floor((880.0 - 8.0 * (D.BOSS_IDS.size() - 1)) / D.BOSS_IDS.size()))
	for id in D.BOSS_IDS:
		var ch: Dictionary = D.char_of(id)
		var b = Button.new()
		b.custom_minimum_size = Vector2(cw, 352)
		b.add_theme_stylebox_override("normal", _sb(ch.tint.darkened(.8), ch.acc.darkened(.3), 14))
		b.add_theme_stylebox_override("hover", _sb(ch.tint.darkened(.65), ch.acc, 14, 3))
		b.pressed.connect(func():
			Sfx.play("coin")
			game.start_boss(id))
		h.add_child(b)
		var bv = VBoxContainer.new()
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bv.add_theme_constant_override("separation", 2)
		b.add_child(bv)
		var pic = Control.new()
		pic.custom_minimum_size = Vector2(cw, 118)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.draw.connect(func():
			var f = Fighter.new(1, id)
			f.x = 0.0
			f.face = -1.0
			f.anim = 1.1
			var k = .4
			var pn = Pen.new(pic)
			pn.circ(Vector2(cw / 2, 72), 48, Color(ch.acc, .16))
			pn.push(Transform2D(0, Vector2(k, k), 0, Vector2(cw / 2, 114 - D.GY * k)))
			Art.fighter(pn, f, false)
			pn.pop())
		bv.add_child(pic)
		portraits.append(pic)
		var n = _label(bv, "n_" + ch.key, 17 if D.BOSS_IDS.size() > 6 else 18, ch.acc.lightened(.3))
		n.add_theme_font_override("font", Render.bold())
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var d = _label(bv, "d_" + ch.key, 11, Color("#f3d9c4"))
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ar = _label(bv, "arena_" + ch.arena, 11, Color("#ffcf6b"))
		ar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m = _label(bv, "m_" + ch.key, 10, Color("#c9a9c9"))
		m.custom_minimum_size = Vector2(cw - 8, 0)
		m.max_lines_visible = 7
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	_button(row, "back", func():
		_fade_to(sel))

func _roster_button(parent: Control, grp: ButtonGroup, side: int, id: int, bw := 112.0) -> Button:
	var b = Button.new()
	b.toggle_mode = true
	b.button_group = grp
	b.custom_minimum_size = Vector2(bw, 146)
	b.add_theme_stylebox_override("normal", _sb(Color("#23122c"), Color("#6b3a73"), 14))
	b.add_theme_stylebox_override("pressed", _sb(Color("#ff7b2240"), Color("#ffcf6b"), 14, 3))
	b.add_theme_stylebox_override("hover_pressed", _sb(Color("#ff7b2250"), Color("#ffcf6b"), 14, 3))
	b.button_pressed = game.sel[side] == id
	b.pressed.connect(func():
		if not game.owns(id):
			# a locked fighter: the press buys it when there is enough Bunty
			b.set_pressed_no_signal(false)
			if game.buy_char(id):
				Sfx.play("coin")
				Haptics.play("select")
				_pick(side, id)
				game.pop(480, 300, Lang.t("char_bought", {n=Lang.t("n_" + D.CHARS[id].key)}), Color("#ffd24a"))
				_flash(Lang.t("char_bought", {n=Lang.t("n_" + D.CHARS[id].key)}))
			else:
				Sfx.play("blk")
				_flash(Lang.t("char_need"))
				var tw = b.create_tween()
				tw.tween_property(b, "position:x", b.position.x + 6, .05)
				tw.tween_property(b, "position:x", b.position.x - 6, .05)
				tw.tween_property(b, "position:x", b.position.x, .05)
			for q in rosters[side]: q.set_pressed_no_signal(false)
			var idx2 = D.roster(side).find(game.sel[side])
			if idx2 >= 0: rosters[side][idx2].set_pressed_no_signal(true)
			_refresh()
			return
		Sfx.play("up")
		Haptics.play("select")
		_pick(side, id))
	parent.add_child(b)
	var v = VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 0)
	b.add_child(v)
	var pic = Control.new()
	pic.custom_minimum_size = Vector2(bw, 74)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.draw.connect(_draw_portrait.bind(pic, side, id))
	v.add_child(pic)
	portraits.append(pic)
	# a long name (Хризантема) gets a smaller font instead of breaking mid-word on a narrow card
	var nfs: int = 15 if bw >= 100 else 13
	if Lang.t("n_" + D.CHARS[id].key).length() * nfs * .62 > bw - 6:
		nfs = int(floor((bw - 6) / (Lang.t("n_" + D.CHARS[id].key).length() * .62)))
	var n = _label(v, "n_" + D.CHARS[id].key, max(9, nfs), Color("#ffcf6b"))
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.add_theme_font_override("font", Render.bold())
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st = Control.new()
	st.custom_minimum_size = Vector2(bw, 8)
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ch: Dictionary = D.CHARS[id]
	st.draw.connect(func():
		var vals = [ch.dm / 1.35, ch.spd / 1.35, ch.hp / 140.0]
		var cols = [Color("#ff7b22"), Color("#2fd1b8"), Color("#ffcf6b")]
		var sw: float = (bw - 28.0) / 3.0
		for i in 3:
			var x = 10.0 + i * (sw + 4)
			st.draw_rect(Rect2(x, 1, sw, 5), Color(1, 1, 1, .11))
			st.draw_rect(Rect2(x, 1, sw * clampf(vals[i], .12, 1.0), 5), cols[i]))
	v.add_child(st)
	var d = _label(v, "d_" + ch.key, 10 if bw >= 100 else 9, Color("#c9a9c9"))
	d.custom_minimum_size = Vector2(bw - 4, 28)
	d.max_lines_visible = 3
	d.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if D.price(id) > 0:
		d.name = "Desc%d" % id
		price_lbls.append([d, id])
	return b

func _draw_portrait(c: Control, side: int, id: int) -> void:
	var f = Fighter.new(side, id)
	f.x = 0.0
	f.face = 1.0
	f.anim = 1.1
	f.wp = null
	f.gl = null
	var cw: float = max(c.size.x, c.custom_minimum_size.x)
	var k = (.35 if f.ch.key == "mantis" else .37) * min(1.0, cw / 100.0)
	var pn = Pen.new(c)
	var locked: bool = not game.owns(id)
	if locked:
		pn.alpha = .35
	pn.push(Transform2D(0, Vector2(k, k), 0, Vector2(cw / 2, 72 - D.GY * k)))
	Art.fighter(pn, f, false)
	pn.pop()
	pn.alpha = 1.0
	if locked:
		# a padlock over the portrait
		var lc = Vector2(cw / 2, 40)
		pn.ring(lc + Vector2(0, -8), 8, Color("#ffd24a"), 3, PI, TAU)
		pn.rrect(lc.x - 11, lc.y - 8, 22, 18, 3, Color("#ffd24a"))
		pn.circ(lc + Vector2(0, 0), 3, Color("#3a2a10"))

func _build_pause() -> void:
	pause = _overlay()
	var v = _card(pause, 420)
	_title(v, "pause_title")
	var pl = _label(v, "", 15, Color("#f3d9c4"))
	pl.name = "PauseLine"
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	_button(row, "resume", func(): game.toggle_pause(), true)
	_button(row, "menu", func():
		pause.visible = false
		game.quit_to_menu())
	pause_btn = Button.new()
	pause_btn.text = "II"
	pause_btn.position = Vector2(D.W / 2 - 22, D.H - 54)
	pause_btn.size = Vector2(44, 44)
	pause_btn.add_theme_stylebox_override("normal", _sb(Color(.1, .05, .13, .67), Color(1, 1, 1, .27), 22))
	pause_btn.pressed.connect(func(): game.toggle_pause())
	root.add_child(pause_btn)
	# MAXIMUM: in a boss fight, cuts the boss's HP in half, then recharges (key M)
	max_btn = Button.new()
	max_btn.position = Vector2(D.W / 2 - 70, 100)
	max_btn.size = Vector2(140, 40)
	max_btn.focus_mode = Control.FOCUS_NONE
	max_btn.add_theme_font_override("font", Render.bold())
	max_btn.add_theme_font_size_override("font_size", 18)
	max_btn.add_theme_color_override("font_color", Color("#fff3c4"))
	max_btn.add_theme_stylebox_override("normal", _sb(Color("#b0201a"), Color("#ffd24a"), 12, 3))
	max_btn.add_theme_stylebox_override("hover", _sb(Color("#d8301f"), Color("#fff3a0"), 12, 3))
	max_btn.add_theme_stylebox_override("pressed", _sb(Color("#7a1410"), Color("#ffd24a"), 12, 3))
	max_btn.visible = false
	max_btn.add_theme_stylebox_override("disabled", _sb(Color("#3a1612"), Color("#8a6a3a"), 12, 2))
	max_btn.add_theme_color_override("font_disabled_color", Color("#c9a98a"))
	max_btn.pressed.connect(func(): game.want_max = true)
	root.add_child(max_btn)
	# "Board!": the docked ship waits a few seconds; nobody presses, it sails away (key B)
	board_btn = Button.new()
	board_btn.position = Vector2(D.W / 2 - 90, 100)
	board_btn.size = Vector2(180, 44)
	board_btn.focus_mode = Control.FOCUS_NONE
	board_btn.add_theme_font_override("font", Render.bold())
	board_btn.add_theme_font_size_override("font_size", 18)
	board_btn.add_theme_color_override("font_color", Color("#eaf8ff"))
	board_btn.add_theme_stylebox_override("normal", _sb(Color("#1d5a86"), Color("#8ad8ff"), 12, 3))
	board_btn.add_theme_stylebox_override("hover", _sb(Color("#2a74a8"), Color("#cfefff"), 12, 3))
	board_btn.add_theme_stylebox_override("pressed", _sb(Color("#123a58"), Color("#8ad8ff"), 12, 3))
	board_btn.visible = false
	board_btn.pressed.connect(func(): game.want_board = true)
	root.add_child(board_btn)

func _build_pad() -> void:
	pad = Node2D.new()
	add_child(pad)
	pad.visible = false
	pad.draw.connect(_draw_pad)
	for p in _pads:
		var b = TouchScreenButton.new()
		var sh = CircleShape2D.new()
		sh.radius = p.r + 6
		b.shape = sh
		b.shape_centered = true
		b.position = p.p
		b.action = p.a
		b.passby_press = p.a in ["left", "right"]
		pad.add_child(b)

## Revive offer buttons: on phones there is no keyboard, so Punch/Block are not enough.
func _build_revive() -> void:
	rev_box = HBoxContainer.new()
	rev_box.alignment = BoxContainer.ALIGNMENT_CENTER
	rev_box.add_theme_constant_override("separation", 18)
	rev_box.position = Vector2(D.W / 2 - 230, D.H / 2 + 104)
	rev_box.custom_minimum_size = Vector2(460, 0)
	rev_box.visible = false
	root.add_child(rev_box)
	rev_yes = _button(rev_box, "", func(): game.revive_button(true), true)
	rev_yes.custom_minimum_size = Vector2(250, 56)
	rev_ad = _button(rev_box, "", func(): game.revive_by_video(), true)
	rev_ad.custom_minimum_size = Vector2(230, 56)
	rev_ad.add_theme_font_size_override("font_size", 20)
	rev_no = _button(rev_box, "", func(): game.revive_button(false))
	rev_no.custom_minimum_size = Vector2(160, 56)
	rev_no.add_theme_font_size_override("font_size", 20)

## After a full-screen ad: an offer to get rid of them. Two clear buttons, no timer, the match starts after either.
func _build_offer() -> void:
	offer_o = _overlay()
	offer_o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim = ColorRect.new()
	dim.color = Color(.05, .02, .07, .8)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offer_o.add_child(dim)
	var v = _card(offer_o, 520)
	v.add_theme_constant_override("separation", 14)
	_title(v, "noads_title")
	offer_l = _label(v, "", 16, Color("#f3d9c4"))
	offer_l.custom_minimum_size = Vector2(460, 0)
	offer_b = _button(v, "", func(): Shop.buy(), true)
	_button(v, "noads_later", _offer_close)
	Shop.changed.connect(_refresh_noads)
	Ads.offer = _offer_open

func _offer_open(done: Callable) -> void:
	_offer_done = done
	offer_o.visible = true
	_refresh_noads()

func _offer_close() -> void:
	if not offer_o.visible or Shop.state == "buying": return
	offer_o.visible = false
	var d := _offer_done
	_offer_done = Callable()
	if d.is_valid(): d.call()

func _refresh_noads() -> void:
	var busy: bool = Shop.state in ["buying", "pending"]
	noads_b.visible = Shop.can_sell()
	noads_b.disabled = busy
	noads_b.text = Lang.t("noads_btn", {p=Shop.price})
	offer_b.disabled = busy
	offer_b.text = Lang.t("noads_pending" if Shop.state == "pending" else "noads_wait") if busy else Lang.t("noads_buy", {p=Shop.price})
	offer_l.text = Lang.t("noads_fail") if Shop.state == "error" else Lang.t("noads_text")
	if Shop.no_ads: _offer_close()

## The banner lies over the bottom edge, so the menus make room for it instead of hiding their buttons under it.
func _make_room(dt: float) -> void:
	Ads.want_banner((menu.visible or sel.visible or bossm.visible) and not offer_o.visible and not game.mp_playing)
	var win := Vector2(get_window().size)
	var k := minf(win.x / D.W, win.y / D.H)
	var cover := maxf(0.0, Ads.banner_px - (win.y - D.H * k) / 2.0) / maxf(.01, k)   # in the game's own units
	_fit = lerpf(_fit, 1.0 - minf(cover, 160.0) / D.H, minf(1.0, dt * 10.0))
	if absf(_fit - menu.scale.x) < .0005: return
	for o in [menu, sel, bossm]:
		o.pivot_offset = Vector2(D.W / 2.0, 0)
		o.scale = Vector2(_fit, _fit)

func _draw_pad() -> void:
	var f = game.F[game.me()]
	var c = game.cut
	var av: Dictionary = game.my_avail()
	for p in _pads:
		var on = Input.is_action_pressed(p.a)
		var fill = Color(1, 1, 1, .25 if on else .11)
		var ring = Color(1, 1, 1, .27)
		if p.a == "swap": fill = Color(1, .81, .42, .2); ring = Color("#ffcf6b")
		if p.a == "punch": fill = Color(1, .48, .13, .33 if not on else .5); ring = Color("#ffb25c")
		if p.a == "kick": fill = Color(.88, .35, .31, .33 if not on else .5); ring = Color("#ff9b8f")
		if p.a == "special" and av.get("special", false): fill = Color(.18, .82, .72, .4); ring = Color("#8ffff0")
		if p.a == "grab" and av.get("grab", false): fill = Color(1, .6, .55, .3); ring = Color("#ff9b8f")
		if av.get("finish", false) and (p.a == "punch" or p.a == "block"):
			var pl = .5 + .5 * sin(game.now * 10.0)
			fill = Color(.9, .1, .1, .45 + .3 * pl); ring = Color("#ffd0d0")
		if p.a == "ultra":
			if av.get("ultra", false): fill = Color(1, .24, .18, .53); ring = Color("#ffcf6b")
			else: fill = Color(1, 1, 1, .05); ring = Color(1, 1, 1, .12)
		if p.a == "block" and av.get("push", false):
			var pl2 = .5 + .5 * sin(game.now * 12.0)
			fill = Color(.6, .9, 1, .35 + .35 * pl2); ring = Color.WHITE
		if c != null and c.stage == "combo" and c.d == f:
			if p.a == "block": fill = Color(1, 1, 1, .4); ring = Color.WHITE
			if p.a == "punch" and f.wp == null: fill = Color(1, .81, .42, .6); ring = Color.WHITE
		pad.draw_circle(p.p, p.r, fill)
		pad.draw_arc(p.p, p.r, 0, TAU, 40, ring, 2, true)
		var t: String = p.t
		match t:
			"spec": t = Lang.t("spec").capitalize()
			"ult": t = "Ultra" if Lang.lang == "en" else "Ультра"
			"blk": t = Lang.t("a_b").capitalize()
			"pun": t = Lang.t("a_p").capitalize()
			"kik": t = Lang.t("a_k").capitalize()
			"grb": t = Lang.t("a_g").capitalize()
		Render.text(pad, p.p, t, 13 if t.length() > 1 else 20, Color.WHITE, 0, 0)

# ---------------------------------------------------------------- state
func _refresh() -> void:
	if foe_ai_l:
		foe_ai_l.text = Lang.t("foe_ai_note" if game.foe_mode == "ai" else "foe_bot_note", {n=_group(int(game.brain.train_meta.get("rounds", 0)))})
	for e in _texts:
		var node = e[0]
		var key: String = e[1]
		var txt: String
		if key == "lang_en": txt = "English"
		elif key == "lang_ru": txt = "Русский"
		else: txt = Lang.t(key, game.names())
		node.text = txt
	var a: Dictionary = game.names()
	a["g"] = D.CHARS[game.sel[1]].g
	if result_mode:
		title_l.text = result_title
		sub_l.text = result_text
		go_b.text = Lang.t("again")
	else:
		title_l.text = Lang.t("title")
		sub_l.text = Lang.t("subtitle", a)
		go_b.text = Lang.t("fight")
	var pct: int = game.brain.read_pct()
	var fav: String = game.brain.favourite()
	if pct >= 0:
		var b = a.duplicate()
		b["n"] = pct
		b["a"] = Lang.t("a_" + fav) if fav != "" else "—"
		mem_l.text = Lang.t("mem_pct", b)
	elif fav != "":
		mem_l.text = Lang.t("mem_some", a)
	else:
		mem_l.text = Lang.t("mem_none", a)
	if game.brain.watched > 0:
		mem_l.text += "   ·   " + Lang.t("mem_mp", {n=game.brain.watched})
	mem_l.text += "   ·   " + Lang.t("balance", {n=game.bunty})
	if nn_l and game.brain.use_net:
		var bn = game.brain
		nn_l.text = Lang.t("mem_nn", {l="%d→%d→%d→%d" % bn.LAYERS, r=bn.nn_rounds, m=bn.mistakes, c=bn.corrected})
	if game.buy != "" and game.bunty < D.WP_PRICE[game.buy]:
		game.buy = ""
	if bal_l:
		bal_l.text = Lang.t("balance", {n=game.bunty})
	for e in shop_btns:
		var b: Button = e[0]
		var t: String = e[1]
		if t == "":
			b.text = Lang.t("shop_none")
		else:
			b.text = game.iname({type=t}) + " · " + Lang.bunty(D.WP_PRICE[t])
			b.disabled = game.bunty < D.WP_PRICE[t]
		b.set_pressed_no_signal(game.buy == t)
	for e in price_lbls:
		var dl: Label = e[0]
		var cid: int = e[1]
		dl.text = Lang.t("d_" + D.CHARS[cid].key) if game.owns(cid) else Lang.t("char_buy", {b=Lang.bunty(D.price(cid))})
		dl.add_theme_color_override("font_color", Color("#c9a9c9") if game.owns(cid) else (Color("#ffd24a") if game.bunty >= D.price(cid) else Color("#ff8f7a")))
	var pl: Label = pause.find_child("PauseLine", true, false)
	if pl: pl.text = Lang.t("pause_line", a)
	var bp: Label = bossm.find_child("BossPick", true, false)
	if bp: bp.text = Lang.t("boss_pick", a)
	if offer_o: _refresh_noads()
	DisplayServer.window_set_title(Lang.t("title"))
	for p in portraits: p.queue_redraw()

## A short line on the fighter screen (bought, not enough Bunty) that fades out.
func _flash(txt: String) -> void:
	if flash_l == null:
		return
	flash_l.text = txt
	flash_l.modulate.a = 1.0
	var tw = flash_l.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(flash_l, "modulate:a", 0.0, .6)

func _fade_to(target: Control) -> void:
	if target != null and target.visible: return
	if screen_fade != null and screen_fade.is_valid(): screen_fade.kill()
	for c in [menu, sel, bossm, pause, mp]:
		c.visible = c == target
	screen_fade = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	screen_fade.tween_property(backdrop, "modulate:a", 1.0 if target else 0.0, .15)
	if target:
		target.modulate.a = 0.0
		screen_fade.tween_property(target, "modulate:a", 1.0, .19)

func show_menu() -> void:
	result_mode = false
	_refresh()
	_fade_to(menu)

func show_result(t: String, txt: String) -> void:
	result_mode = true
	result_title = t
	result_text = txt
	_refresh()
	_fade_to(menu)

func show_pause() -> void:
	var a: Dictionary = game.names()
	var pl: Label = pause.find_child("PauseLine", true, false)
	pl.text = Lang.t("pause_line", a)
	_fade_to(pause)

func hide_all() -> void:
	_fade_to(null)

func _pick(side: int, id: int) -> void:
	game.sel[side] = id
	for b in rosters[side]:
		b.button_pressed = false
	var idx = D.roster(side).find(id)
	rosters[side][idx].button_pressed = true
	game.reset_fighters()
	_refresh()

func _on_go() -> void:
	_refresh()
	game.ph = "sel"
	_fade_to(sel)

func _on_fight() -> void:
	if not game.owns(game.sel[0]):
		_pick(0, 0)
	result_mode = false
	game.start_match()   # the menu stays until then: an ad and the offer after it may come first

## Clash: a tap (or click) on your own colour of the split screen counts for you.
func _input(event: InputEvent) -> void:
	if game != null and game.loading != null:
		if game.loading.ph != "hold": return
		var key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_RIGHT, KEY_ENTER]
		var tap: bool = (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
		if key or (tap and Render.Ink.NEXT.has_point(event.position)) or event.is_action_pressed("punch"):
			game.tip_offset += 1
			get_viewport().set_input_as_handled()
		return
	if game != null and not game.paused and not pause.visible and game.ph == "fight" and game.loading == null:
		var f = game.F[game.me()]
		if f.id == Deimas.ID and Deimas.ready(game, f) and f.sigil.life <= 0:
			var choice := -1
			if event is InputEventKey and event.pressed and not event.echo:
				choice = event.keycode - KEY_1
			elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
				choice = posmod(f.sigil.choice + (1 if event.button_index == JOY_BUTTON_DPAD_DOWN else -1), Deimas.NAMES.size())
			elif f.sigil.menu > 0 and ((event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)):
				choice = Deimas.pick_at(event.position)
			if choice >= 0 and choice < Deimas.NAMES.size():
				game.spell_pick = choice
				get_viewport().set_input_as_handled()
				return
	if game == null or game.ph != "clash" or game.clash == null or game.clash.done or game.paused:
		return
	var pos := Vector2(-1, -1)
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not touch:
		pos = event.position
	if pos.x < 0:
		return
	var C: Dictionary = game.clash
	var blue: int = C.n[0] if C.ia == 0 else C.n[1]
	var red: int = C.n[1] if C.ia == 0 else C.n[0]
	var tug: float = clampf(float(blue - red) / float(blue + red + 6), -1, 1)
	var split: float = .5 + tug * .3
	var u: float = pos.x / maxf(1.0, get_viewport().get_visible_rect().size.x)
	var mine_blue: bool = game.me() == 0
	if (u < split) == mine_blue:
		game.clash_taps += 1

func tick() -> void:
	var playing: bool = game.ph in ["intro", "fight", "end", "clash"] and game.loading == null
	# a cutscene fades the buttons out (and back in) instead of snapping them off
	var cine_ph: bool = game.ph in ["boss_in", "voyage", "rise"] and game.loading == null
	var uncovered: bool = not game.paused and not pause.visible
	var intro: float = smoothstep(0, .2, game.pT) if game.ph == "intro" else 1.0
	var show_a: float = (1.0 - game.cine) * intro
	pause_btn.visible = (playing or cine_ph) and uncovered and show_a > .02
	pause_btn.modulate.a = show_a
	# MAXIMUM: charged, it pulses; recharging, it is greyed with the seconds left
	max_btn.visible = game.max_target() and uncovered and show_a > .02
	if max_btn.visible:
		var charged: bool = game.max_cd <= 0.0
		max_btn.disabled = not charged
		# Deimas's powers open at the same place: the button steps down under them
		var my = game.F[game.me()]
		var low: bool = my.id == Deimas.ID and my.sigil.menu > 0
		max_btn.position.y = move_toward(max_btn.position.y, Deimas.TOP + 92.0 if low else 100.0, get_process_delta_time() * 500.0)
		max_btn.text = Lang.t("maximum") if charged else Lang.t("max_cd", {n=int(ceil(game.max_cd))})
		max_btn.modulate.a = show_a * ((.85 + .15 * sin(game.now * 6.0)) if charged else .7)
	var can_board: bool = game.avail.get("board", false) if (game.mp_playing and Net.is_client()) else game.sea.can_board()
	board_btn.visible = can_board and uncovered and show_a > .02
	if board_btn.visible:
		board_btn.text = Lang.t("board_btn", {n=int(ceil(game.sea.board_left()))})
		board_btn.modulate.a = show_a * (.88 + .12 * sin(game.now * 7.0))
	# cutscenes fade the pad out and back in (game.pad_hidden); the fighter an ultra is thrown at keeps it
	pad.visible = touch and (playing or cine_ph) and uncovered and game.pad_a > .02 and game.ph != "clash"   # a clash takes taps anywhere
	pad.modulate.a = game.pad_a * intro
	var rv: bool = game.ph == "revive" and game.pT > .3 and not game.paused
	if rv and not rev_box.visible:
		rev_yes.text = Lang.t("revive_yes", {b=Lang.bunty(D.REVIVE_PRICE)})
		rev_no.text = Lang.t("revive_no")
		rev_ad.text = Lang.t("revive_ad")
	rev_box.visible = rv and Ads.showing == ""
	if rv:
		rev_yes.visible = game.can_pay_revive()
		rev_ad.visible = Ads.has_video()
		rev_box.position.x = D.W / 2 - maxf(460.0, rev_box.size.x) / 2
	if rv: rev_box.modulate.a = smoothstep(.3, .46, game.pT)
	if pad.visible:
		pad.queue_redraw()
	upd_ui.tick(playing or cine_ph)
	_make_room(get_process_delta_time())

# ---------------------------------------------------------------- multiplayer
func _build_mp() -> void:
	mp = _overlay()
	mp.visible = false
	var v = _card(mp, 860)
	mp_box = VBoxContainer.new()
	mp_box.add_theme_constant_override("separation", 8)
	mp_box.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(mp_box)

func show_mp() -> void:
	_mp_rebuild()
	_fade_to(mp)

func show_mp_lost() -> void:
	mp_view = "menu"
	Net.err = "lost"
	show_mp()

func _row(parent: Control, sep := 10) -> HBoxContainer:
	var h = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h

func _txt(parent: Control, txt: String, size := 14, col := Color("#f3d9c4")) -> Label:
	var l = _label(parent, "", size, col)
	# A freshly rebuilt hidden label has zero width. Measure at its final width
	# before wrapping, or the center container can grow to thousands of pixels.
	l.custom_minimum_size = Vector2(780, 0)
	l.size.x = 780
	l.text = txt
	return l

func _btn(parent: Control, key: String, cb: Callable, big := false) -> Button:
	var b = _button(parent, "", cb, big)
	b.text = Lang.t(key)
	return b

## Rebuilds the multiplayer card from Net's state: menu, open room, room list, connecting, lobby.
func _mp_rebuild() -> void:
	if mp_box == null:
		return
	for c in mp_box.get_children():
		mp_box.remove_child(c)
		c.queue_free()
	var t = _title(mp_box, "")
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.text = Lang.t("mp_title")
	if Net.connected:
		_mp_lobby()
	elif Net.is_host():
		_mp_hosting()
	elif Net.is_client():
		_txt(mp_box, Lang.t("mp_connecting", {ip=Net.target_ip, port=Net.port}))
		_btn(_row(mp_box), "mp_cancel", func(): Net.leave())
	elif mp_view == "join":
		_mp_join()
	else:
		_mp_menu()

func _mp_menu() -> void:
	match Net.err:
		"port": _txt(mp_box, Lang.t("mp_err_port"), 14, Color("#ff9b8f"))
		"connect": _txt(mp_box, Lang.t("mp_err_connect", {ip=Net.target_ip}), 14, Color("#ff9b8f"))
		"lost": _txt(mp_box, Lang.t("mp_err_lost"), 14, Color("#ff9b8f"))
	_txt(mp_box, Lang.t("mp_intro"), 13, Color("#c9a9c9"))
	var r = _row(mp_box, 14)
	var create = func():
		Net.host()
		_mp_rebuild()
	var join = func():
		mp_view = "join"
		Net.browse()
	_btn(r, "mp_create", create, true)
	_btn(r, "mp_join", join, true)
	_mp_profile()
	_btn(_row(mp_box), "back", func():
		Net.leave()
		show_menu())

## Profile: the nickname the other player sees in the lobby and over my HUD bar.
func _mp_profile() -> void:
	_txt(mp_box, Lang.t("mp_profile"), 15, Color("#ffcf6b"))
	var r = _row(mp_box)
	var nl = _label(r, "", 14, Color("#c9a9c9"))
	nl.text = Lang.t("mp_nick")
	nl.custom_minimum_size = Vector2(120, 0)
	var le = LineEdit.new()
	le.custom_minimum_size = Vector2(280, 40)
	le.max_length = 16
	le.placeholder_text = Lang.t("mp_nick_hint")
	le.text = Net.my_nick()
	r.add_child(le)
	var note = _txt(mp_box, "", 12, Color("#8ffff0"))
	var save = func(_x = null):
		var n: String = le.text.strip_edges().left(16)
		Save.set_value("nick", n)
		le.text = n
		note.text = Lang.t("mp_nick_saved", {n=n if n != "" else "—"})
		Sfx.play("up")
		Haptics.play("select")
		le.release_focus()
	le.text_submitted.connect(save)
	_btn(r, "mp_nick_save", save)

func _mp_hosting() -> void:
	var ips = Net.local_ips()
	var ip_s = ", ".join(PackedStringArray(ips)) if ips.size() > 0 else "—"
	_txt(mp_box, Lang.t("mp_hosting", {port=Net.port, ip=ip_s}), 16, Color("#8ffff0"))
	if Net.port != Net.PORT:
		_txt(mp_box, Lang.t("mp_port_fallback", {port=Net.port}), 12, Color("#ffcf6b"))
	_txt(mp_box, Lang.t("mp_wait_guest"), 14)
	_btn(_row(mp_box), "mp_cancel", func(): Net.leave())

func _mp_join() -> void:
	_txt(mp_box, Lang.t("mp_rooms"), 14, Color("#c9a9c9"))
	if Net.rooms.is_empty():
		_txt(mp_box, Lang.t("mp_searching"), 13, Color("#8f7a99"))
	for ip in Net.rooms:
		var port: int = Net.rooms[ip].port
		var b = _button(_row(mp_box), "", func(): Net.join(ip, port))
		b.text = Lang.t("mp_room", {ip=ip, port=port})
	var r = _row(mp_box)
	var le = LineEdit.new()
	le.custom_minimum_size = Vector2(360, 40)
	le.placeholder_text = Lang.t("mp_ip_hint")
	le.text = mp_ip
	le.text_changed.connect(func(x): mp_ip = x)
	le.text_submitted.connect(func(x):
		if x.strip_edges() != "":
			Net.join(x))
	r.add_child(le)
	_btn(r, "mp_connect", func():
		if mp_ip.strip_edges() != "": Net.join(mp_ip))
	_btn(_row(mp_box), "back", func():
		mp_view = "menu"
		Net.leave())

## The AI of the match (always the host's) and how the picture travels: adaptive (deltas, compressed on the fly)
## or original (whole snapshots). Either player switches it; player 2's choice is sent on connect.
func _mp_link() -> void:
	var r = _row(mp_box, 6)   # one row for both settings: the lobby has to fit a phone's height
	var chooses: bool = Net.is_host() and Net.stage != "play"
	if chooses:
		# the host chooses the computer's side: the Bot (easy, medium) or the AI
		var ll = _label(r, "", 14, Color("#c9a9c9"))
		ll.text = Lang.t("mp_level")
		ll.custom_minimum_size = Vector2(50, 0)
		for lv in game.MP_LEVELS:
			var lb = Button.new()
			lb.toggle_mode = true
			lb.button_pressed = game.brain_level() == lv
			lb.custom_minimum_size = Vector2(66, 36)
			lb.add_theme_font_size_override("font_size", 13)
			lb.text = Lang.t("foe_ai") if lv == "ai" else Lang.t("foe_bot") + " · " + Lang.t(lv)
			lb.pressed.connect(func():
				Sfx.play("up")
				Haptics.play("select")
				game.set_mp_level(lv))
			r.add_child(lb)
	elif not Net.host_ai.is_empty():
		var lvl: String = Net.host_ai.lvl
		_txt(mp_box, Lang.t("mp_host_ai", {a=(Lang.t("foe_ai") if lvl == "ai" else Lang.t("foe_bot") + " · " + Lang.t("easy" if lvl == "easy" else "medium")),
			n=_group(int(Net.host_ai.fights))}), 12, Color("#ffd9a8"))
	var l = _label(r, "", 14, Color("#c9a9c9"))
	l.text = Lang.t("net_link")
	l.custom_minimum_size = Vector2(70, 0)
	for m in Net.LINK_MODES:
		var b = Button.new()
		b.toggle_mode = true
		b.button_pressed = Net.link_mode == m
		b.custom_minimum_size = Vector2(110 if chooses else 200, 36)
		if chooses: b.add_theme_font_size_override("font_size", 13)
		b.text = Lang.t("net_link_" + m)
		b.pressed.connect(func():
			Sfx.play("up")
			Haptics.play("select")
			Net.set_link(m))
		r.add_child(b)
	if not (chooses and Net.mode == "coop"):   # the mode has its own line there
		_txt(mp_box, Lang.t("net_link_note_" + Net.link_mode), 11, Color("#8f7a99"))
	if Net.enc.sent_bytes > 0 or Net.dec.got > 0:
		_txt(mp_box, Lang.t("net_link_last", {s=Net.link_line()}), 11, Color("#9fe8ff"))

func _pname(id: int) -> String:
	return Lang.t("n_" + D.CHARS[id].key) if id >= 0 else "…"

func _mp_lobby() -> void:
	var me: int = Net.me()
	var other: int = 1 - me
	if Net.result != "":
		_txt(mp_box, Net.result, 20, Color("#ffcf6b"))
	if Net.sync_note != "":
		_txt(mp_box, Net.sync_note, 12, Color("#9fe8ff"))
	if Net.bot_note != "":
		_txt(mp_box, Net.bot_note, 12, Color("#b6ffb0"))
	_mp_link()
	var nk = func(i: int) -> String: return Net.nicks[i] if Net.nicks[i] != "" else Lang.t("mp_player", {n=i + 1, f=""}).trim_suffix(": ").strip_edges()
	_txt(mp_box, Lang.t("mp_you_are", {n=me + 1}) + "   ·   " + Lang.t("mp_vs", {a=nk.call(0), b=nk.call(1)}), 14, Color("#ffe9a8"))
	var coop: bool = Net.mode == "coop"
	if Net.stage == "pick":
		var mr = _row(mp_box, 6)
		var ml = _label(mr, "", 14, Color("#c9a9c9"))
		ml.text = Lang.t("mp_mode")
		ml.custom_minimum_size = Vector2(90, 0)
		for m in ["duel", "coop"]:
			var mb = Button.new()
			mb.toggle_mode = true
			mb.button_pressed = Net.mode == m
			mb.custom_minimum_size = Vector2(200, 40)
			mb.text = Lang.t("mp_" + m)
			mb.pressed.connect(func():
				Sfx.play("up")
				Haptics.play("select")
				Net.set_mode(m))
			mr.add_child(mb)
		if coop:
			_txt(mp_box, Lang.t("mp_coop_rule"), 12, Color("#8f7a99"))
		_txt(mp_box, Lang.t("mp_pick"), 16)
		for side in 2:
			var r = _row(mp_box, 6)
			var ids: Array = D.roster(side)
			var bw: float = min(112.0, floor((820.0 - 6.0 * (ids.size() - 1)) / ids.size()))
			for id in ids:
				_mp_fighter_button(r, id, Net.picks[me] == id, bw)
		var st = Lang.t("mp_you", {n=_pname(Net.picks[me])}) + "   ·   " + Lang.t("mp_player", {n=other + 1, f=_pname(Net.picks[other])})
		_txt(mp_box, st, 14, Color("#8ffff0"))
		if Net.picks[me] >= 0 and Net.picks[other] < 0:
			_txt(mp_box, Lang.t("mp_wait_pick", {n=other + 1}), 14, Color("#ffcf6b"))
	elif Net.stage == "vote" and coop:
		_txt(mp_box, Lang.t("mp_fighters", {a=_pname(Net.picks[0]), b=_pname(Net.picks[1])}), 14, Color("#8ffff0"))
		_txt(mp_box, Lang.t("mp_pick_boss"), 16)
		var r = _row(mp_box, 6)
		var bw: float = min(120.0, floor((860.0 - 6.0 * (D.BOSS_IDS.size() - 1)) / D.BOSS_IDS.size()))
		for id in D.BOSS_IDS:
			var v := str(id)
			var b = Button.new()
			b.toggle_mode = true
			b.button_pressed = Net.votes[me] == v
			b.custom_minimum_size = Vector2(bw, 96)
			b.add_theme_stylebox_override("normal", _sb(Color("#23122c"), Color("#6b3a73"), 12))
			b.add_theme_stylebox_override("pressed", _sb(Color("#ff7b2240"), Color("#ffcf6b"), 12, 3))
			b.pressed.connect(func():
				Sfx.play("up")
				Haptics.play("select")
				Net.vote(v))
			r.add_child(b)
			var bx = VBoxContainer.new()
			bx.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			bx.add_theme_constant_override("separation", 0)
			b.add_child(bx)
			var pic = Control.new()
			pic.custom_minimum_size = Vector2(bw, 70)
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pic.draw.connect(_draw_portrait.bind(pic, 1, id))
			bx.add_child(pic)
			var nl = _label(bx, "", 12, Color("#ffcf6b"))
			nl.text = Lang.t("n_" + D.char_of(id).key) + (" ★" if Net.votes[other] == v else "")
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bn = func(v: String) -> String: return Lang.t("n_" + D.char_of(int(v)).key) if v != "" else "…"
		_txt(mp_box, Lang.t("mp_boss_votes", {a=bn.call(Net.votes[me]), n=other + 1, b=bn.call(Net.votes[other])}), 14, Color("#8ffff0"))
		_txt(mp_box, Lang.t("mp_vote_rule"), 12, Color("#8f7a99"))
		if Net.votes[me] != "" and Net.votes[other] == "":
			_txt(mp_box, Lang.t("mp_wait_vote", {n=other + 1}), 14, Color("#ffcf6b"))
	elif Net.stage == "vote":
		_txt(mp_box, Lang.t("mp_fighters", {a=_pname(Net.picks[0]), b=_pname(Net.picks[1])}), 14, Color("#8ffff0"))
		_txt(mp_box, Lang.t("mp_vote"), 16)
		var r = _row(mp_box, 6)
		for m in Maps.ids():
			var b = Button.new()
			b.toggle_mode = true
			b.button_pressed = Net.votes[me] == m
			b.custom_minimum_size = Vector2(80, 44)
			b.add_theme_font_size_override("font_size", 13)
			b.text = Lang.t("map_" + m)
			b.disabled = not Net.can_vote(m)
			if b.disabled: b.tooltip_text = Lang.t("net_needs_update")
			if Net.votes[other] == m:
				b.text += " ★"
			b.pressed.connect(func():
				Sfx.play("up")
				Haptics.play("select")
				Net.vote(m))
			r.add_child(b)
			_arena_button(b)
		var mv = Lang.t("map_" + Net.votes[me]) if Net.votes[me] != "" else "…"
		var ov = Lang.t("map_" + Net.votes[other]) if Net.votes[other] != "" else "…"
		_txt(mp_box, Lang.t("mp_votes", {a=mv, n=other + 1, b=ov}), 14, Color("#8ffff0"))
		_txt(mp_box, Lang.t("mp_vote_rule"), 12, Color("#8f7a99"))
		if Net.votes[me] != "" and Net.votes[other] == "":
			_txt(mp_box, Lang.t("mp_wait_vote", {n=other + 1}), 14, Color("#ffcf6b"))
	else:
		_txt(mp_box, Lang.t("mp_starting"), 16, Color("#ffcf6b"))
	_btn(_row(mp_box), "mp_leave", func():
		Net.leave()
		mp_view = "menu"
		show_menu())

func _mp_fighter_button(parent: Control, id: int, on: bool, bw := 112.0) -> void:
	var b = Button.new()
	b.toggle_mode = true
	b.button_pressed = on
	b.disabled = not game.owns(id) or not Net.can_pick(id)
	b.custom_minimum_size = Vector2(bw, 96)
	b.add_theme_stylebox_override("normal", _sb(Color("#23122c"), Color("#6b3a73"), 12))
	b.add_theme_stylebox_override("pressed", _sb(Color("#ff7b2240"), Color("#ffcf6b"), 12, 3))
	b.pressed.connect(func():
		Sfx.play("up")
		Haptics.play("select")
		Net.pick(id))
	parent.add_child(b)
	var v = VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 0)
	b.add_child(v)
	var pic = Control.new()
	pic.custom_minimum_size = Vector2(bw, 70)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.draw.connect(_draw_portrait.bind(pic, D.CHARS[id].side, id))
	v.add_child(pic)
	var n = _label(v, "", 13, Color("#ffcf6b"))
	n.text = _pname(id)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE

## 1605000 -> "1 605 000"
static func _group(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out
