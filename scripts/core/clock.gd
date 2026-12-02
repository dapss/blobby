# Real-world time as the pet sees it: local hour, weekday, season, birthday.
# Everything takes a unix time so the offline catch-up can ask "what time
# was it then?" for each step.
class_name Clock
extends RefCounted

const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const WEEKDAYS := ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
const NIGHT_START := 22     # bedtime
const NIGHT_END := 7        # wake-up time

static var hemisphere := "north"   # north | south | off (no seasons)


static func now() -> float:
	return Time.get_unix_time_from_system()


# Seconds to add to UTC to get local time.
static func _bias_seconds() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


static func at(unix: float) -> Dictionary:
	var d := Time.get_datetime_dict_from_unix_time(int(unix) + _bias_seconds())
	var hour: int = d.hour
	return {
		"unix": unix,
		"year": d.year, "month": d.month, "day": d.day,
		"hour": hour, "minute": d.minute,
		"weekday": d.weekday,   # 0 = sunday
		"night": hour >= NIGHT_START or hour < NIGHT_END,
		"season": season(d.month),
	}


static func season(month: int) -> String:
	if hemisphere == "off":
		return ""
	var s := ""
	match month:
		12, 1, 2: s = "winter"
		3, 4, 5: s = "spring"
		6, 7, 8: s = "summer"
		_: s = "autumn"
	if hemisphere == "south":
		s = {"winter": "summer", "summer": "winter", "spring": "autumn", "autumn": "spring"}[s]
	return s


static func is_birthday(now_t: Dictionary, born_unix: float) -> bool:
	var b := at(born_unix)
	return b.month == now_t.month and b.day == now_t.day and b.year != now_t.year


# "3h 20m", "2 days", "45s"
static func fmt_span(secs: float) -> String:
	var s := int(secs)
	if s < 60:
		return "%ds" % s
	if s < 3600:
		return "%dm" % (s / 60)
	if s < 86400:
		var m := (s % 3600) / 60
		return "%dh" % (s / 3600) if m == 0 else "%dh %dm" % [s / 3600, m]
	var days := s / 86400
	return "1 day" if days == 1 else "%d days" % days
