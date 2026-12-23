extends SceneTree
## Loads the real game (no window) and tries the awkward moments a player can cause: the barrier going up
## while someone's still talking, changing your mind, sitting on a ringing phone at 07:00, leaving boots
## open, quitting half way. Each one used to go wrong.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/night_test.gd
## (The throwaway HOME keeps your own save slots out of it.)

var _bad := 0
var main: Node
var story
var world
var hud
var sg: Node


func check(what: String, cond: bool, info = "") -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  -> " + str(info)))
	if not cond:
		_bad += 1


## Waits (game time) until something's true. Returns false if it never was.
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


## The game with a fresh save on night `n`, loaded up but with the night's own events held back.
func load_night(n: int) -> void:
	if main:
		main.queue_free()
		await process_frame
		await process_frame
	sg.new_game(1)
	sg.set_progress(8, n)
	sg.skip_title = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while main.story == null:
		await process_frame
	main.story.started = true
	while not main._loaded:
		await process_frame
	story = main.story
	world = main.world
	hud = main.hud


func who(name: String) -> Dictionary:
	for p in story.arrivals:
		if p.name == name:
			return p
	return {}


## Someone pulls up at the window (open, so they start talking). `done` becomes [true] when they're dealt with.
func pull_up(p: Dictionary, done: Array) -> Node:
	story._debug_skip = true
	world.booth.set_side_window(true)
	var go := func():
		await story._visitor(p)
		done.append(true)
	go.call()
	await until(func(): return story.current != null and story.current.state == "waiting", 5.0)
	return story.current


func _initialize() -> void:
	await process_frame
	sg = root.get_node("/root/SaveGame")
	Engine.time_scale = 12.0
	Engine.max_fps = 120
	print("---- night one: at the window")
	await _window()
	print("---- night three: conversations, boots and the lot")
	await _night_three()
	print("---- the save")
	await _saving()
	print("RESULT ", "PASS" if _bad == 0 else "FAIL (%d)" % _bad)
	quit(1 if _bad else 0)


