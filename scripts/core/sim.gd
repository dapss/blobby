# The only place time moves the world. A live tick and "you were away
# 9 hours" both run through simulate(), so they can never disagree.
class_name Sim
extends RefCounted

const STEP := 60.0                  # long spans run in 1-minute steps
const OFFLINE_CAP := 3 * 86400.0    # count at most 3 days away


# Moves the game forward by `seconds`, ending at the current time.
# Returns the events that happened, oldest first: [{"t": unix, "e": name}].
static func simulate(g, seconds: float, offline: bool) -> Array:
	var events: Array = []
	seconds = clampf(seconds, 0.0, OFFLINE_CAP)
	var t := Clock.now() - seconds
	while seconds > 0.0:
		var dt := minf(seconds, STEP)
		t += dt
		seconds -= dt
		var now_t := Clock.at(t)
		for e in g.pet.tick(dt, now_t, offline):
			events.append({"t": t, "e": e})
		var grown := Evolution.check(g.pet, t)
		if grown != "":
			events.append({"t": t, "e": "grew", "form": grown})
	return events
