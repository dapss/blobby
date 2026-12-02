# The window: puts the character-grid Screen in it, passes clicks and keys
# to Game, and remembers where the window was. Holds no game state.
extends Control

const Screen = preload("res://scripts/ui/screen.gd")

var screen


func _ready() -> void:
	screen = Screen.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	screen.action.connect(_do)
	screen.rename_done.connect(Game.rename)
	screen.view.pet_clicked.connect(func(): _do("pat"))
	Game.said.connect(screen.view.say)
	Game.acted.connect(screen.view.react)
	Game.grew.connect(func(_f): screen.view.grew())
	Game.note.connect(screen.show_note)
	_restore_window()
	Game.start()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_remember_window()


func _do(id: String) -> void:
	var pet: Pet = Game.pet
	var egg := pet.stage() == 0
	match id:
		"feed":
			if not egg and not pet.asleep: Game.feed()
		"play":
			if not egg and not pet.asleep: Game.play()
		"pat":
			Game.pat()
		"sleep":
			if not egg: Game.toggle_sleep()
		"wake":
			if pet.asleep: Game.toggle_sleep()
		"top":
			_set_on_top(not screen.on_top)
		"dex":
			screen.toggle_dex()
		"copy":
			Game.share()


func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed):
		return
	if screen.edit_key(e):
		accept_event()
		return
	if screen.page == "dex" and _dex_key(e):
		accept_event()
		return
	if e.echo:
		return
	var id := ""
	match e.keycode:
		KEY_D: id = "dex"
		KEY_C: id = "copy"
		KEY_F: id = "feed"
		KEY_P: id = "play"
		KEY_A, KEY_SPACE: id = "pat"
		KEY_S: id = "sleep"
		KEY_W: id = "wake"
		KEY_T: id = "top"
		KEY_N: screen.start_edit(Game.pet.name)
		_:
			if OS.is_debug_build():
				_debug_key(e.keycode)
			return
	if id != "":
		screen.flash("sleep" if id == "wake" else id)
		_do(id)
	accept_event()


# On the Blobdex page the pet's world is hidden, so its keys browse instead.
# Returns true when the key was used.
func _dex_key(e: InputEventKey) -> bool:
	match e.keycode:
		KEY_UP, KEY_W:
			screen.dex_move(-1)
		KEY_DOWN, KEY_S:
			screen.dex_move(1)
		KEY_ESCAPE:
			screen.toggle_dex()
		KEY_F, KEY_P, KEY_A, KEY_SPACE:
			pass   # no feeding a pet you can't see
		_:
			return false
	return true


# Debug builds only: F5 = away 1 hour, F6 = away 8 hours, F7 = one day older.
func _debug_key(k: Key) -> void:
	match k:
		KEY_F5: Game.debug_away(3600.0)
		KEY_F6: Game.debug_away(8 * 3600.0)
		KEY_F7: Game.debug_age(86400.0)


# --- window ---------------------------------------------------------------------

func _set_on_top(on: bool) -> void:
	screen.on_top = on
	get_window().always_on_top = on
	Game.settings.values.on_top = on
	Game.settings.save_file()


func _restore_window() -> void:
	var w := get_window()
	var s: Dictionary = Game.settings.values
	var min_size: Vector2i = screen.min_window()
	w.min_size = min_size
	w.size = Vector2i(maxi(s.win_w, min_size.x), maxi(s.win_h, min_size.y))
	if s.win_x >= 0 and s.win_y >= 0:
		var pos := Vector2i(s.win_x, s.win_y)
		# Only restore a position that is still on some screen.
		for i in DisplayServer.get_screen_count():
			if Rect2i(DisplayServer.screen_get_position(i), DisplayServer.screen_get_size(i)).has_point(pos + Vector2i(40, 20)):
				w.position = pos
				break
	screen.on_top = s.on_top
	w.always_on_top = s.on_top


func _remember_window() -> void:
	var w := get_window()
	var s: Dictionary = Game.settings.values
	s.win_x = w.position.x
	s.win_y = w.position.y
	s.win_w = w.size.x
	s.win_h = w.size.y
	Game.settings.save_file()