# ------------------------------------------------------------------ night one
func _window() -> void:
	await load_night(1)
	var gate = world.lot.gate

	# The barrier goes up in the middle of hello.
	var done := []
	var car = await pull_up(who("Sandra Pike"), done)
	await pause(1.0)
	story._on_raise()
	check("raised while they're saying hello: they drive in", await until(func(): return not done.is_empty()), car.state)
	check("...and it's down as let in", story.results[-1].decided == "admitted" and story.current == null, story.results[-1])
	check("...and the barrier drops behind them", await until(func(): return not gate.is_open, 10.0))

	# Refused, then the barrier goes up before they've gone.
	done = []
	car = await pull_up(who("Michael Adeyemi"), done)
	await until(func(): return car.card_out, 40.0)
	story._on_card(car, car.person, car.get_meta("res"))
	await process_frame
	story.inspect.close("refuse")
	await pause(0.5)
	story._on_raise()
	await until(func(): return not done.is_empty())
	check("refused, then let in after all: in the car park", is_instance_valid(car) and car.state == "parked", car.state if is_instance_valid(car) else "gone")
	check("...and the pay agrees", story.results[-1].decided == "admitted", story.results[-1])

	# Let in: nothing you do in the second before they move changes that.
	done = []
	car = await pull_up(who("Dr Helen Marsh"), done)
	await until(func(): return car.card_out, 40.0)
	story._on_raise()
	await process_frame
	check("once they're told to go, the card can't be taken back", not car.card_interact.enabled)
	story._on_card(car, car.person, car.get_meta("res"))
	check("...and no card comes up on screen", not story.inspect.is_open)
	story._on_raise()
	story._on_lower()
	check("...and the arm won't come down on them", gate.is_open)
	await until(func(): return not done.is_empty())
	check("...and they park once", is_instance_valid(car) and car.state == "parked")

	# Refused and gone.
	done = []
	car = await pull_up(who("Tom Baxter"), done)
	await until(func(): return car.card_out, 40.0)
	story._on_card(car, car.person, car.get_meta("res"))
	await process_frame
	story.inspect.close("refuse")
	check("refused: they reverse away", await until(func(): return not done.is_empty()) and not is_instance_valid(car))
	check("...and it's down as refused", story.results[-1].decided == "refused" and story.current == null, story.results[-1])

	# Gate Control on the PC is the same as the button.
	done = []
	car = await pull_up(who("Janet Lowe"), done)
	await pause(1.0)
	world.props.desktop.set_gate(true)
	await until(func(): return not done.is_empty())
	check("the PC's Gate Control lets the waiting car in", is_instance_valid(car) and car.state == "parked" and story.results[-1].decided == "admitted")
	var on_lot: int = story._cars_on_lot()
	check("the terminal counts the cars on the lot", on_lot == world.lot.cars.size() + story._leavers.size() + 4, on_lot)

	# The barrier was already up when they came: the card's handed back, and there's nothing to wait for.
	await until(func(): return not gate.is_open, 10.0)
	story._on_raise()
	done = []
	car = await pull_up(who("Kevin Platt"), done)
	await until(func(): return car.card_out, 40.0)
	check("barrier already up: they still wait to be checked", gate.is_open and car.state == "waiting")
	story._on_card(car, car.person, car.get_meta("res"))
	await process_frame
	story.inspect.close("ok")
	check("...and drive in once their card's handed back", await until(func(): return not done.is_empty()) and story.results[-1].decided == "admitted", story.results[-1])

	# The 3am car, waved through before he's finished.
	done = []
	var before := get_nodes_in_group("splashers").size()
	car = await pull_up(who("R. Kessler"), done)
	await pause(1.0)
	story._on_raise()
	check("the 3am car: let in early, it still vanishes", await until(func(): return not done.is_empty(), 90.0) and not is_instance_valid(car))
	await pause(1.0)
	var left := get_nodes_in_group("splashers").size()
	check("...and nobody's left standing in the lot", left <= before, [before, left])

	# The barrier arm: open, then shut straight away.
	gate.open()
	await pause(0.4)
	gate.close()
	await pause(4.0)
	check("barrier shut while it was still going up: it ends up shut", not gate.is_open and absf(gate._pivot.rotation.z) < 0.02, gate._pivot.rotation.z)

	# 07:00 with the phone ringing.
	var called := []
	var ring := func():
		await story._phone_call([["Caller", "Hello?"]])
		called.append(true)
	ring.call()
	await pause(1.0)
	story.entries.clear()
	story._summary()
	check("the night ends with the phone ringing: it stops", await until(func(): return not called.is_empty(), 5.0) and not story._ring.playing)
	var es = story.get_children().filter(func(c): return c.get_script() == story.EndScreen)[0]
	check("pay slip: let in, wrongly let in, turned away, bought", es._tag("let in - correct", 1)[0] == "" and es._tag("let in - correct", 0)[0] == "let in" \
		and es._tag("let in - should have been turned away", -2)[0] == "should've been turned away" and es._tag("turned away - correct", 0)[0] == "turned away" \
		and es._tag("what you bought", -3)[0] == "what you bought")


