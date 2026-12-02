# Draws the pet's little world in ASCII: the floor, the night sky, the pet
# wandering around, its speech bubble and small effects (z's, hearts, food).
# Only looks; the rules live in Pet and Game.
extends Control

signal pet_clicked

const FONT_SIZE := 18
const WALK_SPEED := 3.0          # columns per second
const BUBBLE_WRAP := 26
const BUBBLE_SECONDS := 6.0

const C_PET := Color("f28fb0")
const C_PET_SLEEP := Color("b0819a")
const C_EGG := Color("f4e3c1")
const C_FLOOR := Color("4a3b5c")
const C_FLOOR_DOTS := Color("33283f")
const C_TEXT := Color("f4e9f0")
const C_BUBBLE := Color("8f7aa3")
const C_STAR := Color("cfc3e6")
const C_HEART := Color("ff6f9c")
const C_FOOD := Color("f5b971")
const C_Z := Color("9fb6e8")
const C_BALL := Color("8fd6b4")
const SKY_DAY := Color("1a1422")
const SKY_NIGHT := Color("0d0a14")

var font: Font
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

var bubble := PackedStringArray()
var bubble_left := 0.0
var parts: Array = []            # {"s", "pos" (cells), "vel", "life", "color", "grav"}
var stars: Array = []            # {"pos", "phase"}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(_make_stars)


func setup(mono: Font) -> void:
	font = mono
	var s := font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	cell = Vector2(ceilf(s.x), ceilf(font.get_height(FONT_SIZE)))
	ascent = font.get_ascent(FONT_SIZE)
	_make_stars()


func cols() -> int:
	return maxi(int(size.x / cell.x), 10)


func floor_row() -> int:
	return maxi(int(size.y / cell.y) - 2, 6)


# --- events from Game -------------------------------------------------------

func say(text: String) -> void:
	bubble = _wrap(text, BUBBLE_WRAP)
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
	var art := Forms.render(pet.form, "idle")
	var w := art[0].length()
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
	draw_rect(Rect2(Vector2.ZERO, size), SKY_NIGHT if now_t.night else SKY_DAY)
	if now_t.night:
		for s in stars:
			var tw: float = sin(time * 1.3 + s.phase)
			_text("*" if tw > 0.7 else ".", s.pos, C_STAR * Color(1, 1, 1, 0.4 + 0.4 * absf(tw)))
		_text(")", Vector2(cols() - 4, 1), C_EGG)

	var fr := floor_row()
	_text("_".repeat(cols() + 2), Vector2(0, fr - 1), C_FLOOR)
	var dots := ""
	for i in cols() + 2:
		dots += ". ,  '   "[(i * 7 + 3) % 9]
	_text(dots, Vector2(0, fr), C_FLOOR_DOTS)

	var art := Forms.render(pet.form, _face(pet))
	var top := _pet_top()
	var color := C_EGG if pet.stage() == 0 else (C_PET_SLEEP if pet.asleep else C_PET)
	if action == "grow":
		color = color.lerp(Color.WHITE, 0.5 + 0.5 * sin(time * 30.0))
	for i in art.size():
		_text(art[i], top + Vector2(0, i), color)

	for p in parts:
		_text(p.s, p.pos, p.color * Color(1, 1, 1, clampf(p.life * 2.0, 0.0, 1.0)))

	if bubble_left > 0.0 and not bubble.is_empty():
		_draw_bubble(top)


func _draw_bubble(pet_top: Vector2) -> void:
	var w := 0
	for l in bubble:
		w = maxi(w, l.length())
	var bw := w + 4
	var tail := int(_pet_mid_x())
	var x := clampi(tail - bw / 2, 0, maxi(cols() - bw, 0))
	var y := maxf(pet_top.y - bubble.size() - 2.5, 0.0)
	var lines := PackedStringArray()
	lines.append("." + "-".repeat(bw - 2) + ".")
	for l in bubble:
		lines.append("| " + l.rpad(w) + " |")
	var bottom := "'" + "-".repeat(bw - 2) + "'"
	var ti := clampi(tail - x, 1, bw - 2)
	bottom = bottom.substr(0, ti) + "v" + bottom.substr(ti + 1)
	lines.append(bottom)
	var a := clampf(bubble_left * 2.0, 0.0, 1.0)
	draw_rect(Rect2(Vector2(x, y) * cell + Vector2(cell.x * 0.5, cell.y * 0.5), Vector2(bw - 1, lines.size() - 1) * cell), SKY_NIGHT * Color(1, 1, 1, 0.85 * a))
	for i in lines.size():
		var c := C_TEXT if i > 0 and i < lines.size() - 1 else C_BUBBLE
		if i > 0 and i < lines.size() - 1:
			_text(lines[i].substr(0, 1), Vector2(x, y + i), C_BUBBLE * Color(1, 1, 1, a))
			_text(lines[i].substr(1, lines[i].length() - 2), Vector2(x + 1, y + i), c * Color(1, 1, 1, a))
			_text(lines[i].substr(lines[i].length() - 1), Vector2(x + lines[i].length() - 1, y + i), C_BUBBLE * Color(1, 1, 1, a))
		else:
			_text(lines[i], Vector2(x, y + i), c * Color(1, 1, 1, a))


# Draws text at a cell position (fractional cells are fine).
func _text(s: String, at: Vector2, color: Color) -> void:
	draw_string(font, Vector2(at.x * cell.x, at.y * cell.y + ascent), s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


# --- helpers ----------------------------------------------------------------

func _face(pet: Pet) -> String:
	match action:
		"eat": return "eat"
		"play", "pat", "grow": return "happy"
	var f := pet.face()
	if blinking > 0.0 and f in ["idle", "happy"]:
		return "blink"
	return f


func _pet_top() -> Vector2:
	var art := Forms.render(Game.pet.form, "idle")
	var y := float(floor_row() - 1 - art.size())
	var x := px
	if action == "play":
		y -= absf(sin(time * 9.0)) * 0.9
	if wiggle > 0.0:
		x += sin(time * 40.0) * 0.25
	return Vector2(x, y)


func _pet_mid_x() -> float:
	return _pet_top().x + Forms.render(Game.pet.form, "idle")[0].length() / 2.0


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
		stars.append({"pos": Vector2(rng.randi_range(0, cols() - 1), rng.randi_range(0, maxi(floor_row() / 2, 1))), "phase": rng.randf() * TAU})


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
		var art := Forms.render(Game.pet.form, "idle")
		var top := _pet_top()
		var r := Rect2(top * cell, Vector2(art[0].length(), art.size()) * cell).grow(cell.x * 0.5)
		if r.has_point(e.position):
			pet_clicked.emit()
			accept_event()
