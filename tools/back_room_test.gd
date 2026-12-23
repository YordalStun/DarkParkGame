extends SceneTree
## Checks the back room: who's asking, haggling, selling, letters, the evidence on the PCs, and what happens
## when somebody comes to look at them.
##   godot --headless --path . -s tools/back_room_test.gd
var _bad := 0
var _n := 0
var main
var story
var br
var hack
var ev
var R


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


## Put just this job up.
func fresh(id: String) -> Dictionary:
	br.state.jobs = br.state.jobs.filter(func(j): return j.id != id)
	br._next.erase(id)
	br._post(id)
	return br.job(id)


## Let them finish typing.
func answered(j: Dictionary) -> void:
	while float(j.busy) > 0.0:
		br._run(1.0)


func put(side: String, id: String) -> void:
	var os = br._os(side)
	os.vfs.make_dir("C:\\DOWNLOADS")
	os.vfs.write("C:\\DOWNLOADS\\" + R.file_name(id), R.text(id))
	br._scan()


func _initialize() -> void:
	await process_frame
	var sg = root.get_node("/root/SaveGame")
	var net = root.get_node("/root/Net")
	Engine.max_fps = 120
	sg.new_game(1)
	sg.set_progress(8, 5)
	sg.skip_title = true
	check("hosting", net.host(24741) == "")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while main.story == null:
		await process_frame
	main.story.started = true
	while not main._loaded:
		await process_frame
	story = main.story
	br = story.back_room
	hack = story.hack
	ev = story.events
	R = br.Records
	br.set_process(false)   # (the test runs the clock)
	ev.radio.linked = true

	print("---- who's asking")
	for night in [3, 4, 5, 6]:
		br._done = []
		br._pick_jobs(night)
		var ids: Array = br._queue.map(func(q): return q[1])
		check("night %d: nobody asks before their time" % night, ids.all(func(i): return i == "plant" or int(br.JOBS[i].min) <= night) and ids.size() >= 3, ids)
		check("night %d: police %s" % [night, "always there the first time they can be" if night == 5 else "not yet" if night < 5 else "sometimes"], ("plant" in ids) == (night == 5) or night == 6, ids)
	for id in br.JOBS:
		var j: Dictionary = br.JOBS[id]
		check("%s: a real record, a known temper, room to haggle" % id, not R.info(id).is_empty() and br.SAY.has(j.mood) and int(j.most) > int(j.base))
	br._queue.clear()
	br.state.jobs.clear()

	print("---- haggling")
	br.state.deals = 0
	for id in ["lowe", "prescott", "whitcombe", "marsh", "bed9"]:
		var j := fresh(id)
		var most: int = br._most(j)
		var last := int(j.offer)
		var ok := true
		var warned := ""
		for i in 12:
			if j.status != "open":
				break
			warned = j.thread[-1][1] if not j.thread.is_empty() else ""
			br.act("more", [id], 1, "booth")
			check("%s: one thing at a time" % id, not br.act("more", [id], 1, "booth").ok) if i == 0 else null
			answered(j)
			ok = ok and int(j.offer) >= last and int(j.offer) <= most
			last = int(j.offer)
		check("%s (%s): goes up, never past their limit, and walks if you keep on" % [id, j.mood], ok and j.status == "gone" and last > int(br.JOBS[id].base), [j.offer, most, j.status])
		check("%s: and they said so first" % id, str(br.SAY[j.mood].warn) in warned, warned)
	var n := fresh("whitcombe")
	br.act("bluff", ["whitcombe"], 1, "booth")
	answered(n)
	check("a nervous one bolts if you say there's another buyer", n.status == "gone")
	var d := fresh("marsh")
	br.act("bluff", ["marsh"], 1, "booth")
	answered(d)
	check("a desperate one pays more", d.status == "open" and int(d.offer) > int(br.JOBS.marsh.base), d.offer)

	print("---- selling")
	var j := fresh("lowe")
	check("you can't send what isn't on the PC", not br.act("send", ["lowe", "lowe"], 1, "booth").ok)
	put("booth", "lowe2")
	put("booth", "lowe")
	check("the PC knows what's on it", br.state.files.booth == {"lowe": "disk", "lowe2": "disk"}, br.state.files)
	check("the file's no use from the other PC", not br.act("send", ["lowe", "lowe"], 1, "hut").ok)
	var money: int = story.money
	br.act("send", ["lowe", "lowe2"], 1, "booth")
	answered(j)
	check("the wrong Lowe: no sale, less patience", j.status == "open" and story.money == money and int(j.left) == 2, j)
	br.act("peek", ["lowe", "lowe"], 1, "booth")
	answered(j)
	check("a line of the right one: a better offer", int(j.offer) == int(br.JOBS.lowe.base) + 1, j.offer)
	var heat: float = hack.heat
	br.act("send", ["lowe", "lowe"], 1, "booth")
	answered(j)
	check("sold: paid what they offered", j.status == "sold" and story.money == money + int(j.offer) and story.files_tonight == int(j.offer), [story.money, money, j.offer])
	check("the hospital's a bit more suspicious", hack.heat > heat)
	check("and it won't be asked for again", "lowe" in br._done)
	check("the person it's about says something, once", br.heard("Janet Lowe").contains("shelves") and br.heard("Janet Lowe") == "")

	print("---- the evidence")
	var os = br._os("booth")
	os.power_on(true)
	os.net_connected = true
	var app = os.open_app("explorer", {"path": "C:\\DOWNLOADS"}).app
	var pick := func(nm: String) -> void:
		for i in app._entries.size():
			if str(app._entries[i].path).ends_with(nm):
				app.list.select(i)
	pick.call("LOWE_J.TXT")
	app.delete_selected()
	br._scan()
	check("Delete in My Computer: it's in the bin, and it still counts", br.state.files.booth == {"lowe": "bin", "lowe2": "disk"}, br.state.files.booth)
	app.navigate("C:\\RECYCLED")
	check("the bin has a button to empty it, and only the bin", app._empty.visible)
	app.empty_bin()
	br._scan()
	check("emptied: only the other one's left", br.state.files.booth == {"lowe2": "disk"}, br.state.files.booth)
	os.vfs.write("C:\\DOWNLOADS\\LOWE_J.TXT", R.text("lowe"))
	os.vfs.to_bin("C:\\DOWNLOADS\\LOWE_J.TXT")
	os.vfs.write("C:\\MY DOCUMENTS\\SHOPPING.TXT", R.text("marsh"))
	br._scan()
	check("calling it something else doesn't hide it", br.state.files.booth.get("marsh", "") == "disk", br.state.files.booth)
	br.tidy("booth", ["marsh", "lowe", "lowe2"], [])
	os.vfs.empty_bin()
	br._scan()
	check("bin emptied: nothing left", br.state.files.booth.is_empty(), br.state.files.booth)
	put("hut", "doyle")
	check("the old PC has its own", br.state.files.hut == {"doyle": "disk"} and br.state.files.booth.is_empty(), br.state.files)
	var dj := fresh("doyle")
	br.act("send", ["doyle", "doyle"], 1, "hut")
	answered(dj)
	check("and it can do the selling", dj.status == "sold", dj)

	print("---- letters")
	for id in ["lowe", "pike", "marsh", "simmons", "hargreaves", "whitcombe"]:
		put("booth", id)
	var post := func(rec: String) -> void:
		while float(br.state.letters[rec].busy) > 0.0:
			br._run(1.0)
	money = story.money
	br.act("letter", ["lowe", "4"], 1, "booth")
	check("one letter each", not br.act("letter", ["lowe", "4"], 1, "booth").ok)
	post.call("lowe")
	check("somebody who pays, pays", br.state.letters.lowe.status == "paid" and story.money == money + 4, br.state.letters.lowe)
	money = story.money
	br.act("letter", ["pike", "10"], 1, "booth")
	post.call("pike")
	check("ask too much and they offer what they've got", br.state.letters.pike.status == "answered" and br.state.letters.pike.offer == 2, br.state.letters.pike)
	br.act("insist", ["pike"], 1, "booth")
	post.call("pike")
	check("somebody who haggles gives in", br.state.letters.pike.status == "paid" and story.money == money + 4, br.state.letters.pike)
	heat = hack.heat
	money = story.money
	br.act("letter", ["marsh", "6"], 1, "booth")
	post.call("marsh")
	check("somebody married to a solicitor doesn't", br.state.letters.marsh.status == "told" and hack.heat >= heat + 20.0 and story.money == money, [heat, hack.heat])
	check("and says so at the window", br.heard("Dr Helen Marsh").contains("letter"))
	br.act("letter", ["hargreaves", "6"], 1, "booth")
	post.call("hargreaves")
	check("somebody who collects debts collects one", story.money == money - 3, story.money)
	hack.heat = 70.0
	br.act("letter", ["simmons", "6"], 1, "booth")
	post.call("simmons")
	check("Keith looks the other way", hack.keith_off and hack.heat < 35.0, hack.heat)
	hack.keith_off = false

	print("---- the pages")
	fresh("prescott")
	var web = os.open_app("browser", {"url": br.URL}).app
	check("the browser opens the board", await until(func(): return web._br_url == br.URL, 15.0), web._br_url)
	web._link_clicked(br.URL + "job?id=prescott")
	check("and a post on it", await until(func(): return web._br_url.ends_with("prescott"), 15.0), web._br_url)
	web._link_clicked(br.URL + "do?more=prescott")
	check("a link haggles, and the page shows it", br.job("prescott").thread.size() == 1 and await until(func(): return "is typing" in web._last_html, 3.0), br.job("prescott"))
	answered(br.job("prescott"))
	br.changed.emit()
	check("their answer comes up by itself", await until(func(): return str(br.job("prescott").thread[1][1]) in web._last_html, 3.0))
	for p in ["/backroom/", "/backroom/job", "/backroom/post", "/backroom/rules"]:
		var html: String = br.page(p, "id=prescott", "booth")
		check("%s is there, and filled in" % p, html.length() > 300 and not html.contains("%s") and not html.contains("%d"))
	check("only night three on, and only there", br.is_ours("bbs.nightowls.net", "/backroom/job") and not br.is_ours("bbs.nightowls.net", "/thread1.html") and not br.is_ours("www.findit.com", "/backroom"))

	print("---- what's kept for tomorrow")
	br.save()
	var kept: Dictionary = sg.story("back_room", {})
	var next = load("res://scripts/story/back_room.gd").new()
	next.setup(story)
	check("deals, files and who's been written to", next.state.deals == br.state.deals and next.state.files == br.state.files and next.state.letters.has("lowe") and "lowe" in next._done, kept.keys())
	next.free()

	print("---- a policeman's post, and the police")
	br.tidy("booth", br.state.files.booth.keys(), [])
	br.tidy("hut", br.state.files.hut.keys(), [])
	os.vfs.empty_bin()
	br._scan()
	money = story.money
	var pj := fresh("plant")
	br.act("more", ["plant"], 1, "booth")
	answered(pj)
	check("he always says yes", int(pj.offer) > br.PLANT_FIRST(pj) and pj.status == "open", pj)
	put("booth", "fenn")
	Engine.time_scale = 12.0
	br.act("send", ["plant", "fenn"], 1, "booth")
	answered(pj)
	check("he doesn't pay", story.money == money and pj.status == "sold", [story.money, money])
	check("they're on their way to the booth", ev.visiting == "booth")
	br.tidy("booth", ["fenn"], [])
	br._scan()
	check("he gets to the booth", await until(func(): return is_instance_valid(ev.police) and ev._police_wait, 30.0))
	check("nothing on it: he goes away again", await until(func(): return ev.visiting == "", 40.0) and not story.ending, [ev.visiting, story.ending])
	await until(func(): return not is_instance_valid(ev.police), 12.0)

	put("hut", "okafor")
	hack.state.via_hut = true
	hack.state.connected = true
	hack._found()
	check("a call traced to the old hut", ev.visiting == "hut" and hack.state.dead)
	story._on_phone(1)
	check("he takes what's on the old PC, and that's all", await until(func(): return ev.visiting == "", 60.0) and br.state.files.hut.is_empty() and not story.ending, [ev.visiting, br.state.files.hut, story.ending])
	if is_instance_valid(ev.police):   # (no need to watch him walk home)
		ev.police.free()

	put("booth", "okafor")
	os.vfs.to_bin("C:\\DOWNLOADS\\OKAFOR_G.TXT")
	br._scan()
	ev.computer_found(false, true)
	check("left in the bin: that's the night gone", await until(func(): return story.ending, 60.0) and br.state.files.booth.get("okafor", "") == "bin", br.state.files.booth)

	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)
