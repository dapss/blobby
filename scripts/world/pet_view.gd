# The pet's world, drawn on the same character grid as the rest of the
# window (Screen places it on whole cells and shares the font and cell size).
# The floor, the night sky, the pet wandering, its speech bubble and small
# effects (z's, hearts, food). Only looks; the rules live in Pet and Game.
extends Control

signal pet_clicked

const WALK_SPEED := 3.0          # columns per second
const BUBBLE_WRAP := 30
const BUBBLE_SECONDS := 6.0

const C_BG := Color("120e18")
const C_PET := Color("f28fb0")
const C_PET_SLEEP := Color("a07a90")
const C_EGG := Color("f4e3c1")
const C_FLOOR := Color("4a3b5c")
const C_FLOOR_DOTS := Color("2e2539")
const C_TEXT := Color("e9dfe6")
const C_EDGE := Color("8a7898")
const C_STAR := Color("bfb3d6")
const C_HEART := Color("ff6f9c")
const C_BLUSH := Color("ff5d73")
const C_FOOD := Color("f5b971")
const C_Z := Color("9fb6e8")
const C_BALL := Color("8fd6b4")

var font: Font
var font_size := 17
var cell := Vector2(10, 20)
var ascent := 15.0

var px := -1.0                   # pet's left column (float while walking)
var target_px := -1.0
var idle_left := 2.0
var action := ""                 # eat / play / pat / grow: drives face and motion
var action_left := 0.0
var blink_left := 3.0
var blinking := 0.0
var wiggle := 0.0                # egg / pat shake
var z_left := 0.0
var time := 0.0

var bubble_text := ""
var bubble_left := 0.0
var parts: Array = []            # {"s", "pos" (cells), "vel", "life", "color", "grav"}
var stars: Array = []            # {"pos", "phase"}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	resized.connect(_make_stars)


func setup(mono: Font, fsize: int, cell_size: Vector2, font_ascent: float) -> void:
	font = mono
	font_size = fsize
	cell = cell_size
	ascent = font_ascent


func cols() -> int:
	return maxi(roundi(size.x / cell.x), 10)


func rows() -> int:
	return maxi(roundi(size.y / cell.y), 6)


# The row of floor texture; the floor line is the row above it.
func floor_row() -> int:
	return rows() - 1


# --- events from Game -------------------------------------------------------

func say(text: String) -> void:
	bubble_text = text
	bubble_left = BUBBLE_SECONDS + text.length() * 0.05


func react(what: String) -> void:
	var top := _pet_top()
	var mid := _pet_mid_x()
	match what:
		"feed":
			_start_action("eat", 1.6)
			_spawn("%", Vector2(mid, top.y - 3.0), Vector2(0, 0), 0.9, C_FOOD, 9.0)
		"play":
			_start_action("play", 2.0)
			_spawn("o", Vector2(mid + 2.0, top.y - 1.0), Vector2(4.0, -7.0), 1.8, C_BALL, 14.0)
		"pat":
			if Game.pet.stage() == 0:
				wiggle = 0.6
			else:
				_start_action("pat", 0.8)
			_spawn("<3", Vector2(mid - 1.0, top.y - 1.0), Vector2(randf_range(-0.6, 0.6), -2.0), 1.2, C_HEART, 0.0)
		"sleep", "wake":
			bubble_left = 0.0


func grew() -> void:
	_start_action("grow", 1.2)
	px = -1.0     # recenters with the new size
	for i in 10:
		var a := TAU * i / 10.0
		_spawn("*", Vector2(_pet_mid_x(), _pet_top().y + 1.0), Vector2(cos(a), sin(a)) * 5.0, 0.9, C_STAR, 0.0)


# --- update -----------------------------------------------------------------

