# Autoload "Game": owns the pet and the clock tick, saves, and tells the UI
# what happened through signals. The UI never changes the pet directly; it
# calls the action functions here.
extends Node

const Settings = preload("res://scripts/core/settings.gd")

signal said(text: String)              # the pet speaks (speech bubble)
signal note(text: String)              # a quiet status line for the player
signal acted(action: String)           # feed / play / pat / sleep / wake: for animations
signal grew(form_id: String)
signal changed                         # stats or state changed: redraw the UI

const AUTOSAVE_SECONDS := 30.0
const REMARK_MIN := 50.0               # seconds between unprompted remarks
const REMARK_MAX := 140.0
const CARE_COOLDOWN := 30.0            # each kind of care counts toward evolution at most this often

var settings := Settings.new()
var pet := Pet.new()
var dex := {}                          # Blobdex: form id -> {"by": pet name, "day": age in days}
var started := false

var _tick_acc := 0.0
var _save_acc := 0.0
var _remark_in := 20.0
var _recent_remarks: Array = []
var _last_care := {}                   # action -> unix time it last counted


func _ready() -> void:
	settings.load_file()
	Clock.hemisphere = settings.values.hemisphere


# Called by main once the UI is listening, so welcome-back messages land.
func start() -> void:
	var d := SaveFile.read()
	if d.is_empty():
		pet = Pet.new()
		pet.born = Clock.now()
		discover(pet.form)
		note.emit("An egg! Pat it to help it hatch.")
	else:
		pet = Pet.from_dict(d.get("pet", {}))
		dex = d.get("dex", {})
		discover(pet.form)
		var away := Clock.now() - float(d.get("time", Clock.now()))
		if away > 30.0:
			_catch_up(away)
	started = true
	save()
	changed.emit()


func _process(dt: float) -> void:
	if not started:
		return
	_tick_acc += dt
	if _tick_acc >= 1.0:
		for ev in Sim.simulate(self, _tick_acc, false):
			_on_event(ev, false)
		_tick_acc = 0.0
		changed.emit()
	_save_acc += dt
	if _save_acc >= AUTOSAVE_SECONDS:
		_save_acc = 0.0
		save()
	_remark_in -= dt
	if _remark_in <= 0.0:
		_remark_in = randf_range(REMARK_MIN, REMARK_MAX)
		if not pet.asleep and pet.stage() > 0:
			_remark({})


func _notification(what: int) -> void:
	if started and (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST):
		save()


func save() -> void:
	SaveFile.write({"pet": pet.to_dict(), "dex": dex})


# --- actions (called by the UI) -------------------------------------------

func feed() -> void:
	var counts := _care_counts("feed")
	var r := pet.feed(counts)
	_counted("feed", counts, r)
	_answer(r, "feed")


func play() -> void:
	var counts := _care_counts("play")
	var r := pet.play(counts)
	_counted("play", counts, r)
	_answer(r, "play")


func pat() -> void:
	var counts := _care_counts("pat")
	var r := pet.pat(counts)
	_counted("pat", counts, r)
	_answer(r, "pat")


func toggle_sleep() -> void:
	if pet.asleep:
		_answer(pet.wake(Clock.at(Clock.now())), "wake")
	else:
		_answer(pet.tuck_in(), "sleep")


func rename(new_name: String) -> void:
	new_name = new_name.strip_edges().left(16)
	if new_name != "" and new_name != pet.name:
		pet.name = new_name
		save()
		changed.emit()
		if pet.stage() > 0:
			say("%s? ok. i'm %s now." % [new_name, new_name])


func say(text: String) -> void:
	said.emit(text)


# Adds a form to the Blobdex the first time any pet reaches it.
func discover(form_id: String) -> void:
	if not dex.has(form_id):
		dex[form_id] = {"by": pet.name, "day": pet.age_days(Clock.now())}


# The pet as a text block for pasting anywhere; copied to the clipboard.
func share() -> String:
	var text := ShareCard.text(pet, dex.size(), Forms.FORMS.size(), Clock.now())
	DisplayServer.clipboard_set(text)
	note.emit("copied %s to the clipboard. paste it anywhere." % pet.name)
	return text


# Debug builds only: pretend the player was away, or skip ahead in age.
func debug_away(secs: float) -> void:
	pet.born -= secs
	_catch_up(secs)
	changed.emit()


func debug_age(secs: float) -> void:
	pet.born -= secs
	for ev in Sim.simulate(self, 1.0, false):
		_on_event(ev, false)
	changed.emit()


# --- internals ------------------------------------------------------------

# A burst of clicks still feeds and plays, but only one per CARE_COOLDOWN
# counts toward what it grows into.
func _care_counts(action: String) -> bool:
	return Clock.now() - float(_last_care.get(action, -1000.0)) >= CARE_COOLDOWN


func _counted(action: String, counts: bool, refusal: String) -> void:
	if counts and refusal == "":
		_last_care[action] = Clock.now()


# Pet actions return "" when they worked, or a short reason when it refused.
func _answer(refusal: String, action: String) -> void:
	if refusal == "":
		acted.emit(action)
		if action in ["feed", "play"] or randf() < 0.3:
			_remark({"after": action})
	else:
		var line := Remarks.refusal(refusal, pet)
		if line != "":
			say(line)
	changed.emit()


func _catch_up(away: float) -> void:
	var events := Sim.simulate(self, away, true)
	for ev in events:
		_on_event(ev, true)
	var slept := events.filter(func(ev): return ev.e in ["slept", "napped"]).size()
	var bits := ["You were away %s." % Clock.fmt_span(away)]
	if slept > 0:
		bits.append("%s slept %s." % [pet.name, "once" if slept == 1 else "%d times" % slept])
	if away > Sim.OFFLINE_CAP:
		bits.append("(Only the last 3 days count.)")
	note.emit(" ".join(bits))
	if not pet.asleep and pet.stage() > 0:
		_remark({"returning": true, "away": away})


func _on_event(ev: Dictionary, offline: bool) -> void:
	match ev.e:
		"grew":
			discover(ev.form)
			grew.emit(ev.form)
			var f: Dictionary = Forms.FORMS[ev.form]
			note.emit("%s %s!" % [pet.name, f.grow_text])
			if not offline:
				say(f.first_words)
		"woke":
			if not offline:
				_remark({"after": "woke"})
		"starving":
			if not offline:
				say("food. please.")


func _remark(extra: Dictionary) -> void:
	var ctx := Clock.at(Clock.now())
	ctx.merge(extra, true)
	ctx["birthday"] = Clock.is_birthday(ctx, pet.born)
	var line := Remarks.pick(ctx, pet, _recent_remarks)
	if line == "":
		return
	_recent_remarks.append(line)
	if _recent_remarks.size() > 10:
		_recent_remarks.pop_front()
	say(line)
