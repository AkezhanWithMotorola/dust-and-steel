extends Node
## The update notification and the small "downloading" plate (see scripts/updater.gd).
## In the menus a card announces a new version with its changelog (Added / Fixed / Coming next) and a Download
## button; once the file is downloaded and verified it offers Install. During a fight only a small plate at the
## top shows what the update is doing; the card waits until the fight is over.

var ui            # scripts/ui.gd
var card: Control
var box: VBoxContainer
var title_l: Label
var sub_l: Label
var notes: VBoxContainer
var main_b: Button
var later_b: Button
var chip: Button
var shown := ""          # which card is up: "", "new", "ready", "failed"
var ready_put_off := ""  # version whose install the player put off
var conflict_seen := ""   # version whose "signed with another key" card was closed
var fail_seen := false

func setup(u) -> void:
	ui = u
	card = ui._overlay()
	var dim := ColorRect.new()
	dim.color = Color(.04, .02, .07, .7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(dim)
	box = ui._card(card, 560)
	title_l = ui._label(box, "", 24, Color("#ffb25c"))
	sub_l = ui._label(box, "", 13)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 230)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	notes = VBoxContainer.new()
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.add_theme_constant_override("separation", 2)
	sc.add_child(notes)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	main_b = ui._button(row, "", _on_main, true)
	later_b = ui._button(row, "", _on_later)
	chip = Button.new()
	chip.focus_mode = Control.FOCUS_NONE
	chip.add_theme_font_size_override("font_size", 12)
	var s: StyleBoxFlat = ui._sb(Color(.13, .06, .17, .88), Color("#2fd1b8"), 10, 1)
	s.content_margin_top = 3; s.content_margin_bottom = 3
	for k in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		chip.add_theme_stylebox_override(k, s)
	chip.add_theme_color_override("font_color", Color("#bff8ee"))
	chip.add_theme_color_override("font_hover_color", Color.WHITE)
	chip.add_theme_color_override("font_pressed_color", Color.WHITE)
	chip.visible = false
	chip.pressed.connect(_on_chip)
	ui.root.add_child(chip)
	Updater.changed.connect(func(): if shown != "": _fill(shown))

func _v() -> String:
	return Updater.info.get("version", "")

## Every frame (from ui.tick): what to show.
func tick(playing: bool) -> void:
	var st: String = Updater.state
	var v := _v()
	var in_menu: bool = not playing and (ui.menu.visible or ui.sel.visible or ui.bossm.visible or ui.mp.visible)
	# the card, only between fights
	var want := ""
	if in_menu:
		if st == "available" and Updater.dismissed != v: want = "new"
		elif st == "ready" and ready_put_off != v: want = "ready"
		elif st == "failed" and Updater.error == "integrity" and not fail_seen: want = "failed"
		elif st == "conflict" and conflict_seen != v: want = "conflict"
	if want != shown:
		shown = want
		if want != "": _fill(want)
		card.visible = want != ""
	# the plate
	var txt := ""
	var p := int(round(Updater.progress() * 100.0))
	match st:
		"downloading": txt = Lang.t("upd_chip_dl", {v=v, p=p})
		"verifying": txt = Lang.t("upd_chip_verify")
		"ready":
			if playing: txt = Lang.t("upd_chip_ready_fight", {v=v})
			elif shown == "": txt = Lang.t("upd_chip_ready", {v=v})
		"available":
			if playing and Updater.dismissed != v: txt = Lang.t("upd_chip_new", {v=v})
	chip.visible = txt != "" and not ui.pause.visible
	if chip.visible:
		chip.text = txt
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE if playing else Control.MOUSE_FILTER_STOP
		chip.reset_size()
		chip.position = Vector2(480.0 - chip.size.x / 2.0, 104.0 if playing else 8.0)

func _section(key: String, items: Array, col: Color) -> void:
	if items.is_empty():
		return
	var h: Label = ui._label(notes, "", 15, col)
	h.text = Lang.t(key)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for it in items.slice(0, 8):
		var l: Label = ui._label(notes, "", 13, Color("#f3d9c4"))
		l.text = "•  " + str(it)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

func _fill(kind: String) -> void:
	var v := _v()
	for c in notes.get_children(): c.queue_free()
	var N: Dictionary = Updater.info.get("notes", {})
	match kind:
		"new":
			title_l.text = Lang.t("upd_new", {v=v})
			sub_l.text = Lang.t("upd_have", {v=Net.GAME_VER})
			main_b.text = Lang.t("upd_download") if Updater.can_download_here() else Lang.t("upd_page")
		"ready":
			title_l.text = Lang.t("upd_ready", {v=v})
			sub_l.text = Lang.t("upd_verified")
			main_b.text = Lang.t("upd_install")
		"failed":
			title_l.text = Lang.t("upd_bad")
			sub_l.text = Lang.t("upd_bad_sub")
			main_b.text = Lang.t("upd_retry")
		"conflict":
			title_l.text = Lang.t("upd_conflict", {v=v})
			sub_l.text = Lang.t("upd_conflict_sub")
			main_b.text = Lang.t("upd_conflict_ok") if Updater.backup_files >= 0 else Lang.t("upd_conflict_copy")
			for line in conflict_steps():
				var l: Label = ui._label(notes, "", 14, Color("#f3d9c4"))
				l.text = line
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			later_b.text = Lang.t("upd_later")
			return
	later_b.text = Lang.t("upd_later")
	_section("upd_added", N.get("added", []), Color("#7dff8a"))
	_section("upd_fixed", N.get("fixed", []), Color("#8fd8ff"))
	_section("upd_next", N.get("next", []), Color("#ffcf6b"))

## What to do when the update is signed with another key (shown on the card).
func conflict_steps() -> Array:
	var out := []
	if Updater.backup_files >= 0:
		out.append(Lang.t("upd_conflict_saved", {n=Updater.backup_files}))
	else:
		out.append(Lang.t("upd_conflict_nosave"))
	if Updater.apk_copy != "":
		out.append(Lang.t("upd_conflict_file", {f=Updater.apk_copy.get_file()}))
	out.append(Lang.t("upd_conflict_how"))
	return out

func _on_main() -> void:
	match shown:
		"conflict":
			if Updater.backup_files < 0:
				Updater.prepare_reinstall()
				shown = "x"
				return
			conflict_seen = _v()
		"new":
			Updater.download()
			Updater.dismissed = _v()   # the card goes; the plate shows the download
		"ready":
			Updater.install()
			ready_put_off = _v()
		"failed":
			fail_seen = true
			Updater.state = "available"
			Updater.download()
	shown = "x"   # re-evaluated next frame

func _on_later() -> void:
	match shown:
		"conflict": conflict_seen = _v()
		"new": Updater.later()
		"ready": ready_put_off = _v()
		"failed": fail_seen = true
	shown = "x"

func _on_chip() -> void:
	if Updater.state == "ready":
		Updater.install()
