# Player preferences, kept apart from the save so resetting the pet keeps them.
# Same pattern as Fishy's settings.gd.
extends RefCounted

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"on_top": false,
	"hemisphere": "north",   # north | south | off
	"win_x": -1,             # -1 = let the OS place the window
	"win_y": -1,
	"win_w": 560,
	"win_h": 420,
}

var values := DEFAULTS.duplicate()


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for k in DEFAULTS:
		var v = cf.get_value("settings", k, DEFAULTS[k])
		if typeof(v) == typeof(DEFAULTS[k]):
			values[k] = v


func save_file() -> void:
	var cf := ConfigFile.new()
	for k in values:
		cf.set_value("settings", k, values[k])
	cf.save(PATH)
