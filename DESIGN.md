# blobby: architecture sketch

A desktop ASCII virtual pet, Fishy's younger sibling. Godot 4.7, GL Compatibility,
the same transparent, always-on-top widget window as Fishy.

## Lessons carried over from Fishy

- **Split it up early.** Fishy's `main.gd` (3,600 lines) and `tank.gd` (2,500 lines)
  hold everything. Blobby gets one small autoload for state and one script per system,
  so the UI never has to reach through `main`.
- **One simulation for online and offline.** Fishy has a separate `_offline_earnings()`
  that has to copy the live rules by hand. Blobby runs the *same* `simulate(seconds)`
  for a live tick and for "you were away 9 hours", so the two can't drift apart.
- **A save version with migrations** instead of `_save_predates_x` flags.
- **Copy as-is:** `settings.gd`, `updater.gd`, `changelog.gd`, `audio.gd`, the backup
  code, the tray/widget/autostart code, the season and holiday tables, `retro.gdshader`.

## Folder layout

```
blobby/
  project.godot           autoload: Game = res://scripts/core/game.gd
  main.tscn               Main (Control) -> main.gd: window, layout, wires UI to Game
  scripts/
    core/
      game.gd             autoload: owns Pet, Room, Diary, Vocab; ticks; signal bus
      sim.gd              simulate(seconds): the only place time moves the world
      save.gd             load/save/migrate JSON, backups
      clock.gd            hour, weekday, night, season, holidays, birthday
      settings.gd         (from Fishy)
    pet/
      pet.gd              stats, state machine (idle/eat/sleep/play/nest/sulk)
      forms.gd            DATA: every evolution form, its ASCII frames and needs
      evolution.gd        picks the next form from how the pet was raised
      remarks.gd          DATA + picker: "it's 3am. why are we awake."
    world/
      room.gd             char grid, items, the nest
      room_view.gd        draws room + pet with draw_char (Fishy's tank drawing)
    life/
      diary.gd            "while you were away" entries
      vocab.gd            words it learned from you
    minigames/
      minigame.gd         base: start(), finished(result) signal
      catch.gd            catch falling characters
      typing.gd           type the falling words (teaches vocab)
      rps.gd              rock-paper-scissors with moods
    crossover/
      fishy_link.gd       reads Fishy's save (read-only)
    ui/                   cards, stat bars, talk box, blobdex, share card
    updater.gd  changelog.gd  audio.gd     (from Fishy)
```

## Core loop: `game.gd` and `sim.gd`

```gdscript
# core/game.gd (autoload "Game")
extends Node

signal said(text: String)          # pet speech bubble
signal form_changed(form_id: String)
signal stats_changed

var pet := Pet.new()
var room := Room.new()
var diary := Diary.new()
var vocab := Vocab.new()
var created := 0.0                 # unix time of first launch = birthday
var _acc := 0.0

func _process(dt: float) -> void:
	_acc += dt
	if _acc >= 1.0:                # the world ticks once a second
		Sim.simulate(self, _acc, false)
		_acc = 0.0
```

```gdscript
# core/sim.gd
const STEP := 60.0                 # offline catch-up runs in 1-minute steps
const OFFLINE_CAP := 3 * 86400.0   # count at most 3 days away

static func simulate(g, seconds: float, offline: bool) -> void:
	seconds = minf(seconds, OFFLINE_CAP)
	var t := Time.get_unix_time_from_system() - seconds
	while seconds > 0.0:
		var dt := minf(seconds, STEP)
		t += dt
		var now := Clock.at(t)     # the hour/season *at that moment*, so it sleeps at night while you're away
		g.pet.tick(dt, now)
		g.room.tick(dt, g.pet, now)
		Evolution.check(g, now)
		if offline:
			g.diary.maybe_write(g, now)   # only notable things, see Diary
		seconds -= dt
```

With live ticks of 1 s, a 3-day catch-up is 4,320 steps. That's fast enough to run at load with no loading bar.

## Pet: `pet.gd`

Three visible stats, 0–100: **hunger** (100 = full), **mood**, **energy**.

| Stat | Drains | Refills |
|---|---|---|
| hunger | ~4/h | feeding (+30) |
| mood | faster when hungry, tired or the room is messy | playing, talking, minigames, a tidy nest |
| energy | ~5/h awake, double while playing | sleeping (auto at real night, or tucked in) |