func _process(dt: float) -> void:
	if font == null or not Game.started:
		return
	time += dt
	var pet: Pet = Game.pet
	var w := _art_w()
	var max_x := maxf(float(cols() - w - 1), 1.0)
	if px < 0.0:
		px = floorf((cols() - w) / 2.0)
		target_px = px
	px = clampf(px, 1.0, max_x)
	target_px = clampf(target_px, 1.0, max_x)

	if action_left > 0.0:
		action_left -= dt
		if action_left <= 0.0:
			action = ""
	wiggle = maxf(wiggle - dt, 0.0)

	if pet.stage() == 0:
		if randf() < dt * 0.15:
			wiggle = 0.5
	elif pet.asleep:
		z_left -= dt
		if z_left <= 0.0:
			z_left = 1.4
			var top := _pet_top()
			_spawn("z" if randf() < 0.6 else "Z", Vector2(top.x + w - 1.0, top.y - 0.5), Vector2(0.7, -1.0), 2.2, C_Z, 0.0)
	elif action == "":
		_wander(dt, pet, max_x)

	blink_left -= dt
	if blink_left <= 0.0:
		blink_left = randf_range(2.5, 6.0)
		blinking = 0.15
	blinking = maxf(blinking - dt, 0.0)

	if bubble_left > 0.0:
		bubble_left -= dt
	for p in parts:
		p.vel.y += p.grav * dt
		p.pos += p.vel * dt
		if p.grav > 0.0 and p.pos.y > floor_row() - 1.0:   # bounce on the floor
			p.pos.y = floor_row() - 1.0
			p.vel.y *= -0.55
			p.vel.x *= 0.7
		p.life -= dt
	parts = parts.filter(func(p): return p.life > 0.0)
	queue_redraw()


func _wander(dt: float, pet: Pet, max_x: float) -> void:
	if absf(target_px - px) > 0.05:
		var speed := WALK_SPEED * (0.5 if pet.face() in ["sad", "sleepy"] else 1.0)
		px = move_toward(px, target_px, speed * dt)
		return
	idle_left -= dt
	if idle_left > 0.0:
		return
	idle_left = randf_range(2.0, 6.0)
	if pet.face() != "grumpy" and randf() < 0.6:
		target_px = randf_range(1.0, max_x)


# --- drawing ----------------------------------------------------------------

func _draw() -> void:
	if font == null or not Game.started:
		return
	var pet: Pet = Game.pet
	var now_t := Clock.at(Clock.now())
	if now_t.night:
		for s in stars:
			var tw: float = sin(time * 1.3 + s.phase)
			_text("*" if tw > 0.7 else ".", s.pos, C_STAR * Color(1, 1, 1, 0.35 + 0.4 * absf(tw)))
		_text(")", Vector2(cols() - 5, 1), C_EGG)

	var fr := floor_row()
	var art := Forms.render(pet.form, _face(pet))
	var top := _pet_top()
	# The pet's bottom line stands on the floor line: leave a gap in the floor
	# where its base is, so "___\_______/___" reads as one ground.
	var base: String = art[art.size() - 1]
	var b0 := base.length() - base.strip_edges(true, false).length()
	var b1 := base.strip_edges(false, true).length()
	var gap_from := roundi(top.x) + b0
	var gap_to := roundi(top.x) + b1
	var grounded := action != "play"
	for c in range(1, cols() - 1):
		if not grounded or c < gap_from or c >= gap_to:
			_text("_", Vector2(c, fr - 1), C_FLOOR)
	var dots := ""
	for i in cols() - 2:
		dots += ". ,  '   "[(i * 7 + 3) % 9]
	_text(dots, Vector2(1, fr), C_FLOOR_DOTS)

	# The bubble goes behind the pet, so a hop never tucks its head under it.
	if bubble_left > 0.0 and bubble_text != "":
		_draw_bubble()

	var color := C_EGG if pet.stage() == 0 else (C_PET_SLEEP if pet.asleep else C_PET)
	if action == "grow":
		color = color.lerp(Color.WHITE, 0.5 + 0.5 * sin(time * 30.0))
	# Cheeks get their own color: rosy when awake, faded when asleep.
	var blush := C_BLUSH.lerp(color, 0.6) if pet.asleep else C_BLUSH
	for i in art.size():
		_text(art[i].replace(Forms.BLUSH, " "), top + Vector2(0, i), color)
		var j: int = art[i].find(Forms.BLUSH)
		while j >= 0:
			_text(Forms.BLUSH, top + Vector2(j, i), blush)
			j = art[i].find(Forms.BLUSH, j + 1)

	for p in parts:
		_text(p.s, p.pos, p.color * Color(1, 1, 1, clampf(p.life * 2.0, 0.0, 1.0)))


