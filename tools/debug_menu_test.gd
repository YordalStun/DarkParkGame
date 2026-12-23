extends SceneTree
## Presses the testing menu's buttons (F12) at the worst moments: the phone ringing, half way through a
## call, someone at the window, cars on the move, clocking out, twice in a row. Then it checks that the
## night still goes all the way to its end screen, that nobody turned up twice, that the clock never ran
## backwards and that the save makes sense.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/debug_menu_test.gd            # everything (long)
##   ... -s tools/debug_menu_test.gd -- --part=moments   (or save, jumps, story, monkey; --seed=N)
## (The throwaway HOME keeps your own save slots out of it.)

## The bot that plays the night (autoplay.gd), minus the part that quits the game when it's over. Made while
## running: this script is read before the game's autoloads exist, and the bot needs them.
const PLAYER := """extends "res://scripts/story/autoplay.gd"
var over := ""
func _finish(ok: bool, why: String) -> void:
	if over == "":
		over = "done" if ok else "STUCK " + why
		_finished = true
"""
var _player: GDScript

var _bad := 0
var main: Node
var story
var world
var hud
var sg: Node
var clock: Node
var bot
var _said := ""


func check(what: String, cond: bool, info = "") -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  -> " + str(info.call() if info is Callable else info)))
	if not cond:
		_bad += 1


func until(cond: Callable, seconds := 60.0) -> bool:
	var left := seconds
	while left > 0.0:
		if cond.call():
			return true
		await process_frame
		left -= root.get_process_delta_time()
	return bool(cond.call())


func pause(seconds: float) -> void:
	await until(func(): return false, seconds)


## The game on night `n`, started the way a player starts it. `with`: things already in the save.
func load_night(n: int, with := {}, keep_save := false) -> void:
	if main:
		main.queue_free()
		await process_frame
		await process_frame
	if not keep_save:
		sg.new_game(1)
		for k in with:
			sg.data[k] = with[k]
		sg.set_progress(8, n)
	sg.skip_title = true
	clock.reset()
	paused = false
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _ready_to_go()


## Waits for the scene (loaded by us, or by the game restarting the night).
func _ready_to_go() -> void:
	bot = null
	while true:
		main = current_scene
		if is_instance_valid(main) and not main.is_queued_for_deletion() and main.get("story") != null and main._loaded and main.story.started:
			break
		await process_frame
	story = main.story
	world = main.world
	hud = main.hud


## The game's restarting the night: waits for the new scene.
func _new_scene() -> void:
	var old: int = main.get_instance_id()
	await until(func(): return current_scene != null and current_scene.get_instance_id() != old, 5.0)
	await _ready_to_go()


func player(mode := "perfect") -> void:
	if _player == null:
		_player = GDScript.new()
		_player.source_code = PLAYER
		_player.reload()
	bot = _player.new()
	main.add_child(bot)
	bot.setup(story, world, hud, main.inspect, mode)


## Presses a button and returns the notice it put up.
func press(id: String) -> String:
	hud._note.text = ""
	main._on_test(id)
	return hud._note.text


func screens() -> int:
	return story.get_children().filter(func(c): return c.get_script() and str(c.get_script().resource_path).ends_with("end_screen.gd")).size()


func cars() -> Array:
	return world.get_children().filter(func(c): return str(c.name).begins_with("Visitor") and not c.is_queued_for_deletion())


## Caught by the police: the night's lost, and the only thing left is the button that starts it again.
func caught() -> bool:
	return again_button() != null


func again_button() -> Button:
	for b in hud.find_children("*", "Button", true, false):
		if b.text == "START THE NIGHT AGAIN" and b.is_visible_in_tree():
			return b
	return null


## What must be true at any moment, whatever's been pressed.
var _last_clock := 0.0
func sane() -> String:
	var at := cars().filter(func(c): return c.state in ["approach", "waiting"])
	if at.size() > 1:
		return "%d cars at the window at once" % at.size()
	if at.size() == 1 and story.current != at[0]:
		return "a car's at the window but the game thinks it's someone else"
	var names := {}
	for r in story.results:
		if names.has(r.name):
			return "%s turned up twice" % r.name
		names[r.name] = true
	if story.results.size() > story.arrivals.size():
		return "more people than there are"
	if screens() > 1:
		return "%d end screens" % screens()
	var now: float = clock._into(clock._minutes)
	if now < _last_clock - 0.01:
		return "the clock went backwards (%s)" % clock.time_text()
	_last_clock = now
	return ""


## Plays on until the end screen, watching.
func see_it_through(seconds := 2600.0) -> String:
	_said = await _see_it_through(seconds)
	return _said


