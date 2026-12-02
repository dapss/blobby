# The window: builds the UI in code (like Fishy), passes clicks to Game and
# shows what Game reports. Holds no game state of its own.
extends Control

const PetView = preload("res://scripts/world/pet_view.gd")

const C_BG := Color("140f1a")
const C_PANEL := Color("1d1626")
const C_BUTTON := Color("2a2036")
const C_HOVER := Color("3a2c4a")
const C_PRESS := Color("4a3860")
const C_TEXT := Color("f4e9f0")
const C_DIM := Color("9c8aa8")
const C_ACCENT := Color("f28fb0")
const STAT_COLORS := {"hunger": Color("f5b971"), "mood": Color("f28fb0"), "energy": Color("8fd6b4")}
const C_LOW := Color("ff6b6b")
const BAR_CELLS := 10

var mono: SystemFont
var ui_font: SystemFont
var view
var name_button: Button
var name_edit: LineEdit
var info_label: Label
var pin_button: Button
var stat_labels := {}
var note_label: Label
var buttons := {}
var _note_left := 0.0


func _ready() -> void:
	mono = SystemFont.new()
	mono.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Lucida Console", "Courier New", "monospace"])
	ui_font = SystemFont.new()
	ui_font.font_names = PackedStringArray(["Segoe UI", "Inter", "Arial", "sans-serif"])
	theme = _build_theme()
	_build_ui()
	_restore_window()
	Game.said.connect(view.say)
	Game.acted.connect(view.react)
	Game.grew.connect(func(_f): view.grew())
	Game.note.connect(_show_note)
	Game.changed.connect(_refresh)
	Game.start()


func _process(dt: float) -> void:
	if _note_left > 0.0:
		_note_left -= dt
		note_label.modulate.a = clampf(_note_left, 0.0, 1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_remember_window()


# --- UI -----------------------------------------------------------------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)

	# Top: name (click to rename), age and form, pin.
	var top := HBoxContainer.new()
	vb.add_child(top)
	name_button = Button.new()
	name_button.theme_type_variation = "NameButton"
	name_button.tooltip_text = "Click to rename"
	name_button.pressed.connect(_start_rename)
	top.add_child(name_button)
	name_edit = LineEdit.new()
	name_edit.max_length = 16
	name_edit.custom_minimum_size.x = 160
	name_edit.visible = false
	name_edit.text_submitted.connect(_finish_rename)
	name_edit.focus_exited.connect(func(): if name_edit.visible: _finish_rename(name_edit.text))
	top.add_child(name_edit)
	info_label = Label.new()
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_label.add_theme_color_override("font_color", C_DIM)
	top.add_child(info_label)
	pin_button = Button.new()
	pin_button.text = "pin"
	pin_button.toggle_mode = true
	pin_button.tooltip_text = "Keep the window on top"
	pin_button.toggled.connect(_set_on_top)
	top.add_child(pin_button)

	# Stats as ASCII bars.
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 18)
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(stats)
	for k in ["hunger", "mood", "energy"]:
		var l := Label.new()
		l.theme_type_variation = "Mono"
		stats.add_child(l)
		stat_labels[k] = l

	# The pet's world.
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(frame)
	view = PetView.new()
	view.setup(mono)
	view.pet_clicked.connect(Game.pat)
	frame.add_child(view)

	note_label = Label.new()
	note_label.add_theme_color_override("font_color", C_DIM)
	note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(note_label)

	# Actions.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	for a in [["feed", "Feed  [F]", Game.feed], ["play", "Play  [P]", Game.play],
			["pat", "Pat  [Space]", Game.pat], ["sleep", "Sleep  [S]", Game.toggle_sleep]]:
		var b := Button.new()
		b.text = a[1]
		b.theme_type_variation = "MonoButton"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(a[2])
		row.add_child(b)
		buttons[a[0]] = b


func _refresh() -> void:
	var pet: Pet = Game.pet
	var now := Clock.now()
	name_button.text = pet.name
	var f: Dictionary = Forms.FORMS[pet.form]
	var bits := ["day %d" % pet.age_days(now), f.title]
	if pet.stage() == 0:
		var left := maxf(Evolution.HATCH_AT - pet.age(now), 0.0)
		bits.append("hatching in %s" % Clock.fmt_span(left))
	elif pet.asleep:
		bits.append("asleep")
	info_label.text = "  ·  ".join(bits)
	for k in stat_labels:
		var v: float = pet.get(k)
		var n := int(roundf(v / 100.0 * BAR_CELLS))
		stat_labels[k].text = "%s [%s%s]" % [k, "#".repeat(n), "·".repeat(BAR_CELLS - n)]
		stat_labels[k].add_theme_color_override("font_color", C_LOW if v < 25.0 else STAT_COLORS[k])
		stat_labels[k].visible = pet.stage() > 0
	var egg := pet.stage() == 0
	buttons.feed.disabled = egg or pet.asleep
	buttons.play.disabled = egg or pet.asleep
	buttons.sleep.disabled = egg
	buttons.sleep.text = "Wake  [S]" if pet.asleep else "Sleep  [S]"


