# The whole window as one monospace character grid, like a terminal app:
#
#   ╭─ blobby ───────────────────── day 2 · baby blob · happy ─╮
#   │  hunger ━━━─────    mood ━━━━━━──    energy ━━━━━───    │
#   │                 (the pet's world: PetView)               │
#   │              you were away 3h. blobby slept once.        │
#   ╰─ [F]eed  [P]lay  p[A]t  [S]leep  [D]ex ───── [T]op 14:05 ─╯
#
# One font, one grid, a few colors. Clickable words light up on hover.
# [D]ex swaps the pet's world for the Blobdex page, drawn on the same grid.
extends Control

const PetView = preload("res://scripts/world/pet_view.gd")

const FONT_SIZE := 17
const PAD := 8.0                 # pixels around the grid
const MIN_COLS := 58             # the footer fits without dropping [T]op
const MIN_ROWS := 15

const C_BG := Color("120e18")
const C_FRAME := Color("4a3b5c")
const C_TEXT := Color("e9dfe6")
const C_DIM := Color("8a7898")
const C_FAINT := Color("4a3f56")
const C_ACCENT := Color("f28fb0")
const C_LOW := Color("ff6b6b")
const C_HOVER_BG := Color("2a2136")

const STATS := [["hunger", "hunger"], ["mood", "mood"], ["energy", "energy"]]
const STAGE_NAMES := ["egg", "baby", "young", "grown up"]
const DEX_LIST_W := 13           # "▸ cuddle blob"
const C_EGG := Color("f4e3c1")
const C_BLUSH := Color("ff5d73")

# Shown on the note line while hovering a footer item.
const HINTS := {
	"top": "keep this window on top of other windows · %s",
	"dex": "the blobdex: every form you've found, and how",
	"copy": "copy your pet as text, to paste anywhere",
}

signal action(id: String)        # feed / play / pat / sleep / top / dex / copy
signal rename_done(text: String)

var font: SystemFont
var cell := Vector2(10, 20)
var ascent := 15.0
var cols := MIN_COLS
var rows := MIN_ROWS
var origin := Vector2.ZERO       # pixel position of cell (0, 0)

var view                         # PetView, placed on the grid's inner area
var on_top := false
var editing := false
var edit_text := ""
var page := "pet"                # "pet" or "dex"
var dex_sel := 0                 # selected row on the dex page

var _hits: Array = []            # [{"id", "rect": Rect2i in cells}], rebuilt each draw
var _hover := ""
var _flash := {}                 # id -> seconds left of the "pressed" highlight
var _note := ""
var _note_left := 0.0
var _time := 0.0