func _see_it_through(seconds: float) -> String:
	_last_clock = 0.0
	var wrong := [""]
	await until(func():
		if wrong[0] == "":
			wrong[0] = sane()
		return wrong[0] != "" or bot.over != "", seconds)
	if wrong[0] != "":
		return wrong[0]
	if bot.over != "done":
		return bot.over if bot.over != "" else "never got to the end screen (%s)" % bot._dump()
	await pause(3.0)
	return sane()


## On the end screen: pays the bills and goes on to the next night. Returns what's saved.
var _lost := ""      ## why there wasn't a next night ("CAUGHT"...), or ""
func next_night() -> Dictionary:
	_lost = ""
	for c in story.get_children():
		if c.has_method("_on_next"):
			await pause(25.0)
			var old: int = main.get_instance_id()
			_lost = str(c.lost_reason)
			c._on_next()
			await until(func(): return current_scene != null and current_scene.get_instance_id() != old, 5.0)
			var d: Dictionary = sg.peek(1)
			await _ready_to_go()
			return d
	return sg.peek(1)


func _arg(k: String, or_else := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=", true, 1)[1]
	return or_else


func _initialize() -> void:
	await process_frame
	sg = root.get_node("/root/SaveGame")
	clock = root.get_node("/root/NightClock")
	Engine.time_scale = float(_arg("speed", "25"))
	Engine.max_fps = 120
	seed(int(_arg("seed", "1")))
	var part := _arg("part")
	if part in ["", "save"]:
		print("---- the save")
		await _save()
	if part in ["", "moments"]:
		print("---- one button at a bad moment")
		await _moments()
	if part in ["", "story"]:
		print("---- night three on")
		await _story()
	if part in ["", "jumps"]:
		print("---- jumping between nights")
		await _jumps()
	if part in ["", "monkey"]:
		print("---- anything, any time")
		await _monkey()
	print("RESULT ", "PASS" if _bad == 0 else "FAIL (%d)" % _bad)
	quit(1 if _bad else 0)


# ------------------------------------------------------------------ the save on its own
const LATE := {"night": 5, "coins": 23, "upgrades": {"vehicle_log": true, "boot_wedge": true, "pick_lock": true, "boot_scanner": true},
	"story": {"dealer_note": true, "baxter_met": true, "baxter_deal": true, "hut_open": true, "pick_lock_night": 4, "taken_from": {"Michael Adeyemi": ["guitar"]}},
	"stash": ["guitar", "cigs"], "hut_stash": ["radio"], "crate_hidden": true, "reports": 2, "risk": 30,
	"history": [{"night": 1}, {"night": 2}, {"night": 3}, {"night": 4}]}


func _save() -> void:
	var late := func():
		sg.new_game(1)
		for k in LATE:
			sg.data[k] = LATE[k].duplicate(true) if LATE[k] is Dictionary or LATE[k] is Array else LATE[k]
		sg.set_progress(LATE.coins, LATE.night)
		sg.begin_night()
	for n in range(1, 7):
		late.call()
		var mine: Dictionary = sg.peek(1)
		sg.data["stash"] = []        # something happens tonight...
		sg.set_story("hut_shut", true)
		sg.keep_copy()
		sg.jump_to(n, 99)
		var d: Dictionary = sg.peek(1)
		check("jump from night 5 to %d: that's the night that's saved" % n, d.night == n, d.night)
		var hist: Array = d.history
		check("...the nights before it are remembered, the ones after aren't", hist.all(func(h): return h.night < n) and hist.size() == mini(n - 1, 4), hist)
		if n <= 3:
			check("...nothing from later on: no Baxter, no hut, no loot, no lock", (d.get("story", {}) as Dictionary).is_empty() and (d.get("stash", []) as Array).is_empty() \
				and not d.upgrades.has("pick_lock") and not d.upgrades.has("boot_scanner"), d)
		if n <= 5:
			check("...with the coins you had when tonight began", d.coins == 23, d.coins)
		else:
			check("...taking tonight's coins along", d.coins == 99, d.coins)
		if n == 4:
			check("...the pick lock bought on night four works on night four", int(d.story.pick_lock_night) < 4, d.story)
		if n == 5:
			check("...tonight again: as it was at the start of it", d.stash == ["guitar", "cigs"] and not d.story.has("hut_shut"), d)
		sg.jump_to(2, 5)             # jump about some more, then put it back
		sg.keep_copy()
		check("...and the save can be put back exactly", sg.put_copy_back() and _same(sg.peek(1), mine), [sg.peek(1), mine])
	check("nothing left to put back afterwards", sg.copy_kept().is_empty() and not sg.put_copy_back())
	late.call()
	sg.keep_copy()
	sg.start_over()
	check("reset: night one, nothing kept but co-op", sg.night() == 1 and sg.coins() == 8 and not sg.data.has("story") and sg.data.coop_unlocked)
	sg.new_game(1, false)
	check("evicted while testing: your own save is still there", int(sg.copy_kept().get("night", 0)) == 5)
	sg.new_game(1)
	check("a new game from the title screen forgets it", sg.copy_kept().is_empty())


func _same(a: Dictionary, b: Dictionary) -> bool:
	for k in a.keys() + b.keys():
		if k in ["saved", "playtime"]:
			continue
		if str(a.get(k)) != str(b.get(k)):
			print("   differs: ", k, " ", a.get(k), " / ", b.get(k))
			return false
	return true


# ------------------------------------------------------------------ one button at a bad moment
func _moments() -> void:
	# Before the phone's been answered.
	await load_night(1)
	await until(func(): return story._phone_ringing, 20.0)
	press("next_car"); press("car_now"); press("car_now")
	await pause(3.0)
	check("phone ringing, 'next car': told to answer it first, nobody turns up", cars().is_empty() and story.results.is_empty(), hud._note.text)
	check("...clock on to 01:00", "01:00" in press("time_1"), clock.time_text())
	check("...and it won't go back", clock.time_text() == "01:00")
	player()
	await until(func(): return story._in_call and story._phone_answered, 20.0)
	press("car_now")
	check("...the night plays out after that", (await see_it_through()) == "", func(): return _said)
	check("...everyone came, once each", story.results.size() == story.arrivals.size(), story.results.size())

	# Someone at the window, half way through hello.
	await load_night(1)
	player()
	await until(func(): return story.current != null and story.current.state == "waiting", 200.0)
	bot.set_process(false)
	await pause(1.0)
	var car = story.current
	press("car_now"); press("next_car"); press("car_now")
	await pause(4.0)
	check("someone at the window, 'next car': still just them", cars().size() == 1 and story.current == car, cars().size())
	check("'barrier' lets them in, like the green button", (func(): press("gate"); return car.get_meta("told", "") == "in").call())
	press("gate")
	check("...and won't come down on their roof", world.lot.gate.is_open)
	check("...they park and the barrier drops", await until(func(): return story.current == null and not world.lot.gate.is_open, 60.0), car)
	check("'next car' brings the next one early", await until(func(): return story.current != null, 1.5) or (func(): press("next_car"); return true).call())
	check("...one more, not two", await until(func(): return story.results.size() == 2, 12.0) and cars().size() == 2, story.results.size())
	bot.set_process(true)
	check("...and the night plays out", (await see_it_through()) == "", func(): return _said)

	# Straight to clocking out with someone at the window and their card in your hand.
	await load_night(1)
	player()
	await until(func(): return story.results.size() == 2 and story.current != null and story.current.state == "waiting" and main.inspect.is_open, 300.0)
	bot.set_process(false)
	var who: String = story.current.person.name
	press("clockout"); press("clockout"); press("time_1"); press("next_car"); press("time_658")
	check("'clock-out' with a card in your hand: they leave", await until(func(): return story.current == null and not main.inspect.is_open, 30.0), who)
	check("...and it isn't held against you", story.results.all(func(r): return r.name != who) and story.results.size() == 1, story.results)
	check("...07:00, once", await until(func(): return story._shift_done, 20.0))
	check("...pressing it again just says what's left to do", "logbook" in press("clockout"))
	bot.set_process(true)
	check("...you clock out by hand and get one end screen", (await see_it_through()) == "", func(): return _said)
	check("...with only the people who came on it", story.evaluate().rows.filter(func(r): return r.name in ["Payroll", "Conversations"]).size() + 1 >= story.evaluate().rows.size(), story.evaluate().rows)
	var d := await next_night()
	check("...and night two is saved", d.night == 2, d.night)

	# End screen, pressed again and again, half way through Dale's call.
	await load_night(1)
	await until(func(): return story._phone_ringing, 20.0)
	story._on_phone()
	await pause(2.0)
	press("coins"); press("report"); press("report"); press("leave"); press("report")
	check("'end screen' in the middle of a call: one end screen", await until(func(): return screens() == 1, 30.0), screens())
	press("report"); press("clockout"); press("coins"); press("night_4"); press("hut")
	await pause(5.0)
	check("...still one, and the menu leaves it alone", screens() == 1 and "over" in hud._note.text, [screens(), hud._note.text])
	check("...+5 coins are still there at the end", story.money == 13, story.money)
	d = await next_night()
	check("...and the save goes on to night two", d.night == 2 and d.coins <= 13, [d.night, d.coins])

	# Get up and leave, by itself, from the desk with the phone ringing.
	await load_night(2)
	await until(func(): return story._phone_ringing, 20.0)
	press("leave"); press("leave")
	check("'get up and leave': does it all by itself", await until(func(): return screens() == 1, 120.0), [story._shift_done, story._pc_off, story._leaving])
	await pause(5.0)
	check("...once", screens() == 1)

	# The other night's furniture, with the night going on.
	await load_night(1)
	var had: int = world.booth.walk_blockers.size()
	press("booth_b"); press("booth_b"); press("booth_a"); press("booth_b")
	await process_frame
	check("'night 2 look': the furniture changes, the night doesn't", sg.night() == 1 and world.booth.decor == "b" and world.booth.walk_blockers.size() == had \
		and world.booth.find_children("*", "MeshInstance3D", true, false).size() > 0 and main.story == story)
	press("reset")
	await _new_scene()
	check("'reset': night one from the top", story.night == 1 and story.results.is_empty() and clock.hour() == 23)

	# 06:58 with people still to come: they still come, and only then is it over.
	await load_night(1)
	player()
	await until(func(): return story.results.size() == 3 and story.current == null, 400.0)
	check("06:58 with people to come: says so", "still someone" in press("time_658"), hud._note.text)
	check("...and the night waits for them", (await see_it_through()) == "" and story.results.size() == story.arrivals.size(), func(): return [_said, story.results.size(), bot._dump()])


# ------------------------------------------------------------------ night three on
func _story() -> void:
	await load_night(1)
	for id in ["hut", "alarm", "police", "baxter", "crate", "picklock", "wedge", "scanner", "br_in", "br_file", "br_police", "bx_greedy", "radio_kit", "link"]:
		press(id)
	check("night one: none of night three's things", sg.data.upgrades.is_empty() and not sg.data.has("stash") and not sg.story("hut_open") and world.booth.storage_node == null, sg.data)
	check("...and the save isn't put aside for nothing", sg.copy_kept().is_empty())

	await load_night(3)
	player()
	await until(func(): return story._cars_on, 200.0)
	check("Baxter before you've heard of him: told how it starts", "note" in press("baxter") and not is_instance_valid(story.events.baxter), hud._note.text)
	press("alarm"); press("alarm")
	check("car alarm: one of them", story.events.alarm_car != null and "already" in hud._note.text, hud._note.text)
	story.events._check_car()
	check("...the note's there", is_instance_valid(story.events._note))
	story.events._read_note()
	main.inspect.close()
	check("...read, and that job's done", hud._objectives.any(func(o): return o.id == "t_note" and o.done), hud._objectives)
	check("Baxter once you've got the note: he's on his way", "on his way" in press("baxter"), hud._note.text)
	press("police"); press("police")
	check("police: one officer", world.get_children().filter(func(c): return str(c.name).begins_with("Police")).size() == 1)
	press("picklock")
	check("pick lock: it works tonight, and that job's done", sg.has_upgrade("pick_lock") and int(sg.story("pick_lock_night")) == 0 \
		and hud._objectives.any(func(o): return o.id == "t_lock" and o.done))
	press("hut"); press("hut"); press("picklock")
	check("old hut: open", bool(sg.story("hut_open")) and "already open" in hud._note.text, hud._note.text)
	press("crate"); press("crate")
	var st: Array = sg.stash()
	check("crate: things in it, no doubles", st.size() == 4 and st.count("guitar") == 1, st)
	press("scanner"); press("wedge"); press("scanner")
	check("...and the night plays out", (await see_it_through()) == "", func(): return _said)
	check("...Baxter came, once", story.results.filter(func(r): return r.name == "Tom Baxter").size() == 1, story.results.map(func(r): return r.name))
	check("the save from before all this can still be put back", int(sg.copy_kept().get("night", 0)) == 3 and not sg.copy_kept().get("upgrades", {}).has("pick_lock"))

	# A crate with things in it already.
	await load_night(4, {"stash": ["tools", "radio_kit", "newsletter"], "story": {"baxter_met": true, "dealer_note": true}})
	press("crate")
	st = sg.stash()
	check("a crate with things in it: they're still there", st.slice(0, 3) == ["tools", "radio_kit", "newsletter"] and story._slots(st) <= sg.CRATE_SIZE, st)
	check("night four, met Baxter: he turns up", press("baxter") != "" and is_instance_valid(story.events.baxter) and not story.events._baxter_sells)
	press("bx_rough"); press("bx_greedy")
	check("Baxter in a mood: the last one asked for, and only one of him", story.events.haggle.mood == "greedy" and story.events._baxter_sells \
		and world.get_children().filter(func(c): return str(c.name).begins_with("Baxter") and not c.is_queued_for_deletion()).size() <= 1, hud._note.text)
	press("link")
	check("the huts' radio link, on your own: says why not", "co-op only" in hud._note.text, hud._note.text)
	press("br_in"); press("br_file"); press("br_file")
	check("the back room: logged in, with one copy of the file", story.hack.state.downloaded.count("lowe") == 1 and "already got" in hud._note.text, [story.hack.state.downloaded, hud._note.text])
	press("alarm")
	story.events._check_car()
	check("an alarm when you've read the note: no second note, nothing left to do", not is_instance_valid(story.events._note) \
		and hud._objectives.any(func(o): return o.id == "t_note" and o.done))


# ------------------------------------------------------------------ jumping between nights
func _jumps() -> void:
	await load_night(5, LATE.duplicate(true))
	var mine: Dictionary = sg.peek(1)
	for n in [2, 6, 3, 4, 1]:
		await until(func(): return story._phone_ringing, 20.0)
		if n in [6, 4]:   # half way through a call
			story._on_phone()
			await pause(1.5)
		elif n == 3:      # someone at the window
			player()
			await until(func(): return story.current != null and story.current.state == "waiting", 200.0)
		press("night_%d" % n)
		await _new_scene()
		check("jumped to night %d: it starts from the top" % n, story.night == n and story.results.is_empty() and clock.hour() == 23 and not paused \
			and await until(func(): return story._phone_ringing, 20.0), [story.night, clock.time_text()])
	player("sloppy")
	check("...night one after all that plays out", (await see_it_through()) == "", func(): return _said)
	await load_night(1, {}, true)
	press("put_back")
	await _new_scene()
	check("'put my save back': night five, exactly as it was", story.night == 5 and _same(sg.peek(1), mine))


# ------------------------------------------------------------------ anything, any time
const ANY := ["time_1", "time_455", "time_658", "next_car", "car_now", "next_car", "car_now", "leaver", "w_clear", "w_rain", "w_storm", "w_fog",
	"w_flash", "booth_a", "booth_b", "flicker", "gate", "gate", "hut", "alarm", "police", "owner", "check", "fox", "ambulance", "baxter", "crate", "picklock", "wedge", "scanner", "coins", "readout",
	"br_in", "br_file", "br_keith", "br_trace", "br_police", "bx_greedy", "bx_jumpy", "bx_want", "radio_kit", "link"]


func _monkey() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_arg("seed", "1"))
	for n in [1, 2, 3, 4, 6]:
		await load_night(n, {"story": {"baxter_met": true, "dealer_note": true}} if n > 3 else {})
		_last_clock = 0.0
		player(["perfect", "sloppy"][rng.randi() % 2])
		var pressed := []
		var wrong := ""
		var t := 0.0
		var finish: String = ["", "clockout", "leave", "report"][rng.randi() % 4]
		var finish_at := rng.randf_range(20.0, 500.0)
		while wrong == "" and bot.over == "" and t < 2600.0:
			var gap := rng.randf_range(0.1, 14.0)
			t += gap
			await pause(gap)
			if bot.over != "" or caught():
				break
			var id: String = ANY[rng.randi() % ANY.size()]
			if finish != "" and t > finish_at:
				id = finish
			pressed.append(id)
			press(id)
			if id == finish and finish == "leave":   # (that does it all: the bot would be pressing the same things)
				bot.set_process(true)
			wrong = sane()
		if wrong == "" and caught():   # the police found the files the bot had on the PC: that ends a night too
			await pause(2.0)
			again_button().pressed.emit()
			await _new_scene()
			check("night %d, %d random presses, then caught: it starts again" % [n, pressed.size()], story.night == n and story.results.is_empty() and not story.ending, story.night)
			continue
		if wrong == "" and bot.over != "done":
			wrong = bot.over if bot.over != "" else "never ended"
		if wrong == "":
			await pause(3.0)
			wrong = sane()
		check("night %d, %d random presses%s: it holds together" % [n, pressed.size(), (", then '%s'" % finish) if finish != "" else ""], wrong == "", wrong + "\n   " + ", ".join(pressed.slice(-25)))
		var d := await next_night()
		var want := {"": n + 1, "CAUGHT": n}      # (too much risk by the end of it: the night starts again)
		check("...and the next night's saved" + ("" if _lost == "" else " (%s: it's the same one again)" % _lost), d.night == want.get(_lost, 1), [d.night, _lost])