**Soft neglect: it never dies.** At 0 a stat gives a state, not a death:
hunger 0 → *grumpy* (refuses to play), energy 0 → *naps anywhere*, mood 0 → *sulks in a corner*
and stops building its nest. An optional **hardcore** setting (off by default) lets it
run away after 2 days at 0. It leaves a note and comes back if you put food out.

Hidden **care counters** feed evolution. They're totals since the last stage-up:

```gdscript
var care := {"fed": 0, "played": 0, "talked": 0, "cleaned": 0,
	"night_owl": 0.0,   # minutes you were with it between 00:00 and 05:00
	"neglect": 0.0}     # minutes with any stat at 0
```

State machine: `idle → wander | nest | eat | sleep | play | sulk`, chosen each few seconds
from stats + clock. Each state maps to a frame set in `forms.gd`.

## Evolution: `forms.gd` and `evolution.gd`

Stages by real age: **egg** (first 10 min) → **blob** (day 1) → **teen** (day 3) → **adult** (day 7).

At each stage-up, every form for the next stage gets a score from the care-counter
*ratios* (so a short session doesn't count less than a long one), and the best one wins.
Ties are broken by a seed made from the birthday, so two players who raise their pets the same way can still get different forms.

```gdscript
# pet/forms.gd: pure data, easy to add to
const FORMS := {
	"blob":   {"stage": 1, "needs": {},
		"frames": {"idle": ["( o.o )", "( o.o)~"], "happy": ["( ^o^ )"], "sad": ["( ;.; )"],
		           "sleep": ["( -.- ) z"], "eat": ["( o~o )"]}},
	"pudding":{"stage": 2, "needs": {"fed": 0.5},              "frames": {"idle": ["(  o  )"]}},
	"spiky":  {"stage": 2, "needs": {"played": 0.5},           "frames": {"idle": ["\\(^o^)/"]}},
	"chatty": {"stage": 2, "needs": {"talked": 0.4},           "frames": {"idle": ["( o.o )>"]}},
	"owl":    {"stage": 3, "needs": {"night_owl": 0.3},        "frames": {"idle": ["{ O,O }"]}},
	"gloom":  {"stage": 3, "needs": {"neglect": 0.3},          "frames": {"idle": ["( ._. )"]}},
	# ... 3-4 forms per stage keeps it collectable without drowning you in art
}
```

**Blobdex:** every form you've reached is saved and listed (like Fishy's fishdex).
**Share:** a button copies the pet as a text block with `DisplayServer.clipboard_set()`:

```
  \(^o^)/   spiky blobby "Mochi"
  day 12 · 3 forms found · knows 41 words
```

## Room and nest: `room.gd`

The room is a character grid, about 48 × 14, saved as an array of strings.
Items are single characters with a type:

| char | item | from |
|---|---|---|
| `.` | crumbs | eating; counts as mess |
| `~` | string | toys you give it |
| `*` | shiny | rare find, minigame prize |
| `#` | stuff | it drags things together |
| `,` | leaf | autumn, blows in |
| `*` (white) | snow | December, settles on the floor |

**Nesting:** when its mood is above 40 and it's idle, the pet walks to an item, picks it
up and drops it next to its **nest spot**, a corner it picks the first day.
After weeks the room shows how you treated it: a tidy happy pet has a neat pile,
a sulky one scatters things. The player doesn't place items in the room. You give
them and Blobby decides where they go.

`room_view.gd` draws the grid and the pet with `draw_char` the same way `tank.gd` does,
including Fishy's glyph-texture shortcut for large layers.

## Clock and remarks: `clock.gd` and `remarks.gd`

`Clock.at(unix)` returns `{hour, weekday, month, day, night, season, holiday, birthday}`.
Seasons and holidays come from Fishy's tables, using the same north/south/off setting.
The **birthday** is the date of `Game.created`. That day the room gets a `iii` cake,
it wears a party hat `<`, and a diary entry is written.

Remarks are data with conditions. A picker chooses one at random among those that match,
with a cooldown so it doesn't repeat itself:

