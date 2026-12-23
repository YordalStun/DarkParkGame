extends Node
## Save slots. The game saves between nights: when you press NEXT NIGHT on the end-of-shift
## screen, the slot gets the next night's number, the coins you have left, the bills you
## skipped and a line of history. Quitting part-way through a night restarts that night, and so does
## being caught: everything that night changed (the crate, what you bought, sold or found out) goes
## back to how it was at 23:04, coins included. Only what's in KEPT carries on.
##
## Files: user://save_1.cfg .. save_3.cfg. (An old user://progress.cfg becomes slot 1.)

const SLOTS := 3
const START_COINS := 8
## Survival (single player): each bill is a meter of METER_MAX nights. Paying it fills it;
## skipping it costs one. A meter at 0 is game over (evicted / starving / ill from the cold).
const METER_MAX := 3
const BILL_COST := {"rent": 2, "food": 1, "heat": 1}   ## 4 a day: the 8-coin bank covers two days
## Reports to Dale: 5 = suspicious, 7 = last warning, 10 = fired. One is forgiven every 2 nights.
const REPORTS_SUSPICIOUS := 5
const REPORTS_WARNING := 7
const REPORTS_FIRED := 10
## Risk (hacking and stealing), 0-100: 100 = caught. Drops 20 a day.
const RISK_DECAY := 20

var slot := 0               ## the slot being played (1..3), 0 = none chosen yet
var data := {}              ## the current slot's contents (see _blank)
var skip_title := false     ## going straight into the next night (no title screen)
var guest := false          ## a friend in someone else's co-op game: nothing is saved (the host's save counts)
var _dusk := {}             ## the slot as it was when tonight began ({} = no night running)
## What a night started again doesn't undo: Dale's complaints, the guide tips you've seen, playing time.
const KEPT := ["reports", "tips", "playtime", "started", "saved", "coop_unlocked"]

const COOP_NIGHT := 3       ## co-op starts on night three (it unlocks when night two is finished)


func _ready() -> void:
	_migrate_old_progress()


func _path(n: int) -> String:
	return "user://save_%d.cfg" % n


func _blank() -> Dictionary:
	return {"night": 1, "coins": START_COINS, "skipped": {}, "history": [], "upgrades": {},
		"meters": {"rent": METER_MAX, "food": METER_MAX, "heat": METER_MAX}, "reports": 0, "risk": 0,
		"started": Time.get_datetime_string_from_system(false, true),
		"saved": Time.get_datetime_string_from_system(false, true), "playtime": 0.0, "coop_unlocked": false}


## What's in a slot (or {} if it's empty), for the title screen.
func peek(n: int) -> Dictionary:
	return _read(_path(n))


func _read(path: String) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return {}
	var d := _blank()
	for k in d:
		d[k] = cfg.get_value("save", k, d[k])
	# Everything else in the file too (the crate, story progress, tips seen...), not just the basics.
	if cfg.has_section("save"):
		for k in cfg.get_section_keys("save"):
			if not d.has(k):
				d[k] = cfg.get_value("save", k)
	return d


func exists(n: int) -> bool:
	return FileAccess.file_exists(_path(n))


## The most recently saved slot (for CONTINUE), or 0.
func latest() -> int:
	var best := 0
	var best_t := ""
	for n in range(1, SLOTS + 1):
		var d := peek(n)
		if not d.is_empty() and str(d.saved) > best_t:
			best_t = str(d.saved)
			best = n
	return best


## `fresh`: picked on the title screen, so nothing of the slot's old game is wanted. (After being evicted or
## fired it isn't: if that happened while testing, your own save can still be put back.)
func new_game(n: int, fresh := true) -> void:
	guest = false
	_dusk = {}
	slot = n
	data = _blank()
	_write()
	if fresh:
		_drop_copy(n)


## MULTIPLAYER on the title screen for someone who hasn't unlocked co-op yet: a fresh game that starts
## straight on night three, with co-op unlocked (their other slots are left alone).
func new_coop_game(n: int) -> void:
	new_game(n)
	data.night = COOP_NIGHT
	data.coop_unlocked = true
	_write()


## Co-op is open in this save (night two is done).
func coop_ready(d: Dictionary) -> bool:
	return not d.is_empty() and (bool(d.get("coop_unlocked", false)) or int(d.get("night", 1)) >= COOP_NIGHT)


## Any save slot with co-op unlocked.
func any_coop_unlocked() -> bool:
	for n in range(1, SLOTS + 1):
		if coop_ready(peek(n)):
			return true
	return false


