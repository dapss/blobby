# Things it says, as data with conditions. pick() chooses among the lines
# whose conditions all match, favoring the more specific ones, and skips
# lines it said recently.
#
# Conditions: hour [from, to] (wraps past midnight), weekday (0 = sunday),
# season, month, night, hunger_below, energy_below, mood_below, mood_above,
# stage_min, form, birthday, returning, away_min, after (feed/play/pat/wake/sleep).
# Lines can use {name}, {away}, {day}, {weekday}.
class_name Remarks
extends RefCounted

const LIST := [
	# the clock
	{"when": {"hour": [2, 4]}, "say": ["it's 3am. why are we awake.", "shh. the moon is working.", "the house makes noises at night."]},
	{"when": {"hour": [5, 6]}, "say": ["the sky is turning blue. suspicious."]},
	{"when": {"hour": [12, 13]}, "say": ["lunch time? i think lunch time."]},
	{"when": {"weekday": 1, "hour": [6, 11]}, "say": ["monday. bleh.", "it's monday. be gentle."]},
	{"when": {"weekday": 5, "hour": [15, 23]}, "say": ["friday!! wobble time."]},
	{"when": {"weekday": 0}, "say": ["sunday. let's do nothing. together."]},
	{"when": {"season": "winter"}, "say": ["cold. stay.", "i want to be a little warmer."]},
	{"when": {"season": "summer"}, "say": ["too warm. i am melting. more than usual."]},
	{"when": {"season": "autumn"}, "say": ["leaves are falling somewhere. i can feel it."]},
	{"when": {"season": "spring"}, "say": ["something is blooming. maybe me."]},
	{"when": {"birthday": true}, "say": ["it's my birthday!! i am {day} days old!!"]},

	# needs
	{"when": {"hunger_below": 25}, "say": ["food? food. food?", "my tummy is talking.", "i would eat a crumb. any crumb."]},
	{"when": {"energy_below": 20}, "say": ["so... sleepy...", "my eyes are heavy."]},
	{"when": {"mood_below": 30}, "say": ["...", "hm.", "nobody plays with me."]},
	{"when": {"mood_above": 80}, "say": ["i like it here.", "you're my favorite.", "*happy wobble*"]},

	# coming back
	{"when": {"returning": true}, "say": ["oh. you're back.", "hi again!"]},
	{"when": {"returning": true, "away_min": 180}, "say": ["you were gone {away}. i counted.", "{away}! where were you!"]},
	{"when": {"returning": true, "away_min": 180, "hunger_below": 30}, "say": ["you were gone {away}. i'm starving."]},
	{"when": {"returning": true, "night": true}, "say": ["back so late?"]},

	# after you do something
	{"when": {"after": "feed"}, "say": ["nom.", "tasty.", "*crunch*"]},
	{"when": {"after": "feed", "hunger_below": 30}, "say": ["finally. nom nom nom."]},
	{"when": {"after": "play"}, "say": ["again! again!", "wheee", "i win. i always win."]},
	{"when": {"after": "pat"}, "say": ["hehe.", "*purr*? i don't know how to purr."]},
	{"when": {"after": "wake"}, "say": ["...i'm up. i'm up."]},
	{"when": {"after": "wake", "night": true}, "say": ["it's the middle of the night.", "why. why would you."]},
	{"when": {"after": "woke"}, "say": ["good morning!", "*yawn*. hello."]},
	{"when": {"after": "sleep"}, "say": ["night night.", "zz-"]},

	# anytime
	{"when": {}, "say": ["blub.", "hi.", "*wobbles*", "what are you doing.", "i am round.", "i'm {name}. hello.", "it's {weekday}, i think."]},
	{"when": {"stage_min": 2}, "say": ["i've been alive {day} days.", "do you think i'm getting bigger."]},

	# what it grew into
	{"when": {"form": "pudding"}, "say": ["is it snack time. it's always snack time.", "i jiggle when i walk."]},
	{"when": {"form": "spiky"}, "say": ["let's run around! i'm fast!", "careful. pointy."]},
	{"when": {"form": "cuddle"}, "say": ["come closer. closer.", "a pat would be nice. just saying."]},
	{"when": {"form": "owl"}, "say": ["the night is the best part.", "hoo."]},
	{"when": {"form": "owl", "night": true}, "say": ["finally. night. our time."]},
	{"when": {"form": "gloom"}, "say": ["it's fine. everything is fine.", "you could visit more.", "..."]},
	{"when": {"form": "chonk"}, "say": ["i am round and i am proud.", "the floor creaks for me."]},
]

const REFUSALS := {
	"full": ["i'm full.", "no more. i'll pop."],
	"asleep": ["zzz..."],
	"grumpy": ["no. hungry first.", "food. then fun."],
	"tired": ["too tired...", "later. sleepy."],
	"not_sleepy": ["i'm not sleepy!", "no bed. not yet."],
}


static func refusal(reason: String, pet: Pet) -> String:
	if not REFUSALS.has(reason):
		return ""
	return _fill(REFUSALS[reason].pick_random(), {}, pet)


static func pick(ctx: Dictionary, pet: Pet, recent: Array) -> String:
	var pool: Array = []
	var weights: Array = []
	for entry in LIST:
		if not matches(entry.when, ctx, pet):
			continue
		var w: float = 1.0 + entry.when.size() * 1.5
		for line in entry.say:
			if recent.has(line):
				continue
			pool.append(line)
			weights.append(w)
	if pool.is_empty():
		return ""
	var total := 0.0
	for w in weights:
		total += w
	var roll := randf() * total
	for i in pool.size():
		roll -= weights[i]
		if roll <= 0.0:
			return _fill(pool[i], ctx, pet)
	return _fill(pool[-1], ctx, pet)


static func matches(when: Dictionary, ctx: Dictionary, pet: Pet) -> bool:
	# Event lines need their event; filler stays quiet during an event so the
	# reply is about what just happened.
	if ctx.has("after") != when.has("after") or ctx.get("returning", false) != when.get("returning", false):
		return false
	for k in when:
		var v = when[k]
		match k:
			"hour":
				var h: int = ctx.hour
				if v[0] <= v[1]:
					if h < v[0] or h > v[1]:
						return false
				elif h < v[0] and h > v[1]:
					return false
			"weekday", "season", "month", "night", "birthday", "after", "returning":
				if ctx.get(k) != v:
					return false
			"hunger_below":
				if pet.hunger >= v: return false
			"energy_below":
				if pet.energy >= v: return false
			"mood_below":
				if pet.mood >= v: return false
			"mood_above":
				if pet.mood <= v: return false
			"stage_min":
				if pet.stage() < v: return false
			"form":
				if pet.form != v: return false
			"away_min":
				if float(ctx.get("away", 0.0)) < v * 60.0: return false
	return true


static func _fill(line: String, ctx: Dictionary, pet: Pet) -> String:
	var now := Clock.now()
	return line.format({
		"name": pet.name,
		"away": Clock.fmt_span(float(ctx.get("away", 0.0))),
		"day": pet.age_days(now),
		"weekday": Clock.WEEKDAYS[Clock.at(now).weekday],
	})