```gdscript
const REMARKS := [
	{"when": {"hour": [2, 4]},          "say": ["it's 3am. why are we awake.", "shh. the moon is working."]},
	{"when": {"weekday": 1, "hour": [6, 10]}, "say": ["monday. bleh."]},
	{"when": {"away_min": 600},         "say": ["you were gone {away}. i counted."]},
	{"when": {"season": "winter"},      "say": ["cold. stay."]},
	{"when": {"hunger_below": 20},      "say": ["food? food. food?"]},
]
```

## Diary: `diary.gd`

During offline steps, `maybe_write` adds an entry only when something notable happens:
it fell asleep, woke up, a stat hit 0, it moved an item to the nest, it found a
shiny, it evolved, it snowed. It writes at most about 8 entries per absence and merges
repeats ("napped 3 times"). The entries are shown as Fishy's "While you were away"
card, but written in the pet's voice:

```
02:14  fell asleep on the string.
07:40  ate a crumb from yesterday. regretted it.
11:02  dragged the shiny to the nest. it's mine now.
```

Templates can drop in a learned word: `"thought about {word} for a while."`

## Vocab: `vocab.gd`

- **It only learns from the game's own talk box.** It never reads keystrokes from
  other apps, because that would make it a keylogger.
- Typed text is split into lowercase words, 2–12 letters each. Every word gets a count,
  and it's *learned* once you've used it 3 times.
- Speech mixes its own sounds with learned words: `"blub {w}"`, `"{w}? {w}!"`,
  `"{w} {w} {w}"`. Words you use more come up more often.
- It keeps up to 200 words and forgets the least used. Settings has a
  "forget a word" list so the player can remove words they don't want repeated.
- `talked` care counter += 1 per message, so it feeds evolution too.

## Minigames

Each minigame extends `minigame.gd` with `start(pet)` and a `finished(result: Dictionary)`
signal. `Game` applies the result: mood up, energy down, a chance of a `*`.

- **catch:** characters fall and Blobby moves left and right to catch them. Good characters are food, `x` makes it sad.
- **typing:** the falling words come from *its* vocab. Typing one in time teaches it a little better (+1 count).
- **rps:** it picks rock, paper or scissors, and its face gives a hint about its choice depending on its mood. A grumpy Blobby cheats.

## Fishy crossover: `fishy_link.gd`

Neither project sets a custom user dir, so both saves sit next to each other under
Godot's `app_userdata`:

```gdscript
static func fishy_save_path() -> String:
	# .../Godot/app_userdata/blobby  ->  .../Godot/app_userdata/fishy/fishy_save.json
	return OS.get_user_data_dir().get_base_dir().path_join("fishy/fishy_save.json")

static func fishy_friends() -> Array:
	var path := fishy_save_path()
	if not FileAccess.file_exists(path):
		return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(d) != TYPE_DICTIONARY:
		return []
	var out := []
	for f in d.get("fish", []):     # entries look like {"s": species, "n": nickname, ...}
		if not f.has("dead"):
			out.append({"species": f.get("s", ""), "name": f.get("n", "")})
	return out
```

It's **read-only**, so Blobby never writes to Fishy's save. Uses: a "fish friend" visits
in a `~~~` bowl now and then, named after one of your real fish. It gives one
Fishy-only form, *"fishblob"* `( °)>< `, and a remark: "{fishname} says hi."
If the file is missing or unreadable, the feature just doesn't show up.

## Save: `save.gd`

`user://blobby_save.json` holds `{"v": 1, "time", "created", "pet", "care", "form",
"dex", "room": [...rows], "diary", "vocab", "settings_seen"}`.
`migrate(d)` runs steps `1→2→3…` in order, so old saves keep working
without flags. Backups and autosave intervals work the same as in Fishy.

## Milestones

| Version | Scope |
|---|---|
| 0.1 | Window, pet with 3 stats, `simulate`, save/load + offline, clock remarks, one form chain |
| 0.2 | Evolution with 3–4 forms per stage, Blobdex, share card |
| 0.3 | Room grid, items, nesting |
| 0.4 | Diary for time away |
| 0.5 | Talk box and vocab, typing minigame |
| 0.6 | Catch and RPS minigames, seasons, birthday |
| 0.7 | Fishy crossover, installer and updater (from Fishy) |