# A box-drawing speech bubble on whole cells. Above the pet when it fits,
# beside it (re-wrapped narrower) when it doesn't.
#
#   ╭──────────────────╮
#   │ i got bigger.    │
#   ╰────┬─────────────╯
#        (pet)
func _draw_bubble() -> void:
	var a := clampf(bubble_left * 2.0, 0.0, 1.0)
	var w := _art_w()
	var pet_x := roundi(px)
	var head := floor_row() - _art_h()      # pet's top row (ignores hops)
	var mid := pet_x + w / 2
	var lines := _wrap(bubble_text, BUBBLE_WRAP)
	var bw := _longest(lines) + 4
	var bh := lines.size() + 2
	var x := 0
	var y := head - bh
	var tail := Vector2i(-1, -1)      # cell that gets the pointer, and which char
	var tail_ch := ""
	if y >= 0:
		x = clampi(mid - bw / 2, 1, maxi(cols() - bw - 1, 1))
		tail = Vector2i(clampi(mid, x + 2, x + bw - 3), y + bh - 1)
		tail_ch = "┬"
	else:
		var room_r := cols() - 1 - (pet_x + w) - 2
		var room_l := pet_x - 1 - 2
		var on_right := room_r >= room_l
		lines = _wrap(bubble_text, clampi((room_r if on_right else room_l) - 4, 8, BUBBLE_WRAP))
		bw = _longest(lines) + 4
		bh = lines.size() + 2
		y = clampi(head, 0, maxi(rows() - 2 - bh, 0))
		x = pet_x + w + 2 if on_right else pet_x - 2 - bw
		x = clampi(x, 1, maxi(cols() - bw - 1, 1))
		tail = Vector2i(x if on_right else x + bw - 1, y + mini(1, bh - 2))
		tail_ch = "┤" if on_right else "├"

	draw_rect(Rect2(Vector2(x, y) * cell, Vector2(bw, bh) * cell), C_BG * Color(1, 1, 1, a))
	var edge := C_EDGE * Color(1, 1, 1, a)
	var ink := C_TEXT * Color(1, 1, 1, a)
	_text("╭" + "─".repeat(bw - 2) + "╮", Vector2(x, y), edge)
	for i in lines.size():
		_text("│", Vector2(x, y + 1 + i), edge)
		_text(lines[i], Vector2(x + 2, y + 1 + i), ink)
		_text("│", Vector2(x + bw - 1, y + 1 + i), edge)
	_text("╰" + "─".repeat(bw - 2) + "╯", Vector2(x, y + bh - 1), edge)
	if tail.x >= 0:
		draw_rect(Rect2(Vector2(tail) * cell, cell), C_BG * Color(1, 1, 1, a))
		_text(tail_ch, Vector2(tail), edge)


# Draws text at a cell position (fractional cells are fine).
# One character per cell, so long runs of box lines can't drift off the grid.
func _text(s: String, at: Vector2, color: Color) -> void:
	var p := Vector2(at.x * cell.x, at.y * cell.y + ascent)
	for i in s.length():
		if s[i] != " ":
			draw_char(font, p + Vector2(i * cell.x, 0), s[i], font_size, color)


# --- helpers ----------------------------------------------------------------

func _face(pet: Pet) -> String:
	match action:
		"eat": return "eat"
		"play", "pat", "grow": return "happy"
	var f := pet.face()
	if blinking > 0.0 and f in ["idle", "happy"]:
		return "blink"
	return f


func _art_w() -> int:
	return Forms.render(Game.pet.form, "idle")[0].length()


func _art_h() -> int:
	return Forms.render(Game.pet.form, "idle").size()


func _pet_top() -> Vector2:
	var y := float(floor_row() - _art_h())
	var x := roundf(px)       # steps a whole cell at a time, like a terminal
	if action == "play":
		y -= absf(sin(time * 9.0)) * 0.9
	if wiggle > 0.0:
		x += sin(time * 40.0) * 0.25
	return Vector2(x, y)


func _pet_mid_x() -> float:
	return _pet_top().x + _art_w() / 2.0


func _start_action(a: String, secs: float) -> void:
	action = a
	action_left = secs
	target_px = px


func _spawn(s: String, pos: Vector2, vel: Vector2, life: float, color: Color, grav: float) -> void:
	parts.append({"s": s, "pos": pos, "vel": vel, "life": life, "color": color, "grav": grav})


func _make_stars() -> void:
	stars.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 14:
		stars.append({"pos": Vector2(rng.randi_range(1, cols() - 2), rng.randi_range(0, maxi(floor_row() / 2, 1))), "phase": rng.randf() * TAU})


func _longest(lines: PackedStringArray) -> int:
	var w := 0
	for l in lines:
		w = maxi(w, l.length())
	return w


func _wrap(text: String, width: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" ", false):
		if line == "":
			line = word
		elif line.length() + 1 + word.length() <= width:
			line += " " + word
		else:
			out.append(line)
			line = word
	if line != "":
		out.append(line)
	return out


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and Game.started:
		var r := Rect2(_pet_top() * cell, Vector2(_art_w(), _art_h()) * cell).grow(cell.x * 0.5)
		if r.has_point(e.position):
			pet_clicked.emit()
			accept_event()
