# The pet's needs and sleep. Pure data and rules: no drawing, no signals.
# Stats run 0..100, and 100 is always good (hunger 100 = full).
#
# Soft neglect: it never dies. A stat at 0 changes how it acts (grumpy,
# naps anywhere, sulks) and counts as neglect for evolution.
class_name Pet
extends RefCounted

# Per hour.
const HUNGER_AWAKE := 4.0
const HUNGER_ASLEEP := 2.0
const ENERGY_AWAKE := 5.0
const ENERGY_ASLEEP := 12.0
const MOOD_DRIFT := 3.0          # mood moves toward its target this fast
const NIGHT_OWL_HOURS := [0, 4]  # being up with it now counts as "night_owl"

var name := "blobby"
var form := "egg"
var born := 0.0                  # unix time it was laid
var hatch_bonus := 0.0           # seconds pats took off the egg timer
var hunger := 80.0
var mood := 70.0
var energy := 80.0
var asleep := false
var tucked := false              # put to bed by the player (sleeps until full)
var care := {}                   # evolution input, reset at each stage-up


func _init() -> void:
	care = blank_care()


static func blank_care() -> Dictionary:
	return {"fed": 0, "played": 0, "patted": 0, "night_owl": 0.0, "neglect": 0.0}


func stage() -> int:
	return int(Forms.FORMS[form].stage)


func age(at_unix: float) -> float:
	return at_unix - born + hatch_bonus


func age_days(at_unix: float) -> int:
	return int(age(at_unix) / 86400.0) + 1


# What its face shows right now.
func face() -> String:
	if asleep:
		return "sleep"
	if hunger <= 0.0:
		return "grumpy"
	if energy < 15.0:
		return "sleepy"
	if mood < 30.0:
		return "sad"
	if mood > 75.0:
		return "happy"
	return "idle"


# Where mood settles when nothing happens.
func mood_target() -> float:
	if hunger <= 0.0:
		return 5.0
	var t := 65.0
	if hunger < 25.0:
		t -= 25.0
	if energy < 20.0:
		t -= 20.0
	return t


# Moves the pet forward dt seconds. `now_t` is Clock.at() for that moment.
# Returns event names: slept, napped, woke, starving.
func tick(dt: float, now_t: Dictionary, offline: bool) -> Array:
	var events: Array = []
	if stage() == 0:
		return events   # an egg just waits
	var h := dt / 3600.0
	var was_fed := hunger > 0.0
	if asleep:
		hunger -= HUNGER_ASLEEP * h
		energy += ENERGY_ASLEEP * h
		var need := 100.0 if tucked else 60.0
		if not now_t.night and energy >= need:
			asleep = false
			tucked = false
			events.append("woke")
	else:
		hunger -= HUNGER_AWAKE * h
		energy -= ENERGY_AWAKE * h
		if energy <= 0.0:
			asleep = true
			events.append("napped")
		# At night it goes to bed by itself, unless you're up with it and
		# it still has energy to spare.
		elif now_t.night and (offline or energy < 50.0):
			asleep = true
			events.append("slept")
		elif not offline and now_t.hour >= NIGHT_OWL_HOURS[0] and now_t.hour <= NIGHT_OWL_HOURS[1]:
			care.night_owl += dt / 60.0
	var target := mood_target()
	var step := MOOD_DRIFT * h
	mood = move_toward(mood, target, step) if not asleep else move_toward(mood, maxf(mood, target), step)
	hunger = clampf(hunger, 0.0, 100.0)
	energy = clampf(energy, 0.0, 100.0)
	mood = clampf(mood, 0.0, 100.0)
	if was_fed and hunger <= 0.0:
		events.append("starving")
	if hunger <= 0.0 or energy <= 0.0 or mood <= 0.0:
		care.neglect += dt / 60.0
	return events


# --- actions: return "" when done, or why it refused ----------------------

# `counts`: whether the action goes toward evolution. Game rate-limits it so
# a burst of clicks can't decide a whole stage.
func feed(counts := true) -> String:
	if stage() == 0:
		return "egg"
	if asleep:
		return "asleep"
	if hunger >= 95.0:
		return "full"
	hunger = minf(hunger + 25.0, 100.0)
	mood = minf(mood + 3.0, 100.0)
	if counts:
		care.fed += 1
	return ""


func play(counts := true) -> String:
	if stage() == 0:
		return "egg"
	if asleep:
		return "asleep"
	if hunger <= 0.0:
		return "grumpy"
	if energy < 10.0:
		return "tired"
	mood = minf(mood + 15.0, 100.0)
	energy = maxf(energy - 6.0, 0.0)
	hunger = maxf(hunger - 3.0, 0.0)
	if counts:
		care.played += 1
	return ""


func pat(counts := true) -> String:
	if stage() == 0:
		hatch_bonus = minf(hatch_bonus + 5.0, Evolution.HATCH_AT * 0.5)
		return ""
	if asleep:
		mood = minf(mood + 1.0, 100.0)
		return ""
	mood = minf(mood + 4.0, 100.0)
	if counts:
		care.patted += 1
	return ""


func tuck_in() -> String:
	if stage() == 0:
		return "egg"
	if energy >= 85.0:
		return "not_sleepy"
	asleep = true
	tucked = true
	return ""


func wake(now_t: Dictionary) -> String:
	asleep = false
	tucked = false
	if now_t.night or energy < 40.0:
		mood = maxf(mood - 8.0, 0.0)   # it gets up, but it's not happy about it
	return ""


# --- save -----------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"name": name, "form": form, "born": born, "hatch_bonus": hatch_bonus,
		"hunger": hunger, "mood": mood, "energy": energy,
		"asleep": asleep, "tucked": tucked, "care": care,
	}


static func from_dict(d: Dictionary) -> Pet:
	var p := Pet.new()
	p.name = str(d.get("name", p.name))
	p.form = str(d.get("form", p.form))
	if not Forms.FORMS.has(p.form):
		p.form = "blob"
	p.born = float(d.get("born", Clock.now()))
	p.hatch_bonus = float(d.get("hatch_bonus", 0.0))
	p.hunger = float(d.get("hunger", p.hunger))
	p.mood = float(d.get("mood", p.mood))
	p.energy = float(d.get("energy", p.energy))
	p.asleep = bool(d.get("asleep", false))
	p.tucked = bool(d.get("tucked", false))
	var c: Dictionary = d.get("care", {})
	for k in p.care:
		p.care[k] = c.get(k, p.care[k])
	return p