## A friend joining someone else's game: play that night in memory only. Nothing is written.
func start_guest(night_: int, coins_: int) -> void:
	guest = true
	slot = 0
	_dusk = {}
	data = _blank()
	data.night = night_
	data.coins = coins_
	data.coop_unlocked = true


func load_slot(n: int) -> bool:
	var d := peek(n)
	if d.is_empty():
		return false
	guest = false
	slot = n
	data = d
	_dusk = {}
	return true


func delete_slot(n: int) -> void:
	if exists(n):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path(n)))
	_drop_copy(n)


## No slot picked (testing runs, screenshots): play in slot 1 without touching other slots.
func ensure_slot() -> void:
	if slot == 0 and not guest:
		if not load_slot(1):
			new_game(1)


## The night starts: from here until finish_night() the file on disk stays as it is now (see KEPT).
func begin_night() -> void:
	_dusk = data.duplicate(true)


## The night has to be played again (caught, quota missed): everything goes back to how it began.
func undo_night() -> void:
	if not _dusk.is_empty():
		data = _as_it_was()
		_dusk = {}


func _as_it_was() -> Dictionary:
	var out: Dictionary = _dusk.duplicate(true)
	for k in KEPT:
		if data.has(k):
			out[k] = data[k]
	return out


func night() -> int:
	return int(data.get("night", 1))


func coins() -> int:
	return int(data.get("coins", START_COINS))


## Guide tips already shown in this save (so each appears once).
func tip_seen(id: String) -> bool:
	return bool((data.get("tips", {}) as Dictionary).get(id, false))


func mark_tip(id: String) -> void:
	var t: Dictionary = data.get("tips", {})
	t[id] = true
	data["tips"] = t
	if slot != 0:
		_write()


## Upgrades bought on the end-of-shift screen (e.g. "vehicle_log").
func has_upgrade(id: String) -> bool:
	return bool((data.get("upgrades", {}) as Dictionary).get(id, false))


func add_upgrade(id: String) -> void:
	ensure_slot()
	var u: Dictionary = data.get("upgrades", {})
	u[id] = true
	data["upgrades"] = u


func remove_upgrade(id: String) -> void:
	var u: Dictionary = data.get("upgrades", {})
	u.erase(id)
	data["upgrades"] = u
	if slot != 0:
		_write()


## Story progress kept between nights (the dealer note, Baxter's deal, the second hut...).
func story(key: String, default = false):
	return (data.get("story", {}) as Dictionary).get(key, default)


func set_story(key: String, value = true) -> void:
	var st: Dictionary = data.get("story", {})
	st[key] = value
	data["story"] = st
	if slot != 0:
		_write()


func meters() -> Dictionary:
	var m: Dictionary = data.get("meters", {})
	for k in BILL_COST:
		if not m.has(k):
			m[k] = METER_MAX
	data["meters"] = m
	return m


func reports() -> int:
	return int(data.get("reports", 0))


func risk() -> int:
	return int(data.get("risk", 0))


## The storage crate in the hut (night three on): up to CRATE_SIZE item ids, kept between nights.
const CRATE_SIZE := 10


func stash() -> Array:
	return data.get("stash", [])


func set_stash(ids: Array) -> void:
	data["stash"] = ids.slice(0, CRATE_SIZE)   # (spaces are checked by the crate; this is a backstop)
	if slot != 0:
		_write()


## The second box, in the old hut at the back of the lot (once you've broken in). Same size.
func hut_stash() -> Array:
	return data.get("hut_stash", [])


func set_hut_stash(ids: Array) -> void:
	data["hut_stash"] = ids.slice(0, CRATE_SIZE)
	if slot != 0:
		_write()


func crate_hidden() -> bool:
	return bool(data.get("crate_hidden", false))


func set_crate_hidden(h: bool) -> void:
	data["crate_hidden"] = h
	if slot != 0:
		_write()


## A customer complained to Dale (saved straight away).
func add_report() -> int:
	data["reports"] = reports() + 1
	if slot != 0:
		_write()
	return reports()


## The meters after tonight's bills: paid ones refill, skipped ones drop by one.
static func meters_after(now: Dictionary, paid: Dictionary) -> Dictionary:
	var out := {}
	for k in BILL_COST:
		out[k] = METER_MAX if paid.get(k, true) else maxi(0, int(now.get(k, METER_MAX)) - 1)
	return out


