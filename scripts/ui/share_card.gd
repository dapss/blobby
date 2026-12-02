# The pet as plain text, for pasting into a chat:
#
#   ```
#    .-"-.     blobby · baby blob
#   ( ^w^ )    day 2 · happy
#    \___/     blobdex 3/10
#   ```
#
# Wrapped in a code fence so chat apps keep the spacing.
class_name ShareCard
extends RefCounted

const MOODS := {"sleep": "asleep", "grumpy": "grumpy", "sleepy": "sleepy", "sad": "sad", "happy": "happy", "idle": "ok"}


static func text(pet: Pet, found: int, total: int, now_unix: float) -> String:
	var face := pet.face()
	var art := Forms.render(pet.form, face)
	var f: Dictionary = Forms.FORMS[pet.form]
	var info := [
		"%s · %s" % [pet.name, f.title],
		"egg · not hatched yet" if pet.stage() == 0 else "day %d · %s" % [pet.age_days(now_unix), MOODS.get(face, "ok")],
		"blobdex %d/%d" % [found, total],
	]
	# Line the info up with the middle of the art.
	var rows := maxi(art.size(), info.size())
	var first := (rows - info.size()) / 2
	var w := art[0].length() if art.size() > 0 else 0
	var lines := PackedStringArray()
	for i in rows:
		var a: String = art[i] if i < art.size() else ""
		var t: String = info[i - first] if i >= first and i - first < info.size() else ""
		lines.append((a.rpad(w) + "    " + t).strip_edges(false, true))
	return "```\n" + "\n".join(lines) + "\n```"
