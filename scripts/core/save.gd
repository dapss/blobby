# Reading and writing the save. The previous good save is kept as .bak, and
# a save that fails to parse falls back to it.
class_name SaveFile
extends RefCounted

const PATH := "user://blobby_save.json"
const BACKUP := "user://blobby_save.json.bak"
const VERSION := 2


static func write(data: Dictionary) -> bool:
	data["v"] = VERSION
	data["time"] = Clock.now()
	if FileAccess.file_exists(PATH):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(PATH), ProjectSettings.globalize_path(BACKUP))
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		push_warning("blobby: could not write the save (%s)" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true


# Returns {} when there is no save (a new game).
static func read() -> Dictionary:
	for path in [PATH, BACKUP]:
		if not FileAccess.file_exists(path):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(d) == TYPE_DICTIONARY:
			if path == BACKUP:
				push_warning("blobby: the save was unreadable, loaded the backup")
			return migrate(d)
	return {}


# Brings an old save up to VERSION one step at a time.
static func migrate(d: Dictionary) -> Dictionary:
	var v := int(d.get("v", 1))
	if v < 2:
		# The Blobdex moved off the pet so it can outlive it:
		# ["egg", "blob"] -> {"egg": {"by": name, "day": 1}, ...}
		var pet: Dictionary = d.get("pet", {})
		var dex := {}
		for id in pet.get("dex", []):
			# Old saves didn't record when; the stage tells us the day it grew.
			var st: int = Forms.FORMS[id].stage if Forms.FORMS.has(id) else 0
			var day := int(float(Evolution.STAGE_AT.get(st, 0.0)) / 86400.0) + 1
			dex[id] = {"by": pet.get("name", "blobby"), "day": day}
		pet.erase("dex")
		d["dex"] = dex
		v = 2
	d["v"] = v
	return d
