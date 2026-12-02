# Every form the pet can take, as data. Art lines use {l} {r} for the eyes
# and {m} for the mouth, filled in from FACES. Lines are padded to the same
# width when drawn, so they don't need to line up here.
#
# `needs`: care ratios a form asks for (see Evolution). A form with no
# needs is the fallback for its stage. `from`: which forms can grow into it
# (empty = any form of the stage before).
class_name Forms
extends RefCounted

const FACES := {
	"idle":   {"l": "o", "r": "o", "m": "."},
	"happy":  {"l": "^", "r": "^", "m": "w"},
	"sad":    {"l": ";", "r": ";", "m": "_"},
	"grumpy": {"l": ">", "r": "<", "m": "~"},
	"sleepy": {"l": "-", "r": "-", "m": "o"},
	"sleep":  {"l": "-", "r": "-", "m": "_"},
	"eat":    {"l": "o", "r": "o", "m": "O"},
	"blink":  {"l": "-", "r": "-", "m": "."},
}

const FORMS := {
	"egg": {
		"stage": 0, "needs": {}, "from": [],
		"title": "egg",
		"art": [
			"  .--.  ",
			" /    \\ ",
			"|  ..  |",
			" \\____/ ",
		],
		"grow_text": "", "first_words": "",
	},
	"blob": {
		"stage": 1, "needs": {}, "from": [],
		"title": "baby blob",
		"art": [
			" .-\"-. ",
			"( {l}{m}{r} )",
			" \\___/ ",
		],
		"grow_text": "hatched", "first_words": "...blub?",
	},
	"blobling": {
		"stage": 2, "needs": {}, "from": [],
		"title": "blobling",
		"art": [
			"  .-\"\"-.  ",
			" / {l}  {r} \\ ",
			"|   {m}{m}   |",
			" \\______/ ",
		],
		"grow_text": "grew into a blobling", "first_words": "i got bigger. look.",
	},
	"big_blob": {
		"stage": 3, "needs": {}, "from": [],
		"title": "big blob",
		"art": [
			"   .-'''''-.   ",
			"  /         \\  ",
			" |  {l}     {r}  | ",
			" |    {m}{m}{m}    | ",
			"  \\_________/  ",
		],
		"grow_text": "is all grown up", "first_words": "i am large now. respect me.",
	},
	# v0.2 adds branches here, e.g.
	# "pudding": {"stage": 2, "needs": {"fed": 0.5}, ...},
	# "spiky":   {"stage": 2, "needs": {"played": 0.5}, ...},
	# "owl":     {"stage": 3, "needs": {"night_owl": 0.3}, ...},
}


# The form's art with a face filled in, every line the same width.
static func render(form_id: String, face_name: String) -> PackedStringArray:
	var f: Dictionary = FORMS[form_id]
	var fc: Dictionary = FACES.get(face_name, FACES.idle)
	var out := PackedStringArray()
	var w := 0
	for line in f.art:
		var s: String = line.format(fc)
		out.append(s)
		w = maxi(w, s.length())
	for i in out.size():
		out[i] = out[i].rpad(w)
	return out