func _ready() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Lucida Console", "Courier New", "monospace"])
	# Measure a run: one glyph can round differently from how a line advances.
	var run := font.get_string_size("M".repeat(20), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	cell = Vector2(run.x / 20.0, font.get_height(FONT_SIZE))
	ascent = font.get_ascent(FONT_SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	view = PetView.new()
	view.setup(font, FONT_SIZE, cell, ascent)
	add_child(view)
	resized.connect(_layout)
	_layout()


# The smallest window that still fits the grid.
func min_window() -> Vector2i:
	return Vector2i(ceili(MIN_COLS * cell.x + PAD * 2.0), ceili(MIN_ROWS * cell.y + PAD * 2.0))


func show_note(text: String) -> void:
	_note = text
	_note_left = 7.0


func start_edit(current: String) -> void:
	editing = true
	edit_text = current


# Key input while renaming. Returns true when the key was used.
func edit_key(e: InputEventKey) -> bool:
	if not editing:
		return false
	match e.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			editing = false
			rename_done.emit(edit_text)
		KEY_ESCAPE:
			editing = false
		KEY_BACKSPACE:
			edit_text = edit_text.left(-1)
		_:
			var ch := char(e.unicode) if e.unicode >= 32 else ""
			if ch != "" and edit_text.length() < 16:
				edit_text += ch
	queue_redraw()
	return true


func flash(id: String) -> void:
	_flash[id] = 0.18


func toggle_dex() -> void:
	page = "pet" if page == "dex" else "dex"
	view.visible = page == "pet"
	if page == "dex":
		dex_sel = maxi(Forms.ids().find(Game.pet.form), 0)
	queue_redraw()


func dex_move(step: int) -> void:
	dex_sel = posmod(dex_sel + step, Forms.ids().size())
	queue_redraw()


func _layout() -> void:
	cols = maxi(int((size.x - PAD * 2.0) / cell.x), MIN_COLS)
	rows = maxi(int((size.y - PAD * 2.0) / cell.y), MIN_ROWS)
	origin = ((size - Vector2(cols, rows) * cell) / 2.0).floor()
	# The world: inside the frame, below the stats line, above the note line.
	view.position = origin + Vector2(1, 2) * cell
	view.size = Vector2(cols - 2, rows - 4) * cell
	queue_redraw()


func _process(dt: float) -> void:
	_time += dt
	if _note_left > 0.0:
		_note_left -= dt
	for k in _flash.keys():
		_flash[k] -= dt
		if _flash[k] <= 0.0:
			_flash.erase(k)
	queue_redraw()


# --- drawing ----------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	_hits.clear()
	if not Game.started:
		return
	var pet: Pet = Game.pet
	_draw_header(pet)
	if page == "dex":
		_draw_dex(pet)
	else:
		_draw_stats(pet)
	for r in range(1, rows - 1):
		_put(0, r, "│", C_FRAME)
		_put(cols - 1, r, "│", C_FRAME)
	_draw_note()
	_draw_footer(pet)


func _draw_header(pet: Pet) -> void:
	var now := Clock.now()
	var info := ""
	if pet.stage() == 0:
		info = "egg · hatching in %s" % Clock.fmt_span(maxf(Evolution.HATCH_AT - pet.age(now), 0.0))
	else:
		var f: Dictionary = Forms.FORMS[pet.form]
		info = "day %d · %s · %s" % [pet.age_days(now), f.title, _mood_word(pet)]
	var name_s := (edit_text + ("_" if fmod(_time, 1.0) < 0.5 else " ")) if editing else pet.name
	_put(0, 0, "╭─ ", C_FRAME)
	var name_rect := Rect2i(3, 0, name_s.length(), 1)
	if editing:
		_fill(name_rect, C_HOVER_BG)
	elif _hover == "name":
		_fill(name_rect.grow_individual(1, 0, 1, 0), C_HOVER_BG)
	_put(3, 0, name_s, C_ACCENT)
	_hit("name", name_rect)
	var right := cols - 3 - info.length()
	var x := 3 + name_s.length()
	_put(x, 0, " " + "─".repeat(maxi(right - x - 2, 1)) + " ", C_FRAME)
	_put(right, 0, info, C_DIM)
	_put(cols - 3, 0, " ─╮", C_FRAME)


func _draw_stats(pet: Pet) -> void:
	if pet.stage() == 0:
		var hint := "an egg. pat it and it hatches sooner."
		_put((cols - hint.length()) / 2, 1, hint, C_DIM)
		return
	var inner := cols - 4
	var labels := 0
	for s in STATS:
		labels += s[1].length() + 1
	var bar := clampi((inner - labels - 8) / 3, 4, 12)
	var used := labels + bar * 3 + 8
	var x := 2 + maxi((inner - used) / 2, 0)
	for s in STATS:
		var v: float = pet.get(s[0])
		var low := v < 25.0
		var n := int(roundf(v / 100.0 * bar))
		_put(x, 1, s[1], C_LOW if low else C_DIM)
		x += s[1].length() + 1
		_put(x, 1, "━".repeat(n), C_LOW if low else C_ACCENT)
		_put(x + n, 1, "─".repeat(bar - n), C_FAINT)
		x += bar + 4


func _draw_note() -> void:
	# Hovering a footer item explains it on the note line (and wins over a note).
	if HINTS.has(_hover):
		var hint: String = HINTS[_hover]
		if _hover == "top":
			hint = hint % ("on" if on_top else "off")
		_put((cols - hint.length()) / 2, rows - 2, hint, C_TEXT)
		return
	if _note_left <= 0.0 or _note == "":
		return
	var a := clampf(_note_left, 0.0, 1.0)
	var text := _note.left(cols - 6)
	_put((cols - text.length()) / 2, rows - 2, text, C_DIM * Color(1, 1, 1, a))


func _draw_footer(pet: Pet) -> void:
	var egg := pet.stage() == 0
	var items := [
		["feed", "[F]eed", not egg and not pet.asleep],
		["play", "[P]lay", not egg and not pet.asleep],
		["pat", "p[A]t", true],
		["sleep", "[W]ake" if pet.asleep else "[S]leep", not egg],
		["dex", "[D]ex", true],
	]
	if page == "dex":
		items = [["dex", "[D]ex", true], ["copy", "[C]opy card", true]]
	_put(0, rows - 1, "╰─ ", C_FRAME)
	var x := 3
	for it in items:
		x = _draw_item(x, it[0], it[1], it[2], it[0] == "dex" and page == "dex") + 2
	if page == "dex":
		_put(x - 1, rows - 1, " ↑↓ browse ", C_FAINT)
		x += 11 + 1
	# Right side: always-on-top toggle and the clock (its colon blinks).
	var t := Clock.at(Clock.now())
	var clock := "%02d%s%02d" % [t.hour, ":" if fmod(_time, 2.0) < 1.0 else " ", t.minute]
	var top_label := "[T]op"
	var right := cols - 3 - clock.length() - 2 - top_label.length()
	_put(x - 1, rows - 1, "─".repeat(maxi(right - x, 0)) + " ", C_FRAME)
	if right > x:
		_draw_item(right, "top", top_label, true, on_top)
		_put(right + top_label.length(), rows - 1, "  ", C_FRAME)
		_put(cols - 3 - clock.length(), rows - 1, clock, C_DIM)
	_put(cols - 3, rows - 1, " ─╯", C_FRAME)


# One clickable "[K]word" label. Returns the column after it.
func _draw_item(x: int, id: String, label: String, enabled: bool, lit: bool) -> int:
	var rect := Rect2i(x, rows - 1, label.length(), 1)
	if enabled:
		_hit(id, rect)
	var hot := enabled and (_hover == id or _flash.has(id))
	if hot:
		_fill(rect.grow_individual(1, 0, 1, 0), C_ACCENT if _flash.has(id) else C_HOVER_BG)
	var open := label.find("[")
	var close := label.find("]")
	for i in label.length():
		var ch := label[i]
		var c := C_TEXT
		if not enabled:
			c = C_FAINT
		elif _flash.has(id):
			c = C_BG
		elif i == open or i == close:
			c = C_DIM
		elif i > open and i < close:
			c = C_ACCENT
		elif lit:
			c = C_ACCENT
		_put(x + i, rows - 1, ch, c)
	return x + label.length()


func _mood_word(pet: Pet) -> String:
	return ShareCard.MOODS.get(pet.face(), "ok")


# --- blobdex page ---------------------------------------------------------------
#
#   │            blobdex · 5 of 10 found              │
#   │▸ egg           │                                │
#   │  baby blob     │          /\/\/\/\              │
#   │  spiky         │         <  ^  ^  >             │
#   │  ???           │          \  ww  /              │
#   │  ...           │           \/\/\/               │
#   │                │                                │
#   │                │        spiky · young           │
#   │                │  mostly played with as a baby  │
#
# Forms you haven't found show as ??? with a dotted silhouette and a hint.

func _draw_dex(pet: Pet) -> void:
	var ids := Forms.ids()
	var dex: Dictionary = Game.dex
	var title := "blobdex · %d of %d found" % [dex.size(), ids.size()]
	_put((cols - title.length()) / 2, 1, title, C_DIM)
	var top := 2
	var bottom := rows - 3                       # last row the page may use
	# The list on the left.
	for i in ids.size():
		var r := top + i
		if r > bottom:
			break
		var id: String = ids[i]
		var found := dex.has(id)
		var rect := Rect2i(1, r, DEX_LIST_W + 1, 1)
		_hit("dex:%d" % i, rect)
		if i == dex_sel or _hover == "dex:%d" % i:
			_fill(rect, C_HOVER_BG)
		if i == dex_sel:
			_put(1, r, "▸", C_ACCENT)
		var c := C_FAINT
		if id == pet.form:
			c = C_ACCENT
		elif found:
			c = C_TEXT
		_put(3, r, Forms.FORMS[id].title if found else "???", c)
	var div := DEX_LIST_W + 3
	for r in range(top, bottom + 1):
		_put(div, r, "│", C_FAINT)
	# The selected form on the right.
	var sel: String = ids[clampi(dex_sel, 0, ids.size() - 1)]
	var f: Dictionary = Forms.FORMS[sel]
	var got := dex.has(sel)
	var x0 := div + 2
	var w := cols - 2 - x0
	var art := Forms.render(sel, "idle" if sel == "egg" else "happy") if got else Forms.silhouette(sel)
	var lines: Array = []                        # [text, color]
	lines.append(["%s · %s" % [f.title if got else "???", STAGE_NAMES[f.stage]], C_TEXT if got else C_DIM])
	var about: String = f.how if got else (f.hint if f.hint != "" else "?")
	for l in _wrap(about, w):
		lines.append([l, C_DIM])
	if got:
		var e: Dictionary = dex[sel]
		lines.append(["first: %s, day %d" % [e.get("by", "?"), int(e.get("day", 1))], C_FAINT])
	var height := art.size() + 1 + lines.size()
	var y := top + maxi((bottom - top + 1 - height) / 2, 0)
	var art_c := C_FAINT
	if got:
		art_c = C_EGG if sel == "egg" else C_ACCENT
	var ax := x0 + maxi((w - art[0].length()) / 2, 0)
	for l in art:
		if y > bottom:
			return
		_put(ax, y, l.replace(Forms.BLUSH, " "), art_c)
		if got:
			var j := l.find(Forms.BLUSH)
			while j >= 0:
				_put(ax + j, y, Forms.BLUSH, C_BLUSH)
				j = l.find(Forms.BLUSH, j + 1)
		y += 1
	y += 1
	for l in lines:
		if y > bottom:
			return
		var s: String = l[0]
		_put(x0 + maxi((w - s.length()) / 2, 0), y, s, l[1])
		y += 1


func _wrap(s: String, width: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in s.split(" "):
		if line != "" and line.length() + 1 + word.length() > width:
			out.append(line)
			line = word
		else:
			line = word if line == "" else line + " " + word
	if line != "":
		out.append(line)
	return out


# --- grid helpers -------------------------------------------------------------

# One character per cell: some glyphs (box lines) are a hair wider than the
# grid, and a long run of them would drift off it.
func _put(col: int, row: int, s: String, color: Color) -> void:
	var p := origin + Vector2(col * cell.x, row * cell.y + ascent)
	for i in s.length():
		if s[i] != " ":
			draw_char(font, p + Vector2(i * cell.x, 0), s[i], FONT_SIZE, color)


func _fill(r: Rect2i, color: Color) -> void:
	draw_rect(Rect2(origin + Vector2(r.position) * cell, Vector2(r.size) * cell), color)


func _hit(id: String, r: Rect2i) -> void:
	_hits.append({"id": id, "rect": r})


func _cell_at(p: Vector2) -> Vector2i:
	return Vector2i(((p - origin) / cell).floor())


func _id_at(p: Vector2) -> String:
	var c := _cell_at(p)
	for h in _hits:
		var r: Rect2i = h.rect.grow_individual(1, 0, 1, 0)
		if r.has_point(c):
			return h.id
	return ""


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var id := _id_at(e.position)
		if id != _hover:
			_hover = id
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_ARROW
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var id := _id_at(e.position)
		if editing and id != "name":
			editing = false
			rename_done.emit(edit_text)
		if id == "name":
			if not editing:
				start_edit(Game.pet.name)
		elif id.begins_with("dex:"):
			dex_sel = int(id.get_slice(":", 1))
		elif id != "":
			flash(id)
			action.emit(id)
		accept_event()
