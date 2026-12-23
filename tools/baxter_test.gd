extends SceneTree
## Checks haggling with Baxter: his moods, his limits, what he remembers, and doing it for real on a night.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/baxter_test.gd
var _bad := 0
var _n := 0
var main
var story
var ev
var H


func check(label: String, cond: bool, info = "") -> void:
	_n += 1
	print(("PASS " if cond else "FAIL ") + label + ("" if cond else "  " + str(info)))
	if not cond:
		_bad += 1


func until(f: Callable, sec := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not f.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func him(mood: String, trust := 0, want := "") -> RefCounted:
	var h = H.new()
	h.setup(mood, want, trust)
	return h


func _initialize() -> void:
	await process_frame
	H = load("res://scripts/story/haggle.gd")
	var Items = load("res://scripts/world/boot_items.gd")
	print("---- every mood")
	var got := {}
	for mood in H.MOODS:
		for key in ["hello", "offer", "up", "stuck", "daft", "warn", "final", "deal", "walk", "ok"]:
			if not H.SAY[mood].has(key):
				check("%s has something to say for %s" % [mood, key], false)
		check("%s: a look for every bit of patience" % mood, H.LOOKS[mood].size() >= int(H.MOODS[mood].left) + 1)
		# Push one at a time until he says yes or gives up: never past his limit, never under his opening.
		var ok := true
		var sum := 0.0
		for lot in [["briefcase"], ["radio", "camera"], ["vcr", "camcorder", "records"], ["beer"], ["petrol"]]:
			for n in 6:
				var h = him(mood)
				h.act("show", lot)
				var most: int = h._limit
				var open: int = h.offer
				var tries := 0
				while h.stage == "talk" and not h.final and tries < 12:
					h.act("ask", h.offer + 2)
					tries += 1
				if h.stage == "talk":
					h.act("shake")
				ok = ok and (h.stage == "gone" and mood == "jumpy" or h.stage == "done" and h.price >= open and h.price <= most)
				if h.stage == "done":
					sum += float(h.price) / h.value(lot)
		got[mood] = sum / 30.0
		check("%s: between his first offer and his limit, every time" % mood, ok)
	print("     share of what things are worth, pushing gently: ", got)
	check("a desperate night pays best", got.desperate > got.steady and got.desperate > got.greedy, got)

	print("---- naming a price")
	var h = him("greedy")
	h.act("show", ["guitar", "camera", "vcr"])      # worth 16
	check("greedy: opens low, with a lot of room", h.offer == 10 and h._limit == 21, [h.offer, h._limit])
	h.act("ask", 21)
	check("asking for his limit: he meets you part way", h.stage == "talk" and h.offer > 10 and h.offer < 21, h.offer)
	var mid: int = h.offer
	h.act("ask", mid + 1)
	check("near enough: he takes it", h.stage == "done" and h.price == mid + 1, [h.stage, h.price])
	h = him("steady")
	h.act("show", ["guitar", "camera", "vcr"])
	var o: int = h.offer
	h.act("ask", 60)
	check("a silly price: insulted, twice as cross, and no better offer", h.offer == o and h.left == 1, [h.offer, o, h.left])
	h.act("ask", 60)
	check("again: that's his last word, back to what he first said", h.final and h.offer == h.first and h.trust == -1, [h.final, h.offer])
	h.act("ask", 9)
	check("and asking does nothing now", h.stage == "talk" and h.offer == h.first)
	h.act("another")
	h.act("show", ["guitar"])
	check("showing him something else doesn't cheer him up", h.final and h.offer == h.first)
	h.act("shake")
	check("you can still take it", h.stage == "done" and h.price == h.first)

	print("---- walking away")
	for mood in H.MOODS:
		h = him(mood)
		h.act("show", ["guitar", "camera", "vcr"])
		var was: int = h.offer
		h.act("walk")
		if H.MOODS[mood].back:
			check("%s: calls you back with more" % mood, h.stage == "talk" and h.offer > was and h.offer <= h._limit, [h.stage, h.offer])
			h.act("walk")
			check("%s: but only once" % mood, h.stage == "gone")
		else:
			check("%s: lets you go" % mood, h.stage == "gone")

	print("---- the rest of it")
	h = him("jumpy")
	h.act("show", ["tv", "radio"])
	check("jumpy: won't carry a telly", h.lot == ["radio"], h.lot)
	h.act("ask", 40)
	check("jumpy: push him and he's off", h.stage == "gone")
	h = him("steady", 0, "tv")
	h.act("show", ["tv"])
	var wanted: int = h._limit
	h = him("steady", 0, "")
	h.act("show", ["tv"])
	check("what he's after is worth a lot more", wanted >= h._limit + 3, [wanted, h._limit])
	h = him("rough")
	h.act("show", ["guitar", "camera"])
	o = h.offer
	h.act("ok")
	check("ask him if he's all right when he isn't: he's touched", h.left == 4 and h.offer == o + 1 and h.trust == 1 and str(h.offer) in h.say, [h.left, h.offer, h.say])
	h.act("ok")
	check("but only the once", h.left == 4)
	var cold = him("steady", -2)
	var warm = him("steady", 4)
	cold.act("show", ["guitar", "camera", "vcr"])
	warm.act("show", ["guitar", "camera", "vcr"])
	check("he remembers how you treat him", warm.offer > cold.offer + 2, [warm.offer, cold.offer])
	var v: Dictionary = warm.view(["guitar", "newsletter", "tv"])
	check("you're never shown his limit, or offered the newsletter", v.goods.size() == 2 and not v.has("limit") and not "_limit" in str(v), v)
	for id in H.WANTS:
		check("he can want %s" % id, Items.ITEMS.has(id)) if not Items.ITEMS.has(id) else null
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var seen := {}
	for i in 200:
		seen[H.tonight(r, false, "rough")] = true
	check("a different mood each time you see him", seen.size() == 4 and not seen.has("rough") and H.tonight(r, true) == "steady", seen)

	print("---- on a real night")
	var sg = root.get_node("/root/SaveGame")
	Engine.max_fps = 120
	sg.new_game(1)
	sg.set_progress(8, 5)
	sg.set_story("baxter_deal")
	sg.set_story("baxter_want", "boombox")
	sg.set_stash(["guitar", "newsletter", "boombox", "tv"])
	sg.skip_title = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while main.story == null:
		await process_frame
	main.story.started = true
	while not main._loaded:
		await process_frame
	story = main.story
	ev = story.events
	var ui = story._stash_ui
	ev.test_mood = "greedy"
	Engine.time_scale = 6.0
	ev.baxter_outside(true, 4000.0)
	check("he's there, in tonight's mood, asking after what he asked for", is_instance_valid(ev.baxter) and ev.haggle.mood == "greedy" and "Did you find a ghetto blaster?" in ev.haggle.say, ev.haggle.say)
	story.roam._set_outside(true)
	ev._on_baxter()
	check("the panel comes up", await until(func(): return ui.haggling()))
	var money: int = story.money
	ui._do("show", [0, 2])
	check("he makes an offer", await until(func(): return ev.haggle.stage == "talk") and ev.haggle.lot == ["guitar", "boombox"], ev.haggle.lot)
	await process_frame
	await process_frame
	var ask: int = ev.haggle.offer + 1
	ui._do("ask", ask)
	check("he takes a small rise, and pays", await until(func(): return story.money == money + ask) and sg.stash() == ["newsletter", "tv"] and story.sales_tonight == ask, [story.money, money, ask, sg.stash()])
	check("the panel goes", not ui.haggling())
	check("he says what he'd like next, and it's written down", await until(func(): return not ev._baxter_busy, 30.0) and sg.story("baxter_want", "") not in ["", "boombox"] and "he's after" in story.notes, [sg.story("baxter_want", ""), story.notes])
	check("and he remembers you", int(sg.story("baxter_trust", 0)) == 1, sg.story("baxter_trust", 0))

	ev.police_walk(true)
	ev.police.global_position = Vector3(9, ev.police.global_position.y, -34)
	ev._police_wait = true
	ev._on_baxter()
	await until(func(): return not ev._baxter_busy, 20.0)
	check("he doesn't know you with a policeman there", not ui.haggling() and sg.stash() == ["newsletter", "tv"])
	ev.police.global_position.z = 0.0
	ev._on_baxter()
	check("he does once he's gone", await until(func(): return ui.haggling()))
	ev.police.global_position.z = -34.0
	check("and it stops dead if one turns up", await until(func(): return not ui.haggling()) and ev.haggle.say == H.COPPER, ev.haggle.say)
	await until(func(): return not ev._baxter_busy, 20.0)
	ev.police.free()

	ev._baxter_gone()
	ev.test_mood = "jumpy"
	ev.baxter_outside(true, 4000.0)
	ev._on_baxter()
	await until(func(): return ui.haggling())
	ui._do("show", [1])
	await process_frame
	check("the telly stays where it is", ev.haggle.stage == "show" and ui.haggling(), ev.haggle.stage)
	await process_frame
	ui._do("walk")
	check("jumpy: turn him down and he goes home", await until(func(): return not is_instance_valid(ev.baxter), 30.0))
	ev.test_mood = ""
	story.back_room._marks["baxter"] = "sold"
	ev.baxter_outside(true, 4000.0)
	check("sell his file, and he's a wreck about it", ev.haggle.mood == "jumpy" and ev.haggle.say.begins_with(H.SOLD_HELLO), [ev.haggle.mood, ev.haggle.say])

	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)
