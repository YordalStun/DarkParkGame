extends SceneTree
## Checks the hospital hack rules without a window.
##   godot --headless --path . -s tools/hack_test.gd
var Hack

var _ok := true


class FakeStory extends Node:
	var risk := 0
	var flags := {}
	var arrivals: Array = [{"name": "Kevin Platt", "staff_no": "40612", "reg": "B908 RWD"}]
	var hack: Node
	func add_risk(n: int) -> void:
		risk = clampi(risk + n, 0, 100)
		if risk >= 100 and not hack.state.dead:
			hack.caught()


func _check(label: String, cond: bool, info = "") -> void:
	print(("PASS " if cond else "FAIL ") + label + ("" if cond else "  " + str(info)))
	_ok = _ok and cond


func _initialize() -> void:
	Hack = load("res://scripts/story/hack.gd")   # loaded at run time so the autoloads exist
	var st := FakeStory.new()
	root.add_child(st)
	var h: Node = Hack.new()
	root.add_child(h)
	h.setup(st)
	st.hack = h

	_check("not installed at first", not h.installed)
	h.pc_owner = 2
	_check("another player can't run the installer", not h.install(1).ok and not h.installed)
	h.pc_owner = 0
	_check("the installer works and marks it installed", h.install(1).ok and h.installed)
	_check("wrong IP gets no answer", not h.connect_to("1.2.3.4", 1).ok and not h.state.connected)
	_check("right IP connects", h.connect_to(Hack.GATEWAY_IP, 1).ok and h.state.connected)
	_check("can't look anybody up before logging in", not h.search("lowe", 1).ok and not h.start_download("lowe", 1).ok)
	var r: Dictionary = h.login("K.PLATT", "rex", 1)
	_check("wrong password refused, 2 tries left", not r.ok and "2 tries" in r.msg, r)
	h.login("K.PLATT", "fido", 1)
	r = h.login("K.PLATT", "spot", 1)
	_check("third wrong try locks the account", "locked" in r.msg.to_lower() and h.state.lock_left > 0.0, r)
	_check("locked: even the right password fails", not h.login("K.PLATT", "biscuit", 1).ok)
	h.state.lock_left = 0.0
	_check("user id and password are not case sensitive", h.login("k.platt", "Biscuit", 1).ok and h.state.logged_in)
	_check("wrong tries added risk", st.risk > 15, st.risk)

	# Looking people up: one at a time, and only by something you know about them.
	var R = h.Records
	_check("a surname finds them, and anybody else with it", h.search("Doyle", 1).ok and h.state.results == ["doyle", "doyle2"], h.state.results)
	_check("so does a number plate, however it's typed", R.search("e412ktv") == ["pike"] and R.search("D310") == ["lowe"] and R.search("F23 HLM") == ["marsh"])
	_check("a staff number", R.search("40115") == ["lowe"])
	_check("a department, a job, a bed", "fenn" in R.search("ward 7") and "okafor" in R.search("sister") and R.search("bed 9") == ["bed9"] and R.search("supervisor") == ["whitcombe"], [R.search("ward 7"), R.search("sister"), R.search("bed 9")])
	_check("two words both have to fit", R.search("dr marsh") == ["marsh2", "marsh"] or R.search("dr marsh") == ["marsh", "marsh2"], R.search("dr marsh"))
	_check("nothing for nonsense", not h.search("zzz", 1).ok and h.state.results.is_empty() and R.search("a").is_empty())
	_check("you can't list the whole hospital", not h.search("ward", 1).ok and h.state.results.is_empty(), h.state.results)
	for id in R.PEOPLE:
		_check("%s: findable, and the file says whose it is" % id, id in R.search(R.PEOPLE[id].no) and R.whose(R.text(id)) == id and R.file_name(id).ends_with(".TXT"))
	h.search("lowe", 1)
	_check("can't download a record you haven't opened", not h.start_download("lowe", 1).ok)
	_check("can't open one that isn't on the list", not h.open_record("doyle", 1).ok)
	_check("open it, and there it is", h.open_record("lowe", 1).ok and h.state.open == "lowe")

	# PC ownership: only the player using the PC may act.
	h.pc_owner = 2
	_check("another player can't act while P2 owns the PC", not h.start_download("lowe", 1).ok and not h.search("doyle", 1).ok)
	_check("the owner can", h.start_download("lowe", 2).ok)
	_check("only one transfer at a time", not h.start_download("lowe", 2).ok)
	for k in 20:
		h._process(1.0)
	var got: float = h.state.progress
	h.hang_up("HUNG UP")
	_check("hanging up half way keeps what's come over", got > 0.1 and is_equal_approx(h.state.partial.lowe, got), h.state.partial)
	h.connect_to(Hack.GATEWAY_IP, 2)
	h.login("K.PLATT", "BISCUIT", 2)
	h.search("lowe", 2)
	h.open_record("lowe", 2)
	r = h.start_download("lowe", 2)
	_check("and it carries on from there", r.ok and h.state.progress >= got, r)

	# Run the download to the end.
	var n := 0
	while h.state.downloading != "" and n < 2000:
		h._process(1.0)
		h.heat = 0.0
		n += 1
	_check("download finishes and is recorded", "lowe" in h.state.downloaded and h.state.downloading == "")
	_check("downloaded file has content", h.file_text("lowe").contains("LOWE, Janet") and h.file_text("lowe").contains("Stock count"))
	_check("can't download the same file twice", not h.start_download("lowe", 2).ok)

	# Being found out, a step at a time.
	var warned := []
	h.warned.connect(func(s): warned.append(s))
	h.heat = 0.0
	h._stage = 0
	h.add_heat(30.0)
	_check("noticed: the login page says so", warned == [1] and h.state.banner == Hack.BANNERS[1], [warned, h.state.banner])
	h._keith_t = 4.0
	h._process(0.1)
	_check("noticed: there's somebody else on the line", h.state.users == 2)
	h.heat = 55.0
	h._keith_t = 0.05
	h._process(0.1)
	_check("watched: Keith asks something", not h.state.keith.is_empty() and h.state.keith.options.size() == 3, h.state.keith)
	var heat: float = h.heat
	_check("the right answer gets rid of him", h.answer_keith(h._keith_right, 2).ok and h.state.keith.is_empty() and h.heat < heat)
	h._ask_keith()
	_check("the wrong one starts a trace", not h.answer_keith((h._keith_right + 1) % 3, 2).ok and h._suspect)
	h._process(5.0)
	_check("which you can hear on the line", h.state.noise > 0.05, h.state.noise)
	h.hang_up("HUNG UP")
	_check("hanging up in time loses them", h.state.noise == 0.0 and not h.state.dead and not h._suspect)
	h.connect_to(Hack.GATEWAY_IP, 2)
	h.login("K.PLATT", "BISCUIT", 2)
	h.heat = 80.0
	h.keith_off = false
	h._ask_keith()
	h._process(Hack.KEITH_SECONDS + 1.0)
	_check("saying nothing to Keith is the wrong answer too", h._suspect and h.state.keith.is_empty())
	var traced := []
	h.found.connect(func(hut): traced.append(hut))
	for k in 60:
		h._process(1.0)
	_check("stay on and they trace it: cut off for the night", traced == [false] and h.state.dead and not h.state.connected, [traced, h.state.noise])
	h.state.dead = false

	# Risk reaching 100 cuts the session for the night.
	st.add_risk(100)
	_check("risk 100 ends the session", h.state.dead and not h.state.connected)
	_check("nothing works afterwards", not h.connect_to(Hack.GATEWAY_IP, 2).ok)

	print("RESULT ", "PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)
