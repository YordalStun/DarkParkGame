extends Node
## In-game time for the night shift. Missions can hook into minute_changed.

signal minute_changed(hour: int, minute: int)
signal shift_ended   ## the clock reached 07:00 and stopped

const FIRST_NIGHT := {"year": 1989, "month": 10, "day": 13, "hour": 12}   ## night one: Friday 13 October 1989

## Game minutes that pass per real second. 0.5 = an 8 hour shift takes 16 minutes.
@export var time_scale := 0.5
var running := false   ## stopped until the night starts (not on the title screen or while loading)
var shift_over := false
const SHIFT_END := 7.0 * 60.0

var _minutes := 23.0 * 60.0 + 4.0  # 23:04
var _last_whole := -1


func _process(delta: float) -> void:
	if not running:
		return
	_minutes = fmod(_minutes + delta * time_scale, 24.0 * 60.0)
	if _minutes >= SHIFT_END and _minutes < 12.0 * 60.0:
		# 07:00: the shift is over. The clock stops here for the rest of the story.
		_minutes = SHIFT_END
		running = false
		shift_over = true
		minute_changed.emit(7, 0)
		shift_ended.emit()
		return
	var whole := int(_minutes)
	if whole != _last_whole:
		_last_whole = whole
		minute_changed.emit(hour(), minute())


## The start of a night: 23:04, and stopped. main.gd sets it going once you're in the booth.
func reset() -> void:
	set_time(23, 4)
	shift_over = false
	running = false


func set_time(h: int, m: int) -> void:
	_minutes = h * 60.0 + m


## Testing menu: jump on to a time later tonight. The clock never goes back (half the night has already
## happened by then) and never starts again once the shift's over. False if it's already past that.
func skip_to(h: int, m: int) -> bool:
	var want := h * 60.0 + m
	if shift_over or _into(want) <= _into(_minutes):
		return false
	_minutes = want
	return true


## Minutes since midday, so that 23:04 comes before 07:00.
func _into(minutes: float) -> float:
	return fposmod(minutes - 12.0 * 60.0, 24.0 * 60.0)


func hour() -> int:
	return int(_minutes / 60.0) % 24


func minute() -> int:
	return int(_minutes) % 60


## Fractional hours (0..24), handy for clock hands.
func hours_f() -> float:
	return _minutes / 60.0


func time_text() -> String:
	return "%02d:%02d" % [hour(), minute()]


## Today's date on the clock: the night's own date until midnight, then the next day.
func today() -> Dictionary:
	return _day(SaveGame.night() - 1 + (1 if _minutes < 12.0 * 60.0 else 0))


## The date the shift started on (what tonight's list is headed), whatever the time is now.
func tonight() -> Dictionary:
	return _day(SaveGame.night() - 1)


func _day(add: int) -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_dict(FIRST_NIGHT) + add * 86400)


## "FRI 13-OCT-1989", as the computers write it.
func date_text(d := {}) -> String:
	if d.is_empty():
		d = today()
	return "%s %d-%s-%d" % [["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"][d.weekday], d.day,
		["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"][d.month - 1], d.year]


## "13-10-89", as the CCTV recorder stamps it.
func date_short() -> String:
	var d := today()
	return "%02d-%02d-%02d" % [d.day, d.month, d.year % 100]