# ------------------------------------------------------------------ night three
func _night_three() -> void:
	await load_night(3)
	var talker: Dictionary = {}
	for p in story.arrivals:
		if p.has("convo") and not p.get("ghost", false):
			talker = p
			break
	var done := []
	var car = await pull_up(talker, done)
	var asked := await until(func(): return story.dialog._awaiting, 60.0)
	check("%s has something to say" % talker.name, asked)
	story._on_raise()
	await pause(0.3)
	check("raised in the middle of a conversation: it stops", not story.dialog.active and not hud._choice_box.visible)
	check("...and they drive in", await until(func(): return not done.is_empty()) and is_instance_valid(car) and car.state == "parked")
	story.results.clear()
	story.results.append({"name": "A", "reg": "A1", "admit": true, "decided": "admitted", "checked": true, "why": ""})
	check("night three can be a good night, even with payroll frozen", story.evaluate().success)

	# The radio set (co-op) in a boot: opening it used to break.
	var model = world.lot.cars[0]
	story._spawn_boot_items(model, ["radio_kit", "radio"])
	model.set_meta("opened", true)
	story._host_take(model, 0, story.local_player_id)
	check("a radio set can be taken from a boot", story.carrying.has("radio_kit"), story.carrying)
	story.carrying.clear()

	# Stolen once, gone for good.
	model.boot_owner = "Michael Adeyemi"
	check("Michael's guitar is in his boot", story._boot_contents(model) == ["guitar"])
	model.set_meta("items", [])
	story._spawn_boot_items(model, ["guitar"])
	story._host_take(model, 0, story.local_player_id)
	check("...and isn't there again once you've had it", story._boot_contents(model).is_empty(), story._boot_contents(model))
	story.carrying.clear()
	model.boot_owner = ""

	# A boot left open on a car whose owner's going home.
	var lv = story._leavers[0]
	lv._model.open_boot_lid()
	story._leaver_go(lv)
	check("a leaver shuts an open boot before driving off", await until(func(): return story._leavers[0].state == "leaving", 20.0) and not lv._model.boot_open)
	await until(func(): return not is_instance_valid(story._leavers[0]), 60.0)
	story._all_leavers_gone()
	check("the rest go home one after the other", await until(func(): return story._leavers.all(func(c): return not is_instance_valid(c)), 160.0))
	await pause(4.0)
	check("...and the exit barrier ends up shut", not world.lot.exit_gate.is_open)

	# Standing in the lane as a car pulls up.
	var roam = story.roam
	await roam.get_up()
	roam._set_outside(true)
	for z in [0.4, 1.4, -0.6]:
		world.camera.position = Vector3(8.0, world.camera.floor_y + 1.5, 4.0)   # (they stop for you if you're there first)
		var d2 := []
		var someone: Array = story.arrivals.filter(func(p): return not p.get("ghost", false) and p.has("reg"))
		var c2 = await pull_up(someone[0], d2)   # (the list's different every night)
		world.camera.position = Vector3(-2.6, world.camera.floor_y + 1.5, z)
		await pause(0.5)
		var at := Vector2(world.camera.position.x, world.camera.position.z)
		check("a car where you're standing (z %.1f): you can still move" % z, roam._lot_free(at), at)
		world.camera.position = Vector3(8.0, world.camera.floor_y + 1.5, 4.0)
		story._on_raise()
		await until(func(): return not d2.is_empty())
	roam._set_outside(false)


# ------------------------------------------------------------------ the save
func _saving() -> void:
	await load_night(4)
	# (The notepad, while we're here: something heard goes in it, also with it open in front of you.)
	story.open_notes()
	await pause(0.3)
	var pad: TextEdit = story.inspect._notes_edit
	pad.insert_text_at_caret("Row C?")
	await pause(0.2)
	pad.set_caret_column(3)
	story._apply_effect({"note": "Kevin Platt: dog = Biscuit"})
	check("something heard goes in the notepad, under what you were writing", story.notes == "Row C?\nKevin Platt: dog = Biscuit" and pad.text == story.notes, [story.notes, pad.text])
	check("...and you can go on writing where you were", pad.get_caret_line() == 0 and pad.get_caret_column() == 3, [pad.get_caret_line(), pad.get_caret_column()])
	story.inspect.close("done")
	await pause(0.3)
	sg.set_stash(["guitar", "radio"])
	sg.add_upgrade("pick_lock")
	sg.set_story("baxter_deal")
	var on_disk: Dictionary = sg.peek(1)
	check("half way through a night, the file still has how it started", (on_disk.get("stash", []) as Array).is_empty() \
		and not (on_disk.get("upgrades", {}) as Dictionary).has("pick_lock") and not (on_disk.get("story", {}) as Dictionary).has("baxter_deal"), on_disk)
	sg.add_report()
	check("...except Dale's complaints, which stick", int(sg.peek(1).get("reports", 0)) == 1)
	sg.undo_night()
	check("caught: the night's undone, the complaint isn't", sg.stash().is_empty() and not sg.has_upgrade("pick_lock") and sg.reports() == 1)
	sg.begin_night()
	sg.set_stash(["camera"])
	sg.finish_night(12, 4, [])
	on_disk = sg.peek(1)
	check("finished: it all counts", on_disk.get("stash", []) == ["camera"] and int(on_disk.night) == 5 and int(on_disk.coins) == 12, on_disk)