## End of a night: record it and move on to the next one.
func finish_night(coins_left: int, wages: int, skipped_bills: Array, risk_now := -1) -> void:
	ensure_slot()
	var paid := {}
	for k in BILL_COST:
		paid[k] = not skipped_bills.has(k.capitalize())
	data["meters"] = meters_after(meters(), paid)
	if risk_now >= 0:
		data["risk"] = maxi(0, risk_now - RISK_DECAY)
	if night() % 2 == 0 and reports() > 0:
		data["reports"] = reports() - 1   # forgiveness: one report every two nights
	var h: Array = data.history
	h.append({"night": night(), "wages": wages, "coins": coins_left, "skipped": skipped_bills})
	var sk: Dictionary = data.skipped
	for b in skipped_bills:
		sk[b] = int(sk.get(b, 0)) + 1
	data.coins = coins_left
	data.night = night() + 1
	_dusk = {}
	_write()


## Testing menu / broke: set the coins or night directly (everything else stays as it is right now).
func set_progress(coins_: int, night_: int) -> void:
	ensure_slot()
	_dusk = {}
	data.coins = coins_
	data.night = night_
	_write()


# ------------------------------------------------------------------ the testing menu
## The testing menu can jump between nights, hand out items and end the night early. Before it does any of
## that for the first time, the save as it was at the start of tonight is put to one side
## (user://save_N_before_testing.cfg), and "Put my save back" brings it back whenever you've finished.
func _copy_path(n: int) -> String:
	return "user://save_%d_before_testing.cfg" % n


func _drop_copy(n: int) -> void:
	if FileAccess.file_exists(_copy_path(n)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_copy_path(n)))


func keep_copy() -> void:
	if guest or slot == 0 or FileAccess.file_exists(_copy_path(slot)):
		return   # (already testing: the first copy is the one worth having)
	_save_as(_copy_path(slot), data if _dusk.is_empty() else _as_it_was())


## The save put aside by keep_copy(), or {} if there isn't one.
func copy_kept() -> Dictionary:
	if guest or slot == 0:
		return {}
	return _read(_copy_path(slot))


## Everything back to how it was before testing. False if nothing was put aside.
func put_copy_back() -> bool:
	var d := copy_kept()
	if d.is_empty():
		return false
	data = d
	_dusk = {}
	_write()
	_drop_copy(slot)
	return true


## Go to night `n` and leave the save making sense there. Forwards: you take what you've got with you (and
## `coins_`). Back (or tonight again): tonight never happened, nor did any night from `n` on. Everything the
## story keeps (Baxter, the old hut, what's in the crate...) starts on night three, so going back that far or
## further clears it all away.
func jump_to(n: int, coins_: int) -> void:
	ensure_slot()
	if n <= night():
		var was: Dictionary = data if _dusk.is_empty() else _as_it_was()
		coins_ = int(was.get("coins", coins_))
		data = was.duplicate(true)
	if n < night():
		data["history"] = (data.get("history", []) as Array).filter(func(h): return int(h.get("night", 0)) < n)
		if n <= COOP_NIGHT:
			var kept := {}
			for u in ["vehicle_log", "boot_wedge"]:   # (sold on the end-of-night screen, so you can have them from night two)
				if n > 1 and has_upgrade(u):
					kept[u] = true
			data["upgrades"] = kept
			for k in ["story", "stash", "hut_stash", "crate_hidden"]:
				data.erase(k)
			data["risk"] = 0
			data["reports"] = 0
		elif int(story("pick_lock_night", 0)) >= n:
			(data["story"] as Dictionary)["pick_lock_night"] = n - 1
	_dusk = {}
	data.coins = coins_
	data.night = n
	_write()


## Back to a brand new night one (co-op stays unlocked if it was).
func start_over() -> void:
	ensure_slot()
	var had := bool(data.get("coop_unlocked", false)) or night() >= COOP_NIGHT
	_dusk = {}
	data = _blank()
	data.coop_unlocked = had
	_write()


func _process(delta: float) -> void:
	if slot != 0 and not get_tree().paused:
		data["playtime"] = float(data.get("playtime", 0.0)) + delta


func _write() -> void:
	if guest or slot == 0:
		return
	data.saved = Time.get_datetime_string_from_system(false, true)
	_save_as(_path(slot), data if _dusk.is_empty() else _as_it_was())


func _save_as(path: String, what: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for k in what:
		cfg.set_value("save", k, what[k])
	cfg.save(path)


func _migrate_old_progress() -> void:
	var old := "user://progress.cfg"
	if not FileAccess.file_exists(old) or exists(1):
		return
	var cfg := ConfigFile.new()
	if cfg.load(old) == OK:
		slot = 1
		data = _blank()
		data.coins = int(cfg.get_value("career", "coins", START_COINS))
		data.night = int(cfg.get_value("career", "night", 1))
		_write()
		slot = 0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(old))
