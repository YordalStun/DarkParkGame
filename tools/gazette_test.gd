extends SceneTree
## Checks the Ashford Gazette: what gets into it, what doesn't, and that it fits on the page.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/gazette_test.gd
const G := "res://scripts/story/gazette.gd"
var _bad := 0
var _n := 0
var sg


func check(label: String, cond: bool, info = "") -> void:
	_n += 1
	print(("PASS " if cond else "FAIL ") + label + ("" if cond else "  " + str(info)))
	if not cond:
		_bad += 1


func load_night(n: int):
	sg.set_progress(8, n)
	sg.skip_title = true
	if current_scene:
		current_scene.queue_free()
		await process_frame
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	while main.story == null or not main._loaded:
		await process_frame
	main.story._to_end = "test"
	return main


## Anything on the page that's cut off or sitting on something else.
func trouble(news: Panel) -> String:
	var rects := []
	for l in news.get_children():
		if l is Label:
			var font: Font = l.get_theme_font("font")
			var h: float = font.get_multiline_string_size(l.text, l.horizontal_alignment, l.size.x, l.get_theme_font_size("font_size")).y
			var r := Rect2(l.position, Vector2(l.size.x, h))
			if r.end.y > news.size.y - 14.0 or r.end.x > news.size.x - 20.0:
				return "off the page: " + l.text.left(40)
			for o in rects:
				if (o[0] as Rect2).grow(-1.5).intersects(r) and not r.position.y < 110.0:
					return "'%s' on top of '%s'" % [l.text.left(30), str(o[1]).left(30)]
			rects.append([r, l.text])
	return ""


func _initialize() -> void:
	await process_frame
	sg = root.get_node("/root/SaveGame")
	Engine.time_scale = 4.0
	sg.new_game(1)
	var Gz = load(G)
	var Pages = load("res://scripts/desktop/web_pages.gd")

	print("---- quiet nights")
	var heads := {}
	var bad := []
	var main = await load_night(1)
	var story = main.story
	for n in range(1, 13):
		sg.data.night = n
		var p: Dictionary = Gz.front()
		heads[p.head] = true
		story._read_paper()
		var t := trouble(story.inspect._news)
		if t != "":
			bad.append([n, t])
		story.inspect.close("done")
	check("every night has a paper, and they're not all the same", heads.size() >= 6, heads.keys())
	check("...it all fits on the page", bad.is_empty(), bad)
	check("night one doesn't know anything yet", Gz.web_page() == "" and Gz.dale_lines().is_empty())
	check("every single thing you can steal has somebody missing it", BootItems.ITEMS.keys().all(func(id): return Gz.QUOTES.has(id)))

	print("---- stealing something")
	main = await load_night(4)
	story = main.story
	var car = main.world.lot.cars[1]
	car.set_meta("gone", ["toolbox", "tv"])
	car.boot_owner = "Janet Lowe"
	story._in_the_paper(car, false)
	check("tonight's paper hasn't got it", Gz.thefts().is_empty())
	sg.data.night = 5
	var f: Dictionary = Gz.front()
	check("tomorrow's has", f.head == "THIEF TAKES PORTABLE TV FROM LOT C CAR", f.head)
	check("...whose, and what", "Janet Lowe, who works at the hospital" in f.body and "A toolbox and a portable TV are gone" in f.body, f.body)
	check("...and what they think about it", f.quote == Gz.QUOTES.tv, f.quote)
	var web: String = Pages.get_page("http://www.ashfordgazette.com/", {})
	check("it's on the web as well", "Thief takes portable TV from Lot C car" in web and "lotctheft.html" in web and not "{{" in web.replace("{{DATE}}", "").replace("{{WEATHER}}", ""))
	check("...the whole story", f.quote in Pages.get_page("http://www.ashfordgazette.com/lotctheft.html", {}))
	var d: Array = Gz.dale_lines()
	check("Dale's read it", d.size() == 2 and "Thief takes portable TV" in d[0][1], d)
	sg.data.night = 6
	check("the day after that it's forgotten", Gz.thefts().is_empty() and Gz.dale_lines().is_empty() and not "404" in web)
	check("...and the page has gone", not f.quote in Pages.get_page("http://www.ashfordgazette.com/lotctheft.html", {}))

	print("---- a bad night")
	sg.data.night = 6
	for i in 4:
		Gz.record({"k": "theft", "who": ["", "Michael Adeyemi", "", "Sandra Pike"][i], "van": i == 0, "open": i == 2,
			"ids": [["vcr", "camcorder", "golf", "typewriter", "boombox"], ["guitar"], [], ["records", "fishing", "suitcase"]][i]})
	Gz.record({"k": "files"})
	sg.set_story("radio_link")
	check("while it's still tonight, you're reading about last night", Gz.thefts().is_empty())
	sg.data.night = 7
	f = Gz.front()
	check("four in one night is the headline", f.head == "FOUR CARS ROBBED IN ONE NIGHT AT LOT C", f.head)
	check("Michael's guitar has his name in it", f.quote == Gz.OWNER_QUOTES["Michael Adeyemi"], f.quote)
	check("the police have started counting", "It isn't the first time" in f.body, f.body)
	check("somebody's file is on the front page too", "FILE" in f.second[0], f.second)
	check("and the tellies on Mill Road", "tellies" in f.briefs[0], f.briefs)
	story._read_paper()
	check("the longest one still fits", trouble(story.inspect._news) == "", trouble(story.inspect._news))
	story.inspect.close("done")

	print("---- getting it wrong, getting away with it")
	main = await load_night(8)
	story = main.story
	sg.begin_night()
	Gz.record({"k": "theft", "who": "", "van": false, "ids": ["radio"], "open": false})
	sg.undo_night()
	sg.data.night = 9
	check("a night you had to start again was never in the paper", Gz.thefts().is_empty(), sg.story("gazette"))
	var desk: Label3D = main.world.props.paper.get_node("Headline")
	check("the headline's on the desk", desk.text != "", desk.text)
	sg.data.night = 8
	var json: Dictionary = JSON.parse_string(JSON.stringify(sg.story("gazette", {})))
	sg.set_story("gazette", {})
	story._guest_story("gazette", [json, true]) if story.has_method("_guest_story") else story.guest_event("gazette", [json, true])
	check("a guest's paper says the same (and survives the post)", Gz.front().head == desk.text and "tellies" in Gz.front().briefs[0], [Gz.front().head, desk.text])

	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)
