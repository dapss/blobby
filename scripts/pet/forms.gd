# Every form the pet can take, as data. Art lines use {l} {r} for the eyes
# and {m} for the mouth, filled in from FACES. Lines are padded to the same
# width when drawn, so they don't need to line up here. A "*" in the art is
# a blush cheek: drawn in its own color (see BLUSH), so don't use it for
# anything else.
#
# `needs`: care ratios a form asks for (see Evolution). A form with no
# needs is the fallback for its stage. `from`: which forms can grow into it
# (empty = any form of the stage before). `hint` is what the Blobdex shows
# before you've found a form; `how` replaces it once you have.
class_name Forms
extends RefCounted

const BLUSH := "*"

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
			"   .-\"\"-.   ",
			"  / '    \\  ",
			" |   .  : | ",
			" | :   .  | ",
			"  '.____.'  ",
		],
		"grow_text": "", "first_words": "",
		"hint": "", "how": "where everyone starts",
	},
	"blob": {
		"stage": 1, "needs": {}, "from": [],
		"title": "baby blob",
		"art": [
			"   .---.   ",
			" .' '   '. ",
			"( * {l}{m}{r} * )",
			" '-.___.-' ",
		],
		"grow_text": "hatched", "first_words": "...blub?",
		"hint": "", "how": "hatched from the egg",
	},

	# --- stage 2 (day 3): what it got most of as a baby ---
	"blobling": {
		"stage": 2, "needs": {}, "from": [],
		"title": "blobling",
		"art": [
			"    .-'''-.    ",
			"  .' '     '.  ",
			" /  {l}     {r}  \\ ",
			"|  *   {m}   *  |",
			" '-.._____..-' ",
			"   (_)   (_)   ",
		],
		"grow_text": "grew into a blobling", "first_words": "i got bigger. look.",
		"hint": "a bit of everything", "how": "balanced care as a baby",
	},
	"pudding": {
		"stage": 2, "needs": {"fed": 0.5}, "from": [],
		"title": "pudding",
		"art": [
			"       @       ",
			"    .-~~~-.    ",
			"   (~~~~~~~)   ",
			"  / {l}     {r} \\  ",
			" |  *  {m}  *  | ",
			" '-----------' ",
		],
		"grow_text": "turned into a pudding", "first_words": "i am mostly snacks now.",
		"hint": "something well fed", "how": "mostly fed as a baby",
	},
	"spiky": {
		"stage": 2, "needs": {"played": 0.5}, "from": [],
		"title": "spiky",
		"art": [
			"  /\\ /\\ /\\ /\\  ",
			" /  V  V  V  \\ ",
			" <  {l}     {r}  > ",
			"<   *  {m}  *   >",
			" \\/\\/\\/\\/\\/\\/\\ ",
		],
		"grow_text": "grew spikes", "first_words": "zoom! i'm pointy now!",
		"hint": "something full of beans", "how": "mostly played with as a baby",
	},
	"cuddle": {
		"stage": 2, "needs": {"patted": 0.5}, "from": [],
		"title": "cuddle blob",
		"art": [
			"    .-~~~-.    ",
			"  .' '     '.  ",
			"  (  {l}   {r}  )  ",
			"o(  *  {m}  *  )o",
			"  '-._____.-'  ",
		],
		"grow_text": "became a cuddle blob", "first_words": "hold me. forever.",
		"hint": "something that loves a pat", "how": "mostly patted as a baby",
	},

	# --- stage 3 (day 7): how it lived as a blobling ---
	"big_blob": {
		"stage": 3, "needs": {}, "from": [],
		"title": "big blob",
		"art": [
			"     .-'''''-.     ",
			"   .'  '      '.   ",
			"  /   {l}     {r}   \\  ",
			" |   *  {m}{m}{m}  *   | ",
			"  \\             /  ",
			"   '-._______.-'   ",
			"    (_)     (_)    ",
		],
		"grow_text": "is all grown up", "first_words": "i am large now. respect me.",
		"hint": "a bit of everything, grown up", "how": "balanced care as a blobling",
	},
	"owl": {
		"stage": 3, "needs": {"night_owl": 0.03}, "from": [],
		"title": "owl blob",
		"art": [
			"   /\\         /\\   ",
			"  /  '-.___.-'  \\  ",
			" |   .-.   .-.   | ",
			" |  ( {l} ) ( {r} )  | ",
			" |   '-' {m} '-'   | ",
			"  \\  * vvvvv *  /  ",
			"   '-.._____..-'   ",
			"      ^^   ^^      ",
		],
		"grow_text": "became an owl blob", "first_words": "hoo. we're night people, you and me.",
		"hint": "something that loves the night", "how": "kept company after midnight",
	},
	"gloom": {
		"stage": 3, "needs": {"neglect": 0.2}, "from": [],
		"title": "gloom",
		"art": [
			"      .-~~~-.      ",
			"     (~~~~~~~)     ",
			"      ' ' ' '      ",
			"     .-'''''-.     ",
			"   /   {l}   {r}   \\   ",
			"  |    , {m} ,    |  ",
			" (_______________) ",
		],
		"grow_text": "became a gloom", "first_words": "...oh. you're here.",
		"hint": "something left alone", "how": "left hungry or worn out too long",
	},
	"chonk": {
		"stage": 3, "needs": {"fed": 0.5}, "from": ["pudding"],
		"title": "chonk",
		"art": [
			"      .-'''''''-.      ",
			"   .-'  '        '-.   ",
			"  /   {l}         {r}   \\  ",
			" |   *    {m}{m}{m}    *   | ",
			" |                   | ",
			"  \\                 /  ",
			"   '-.___________.-'   ",
			"    (__)       (__)    ",
		],
		"grow_text": "became a chonk", "first_words": "i have achieved maximum round.",
		"hint": "what a pudding becomes, if...", "how": "a pudding that kept eating",
	},
}


# Form ids in Blobdex order: by stage, then as listed above.
static func ids() -> Array:
	var out: Array = []
	for st in 4:
		for id in FORMS:
			if FORMS[id].stage == st:
				out.append(id)
	return out


# The art as a dotted silhouette, for forms you haven't found yet.
static func silhouette(form_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	for line in render(form_id, "idle"):
		var s := ""
		for ch in line:
			s += " " if ch == " " else "."
		out.append(s)
	return out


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
