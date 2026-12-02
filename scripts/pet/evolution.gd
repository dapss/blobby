# When the pet grows, and into what. The next form is picked from the care
# *ratios* since the last stage-up, so a short session counts as much as a
# long one.
class_name Evolution
extends RefCounted

const HATCH_AT := 120.0                 # seconds; pats can take up to half off
const STAGE_AT := {                     # age in seconds when each stage starts
	1: HATCH_AT,
	2: 3 * 86400.0,
	3: 7 * 86400.0,
}
const COUNT_KEYS := ["fed", "played", "patted"]
const MINUTE_KEYS := ["night_owl", "neglect"]
const MIN_CARE := 6                     # fewer fed+played+patted than this: no "mostly X"


# Grows the pet if it's old enough. Returns the new form id, or "".
static func check(pet: Pet, at_unix: float) -> String:
	var next := pet.stage() + 1
	if not STAGE_AT.has(next) or pet.age(at_unix) < STAGE_AT[next]:
		return ""
	var stage_minutes: float = (pet.age(at_unix) - float(STAGE_AT.get(next - 1, 0.0))) / 60.0
	var form_id := pick(pet, next, stage_minutes)
	if form_id == "":
		return ""
	pet.form = form_id
	pet.care = Pet.blank_care()
	return form_id


static func ratios(care: Dictionary, stage_minutes: float) -> Dictionary:
	var total := 0.0
	for k in COUNT_KEYS:
		total += float(care.get(k, 0))
	var out := {}
	# Two feeds and nothing else isn't "mostly fed": too little to go on.
	for k in COUNT_KEYS:
		out[k] = float(care.get(k, 0)) / total if total >= MIN_CARE else 0.0
	for k in MINUTE_KEYS:
		out[k] = float(care.get(k, 0.0)) / maxf(stage_minutes, 1.0)
	return out


# The best-scoring form of `stage` that this pet can grow into.
static func pick(pet: Pet, stage: int, stage_minutes: float) -> String:
	var r := ratios(pet.care, stage_minutes)
	var best := ""
	var best_score := -1.0
	for id in Forms.FORMS:
		var f: Dictionary = Forms.FORMS[id]
		if f.stage != stage:
			continue
		if not f.from.is_empty() and not f.from.has(pet.form):
			continue
		var score := 0.0
		var ok := true
		for k in f.needs:
			if r.get(k, 0.0) < f.needs[k]:
				ok = false
				break
			score += r[k] / maxf(f.needs[k], 0.001)   # how far past the bar
		if not ok:
			continue
		# Ties go to a per-pet coin flip, so pets raised alike can still differ.
		score += float(absi(hash(str(pet.born) + id)) % 1000) / 1.0e6
		if score > best_score:
			best_score = score
			best = id
	return best