func _show_note(text: String) -> void:
	note_label.text = text
	_note_left = 8.0
	note_label.modulate.a = 1.0


func _start_rename() -> void:
	name_button.visible = false
	name_edit.visible = true
	name_edit.text = Game.pet.name
	name_edit.grab_focus()
	name_edit.select_all()


func _finish_rename(text: String) -> void:
	name_edit.visible = false
	name_button.visible = true
	Game.rename(text)


func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	match e.keycode:
		KEY_F: if not buttons.feed.disabled: Game.feed()
		KEY_P: if not buttons.play.disabled: Game.play()
		KEY_SPACE: Game.pat()
		KEY_S: if not buttons.sleep.disabled: Game.toggle_sleep()
		_:
			if OS.is_debug_build():
				_debug_key(e.keycode)
			return
	accept_event()


# Debug builds only: F5 = away 1 hour, F6 = away 8 hours, F7 = one day older.
func _debug_key(k: Key) -> void:
	match k:
		KEY_F5: Game.debug_away(3600.0)
		KEY_F6: Game.debug_away(8 * 3600.0)
		KEY_F7: Game.debug_age(86400.0)


# --- window ---------------------------------------------------------------------

func _set_on_top(on: bool) -> void:
	get_window().always_on_top = on
	Game.settings.values.on_top = on
	Game.settings.save_file()


func _restore_window() -> void:
	var w := get_window()
	var s: Dictionary = Game.settings.values
	w.min_size = Vector2i(380, 320)
	w.size = Vector2i(maxi(s.win_w, 380), maxi(s.win_h, 320))
	if s.win_x >= 0 and s.win_y >= 0:
		var pos := Vector2i(s.win_x, s.win_y)
		# Only restore a position that is still on some screen.
		for i in DisplayServer.get_screen_count():
			if Rect2i(DisplayServer.screen_get_position(i), DisplayServer.screen_get_size(i)).has_point(pos + Vector2i(40, 20)):
				w.position = pos
				break
	pin_button.set_pressed_no_signal(s.on_top)
	w.always_on_top = s.on_top


func _remember_window() -> void:
	var w := get_window()
	var s: Dictionary = Game.settings.values
	s.win_x = w.position.x
	s.win_y = w.position.y
	s.win_w = w.size.x
	s.win_h = w.size.y
	Game.settings.save_file()


# --- theme ------------------------------------------------------------------------

func _build_theme() -> Theme:
	var th := Theme.new()
	th.default_font = ui_font
	th.default_font_size = 15
	th.set_type_variation("Mono", "Label")
	th.set_font("font", "Mono", mono)
	th.set_type_variation("MonoButton", "Button")
	th.set_font("font", "MonoButton", mono)
	th.set_type_variation("NameButton", "Button")
	th.set_font("font", "NameButton", mono)
	th.set_font_size("font_size", "NameButton", 18)
	th.set_color("font_color", "NameButton", C_ACCENT)
	th.set_stylebox("normal", "NameButton", StyleBoxEmpty.new())
	th.set_stylebox("hover", "NameButton", _flat(C_PANEL, 6))
	th.set_stylebox("pressed", "NameButton", _flat(C_PANEL, 6))
	th.set_stylebox("focus", "NameButton", StyleBoxEmpty.new())

	var normal := _flat(C_BUTTON, 8)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	for type in ["Button"]:
		th.set_stylebox("normal", type, normal)
		th.set_stylebox("hover", type, _restyle(normal, C_HOVER))
		th.set_stylebox("pressed", type, _restyle(normal, C_PRESS))
		th.set_stylebox("hover_pressed", type, _restyle(normal, C_PRESS))
		th.set_stylebox("disabled", type, _restyle(normal, C_PANEL))
		th.set_stylebox("focus", type, StyleBoxEmpty.new())
		th.set_color("font_color", type, C_TEXT)
		th.set_color("font_hover_color", type, Color.WHITE)
		th.set_color("font_pressed_color", type, Color.WHITE)
		th.set_color("font_hover_pressed_color", type, Color.WHITE)
		th.set_color("font_disabled_color", type, C_DIM * Color(1, 1, 1, 0.6))
	th.set_color("font_color", "Label", C_TEXT)

	var edit := _flat(C_PANEL, 6)
	edit.border_color = C_HOVER
	edit.set_border_width_all(1)
	edit.content_margin_left = 8
	th.set_stylebox("normal", "LineEdit", edit)
	th.set_stylebox("focus", "LineEdit", edit)
	th.set_font("font", "LineEdit", mono)

	var panel := _flat(C_PANEL, 10)
	panel.border_color = Color("2e2440")
	panel.set_border_width_all(1)
	panel.set_content_margin_all(3)
	th.set_stylebox("panel", "PanelContainer", panel)
	th.set_stylebox("panel", "TooltipPanel", _flat(C_PANEL, 6))
	return th


func _flat(c: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(radius)
	return sb


func _restyle(base: StyleBoxFlat, c: Color) -> StyleBoxFlat:
	var sb := base.duplicate() as StyleBoxFlat
	sb.bg_color = c
	return sb
