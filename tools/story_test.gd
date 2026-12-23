extends SceneTree
## Reads every line the game can say or show on nights 1 to 12 and checks that the story agrees with
## itself: dates, who's who, calls that used to be word for word the same every night.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/story_test.gd

var _bad := 0


func check(what: String, cond: bool, info = "") -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  -> " + str(info)))
	if not cond:
		_bad += 1


func texts(x) -> String:
	var out := ""
	if x is String:
		return x + "\n"
	if x is Array:
		for v in x:
			out += texts(v)
	elif x is Dictionary:
		for k in x:
			out += texts(x[k])
	return out


func _initialize() -> void:
	await process_frame
	var sg = root.get_node("/root/SaveGame")
	var clock = root.get_node("/root/NightClock")
	var Shift = load("res://scripts/story/shift.gd")
	var N3 = load("res://scripts/story/dialogs/night_three.gd")
	var N2 = load("res://scripts/story/night_two.gd")
	var Doris = load("res://scripts/story/dialogs/doris.gd")
	var Journal = load("res://scripts/story/journal.gd")
	var Mail = load("res://scripts/desktop/apps/mail.gd")
	var VFS = load("res://scripts/desktop/vfs.gd")
	var Web = load("res://scripts/desktop/web_pages.gd")
	var Dialog = load("res://scripts/story/dialog.gd")
	sg.new_game(1)

	# Margaret Kessler: a different call each night, and only once is it the first in two weeks.
	var calls := {}
	var shift = Shift.new()
	for n in [1, 2, 3, 4, 5]:
		for d in ["admitted", "refused"]:
			shift.night = n
			shift._kessler_res = {"decided": d}
			calls["%d %s" % [n, d]] = texts(shift._kessler_call())
	var seen := {}
	for k in calls:
		seen[calls[k]] = true
	check("Margaret never makes the same call twice (nights 1 to 5)", seen.size() == 9, seen.size())
	check("'first time in two weeks' is only said once", calls.keys().filter(func(k): return calls[k].contains("two weeks")).all(func(k): return k.begins_with("1 ")))

	# The people at the window, nights three to twelve.
	for n in range(3, 13):
		var all := ""
		for go in 12:   # (the pool's shuffled)
			var arr: Array = N3.arrivals(Shift.ARRIVALS, n)
			all += texts(arr)
			for p in arr:
				if p.has("convo"):
					var errs: Array = Dialog.validate(p.convo)
					if not errs.is_empty():
						check("conversation %s" % p.convo.id, false, errs)
		all += texts(N3.dale_call(n)) + texts(N3.ward_call(n)) + texts(N3.date_for(n))
		if n > 3:
			var bad := []
			for w in ["for a Sunday", "Sorry about last night", "full moon", "Friday the thirteenth"]:
				if all.contains(w):
					bad.append(w)
			check("night %d: nothing left over from another night" % n, bad.is_empty(), bad)
	var robbed := texts(N3.arrivals(Shift.ARRIVALS, 5, {"Michael Adeyemi": ["guitar"], "Dr Helen Marsh": ["camera"]}))
	for i in 12:
		robbed += texts(N3.arrivals(Shift.ARRIVALS, 5, {"Michael Adeyemi": ["guitar"], "Dr Helen Marsh": ["camera"]}))
	check("once it's stolen they stop saying it's in the boot", not robbed.contains("Guitar's in the boot") and not robbed.contains("camera bag") \
		and robbed.contains("had my guitar") and robbed.contains("husband's camera"))

	# Dates and places, everywhere they're written down.
	var paper := texts(Shift.LOGBOOK_PAGE) + texts(Mail.DEFAULT_MAIL) + texts(Mail.LATER_MAIL) + texts(VFS.SHIFT_NOTES) + texts(VFS.KESSLER)
	check("Kessler's logbook doesn't know about the flood (it came after he'd gone)", not Shift.LOGBOOK_PAGE.contains("flood") and Shift.LOGBOOK_PAGE.contains("Fri 29"))
	var journal_src: String = FileAccess.get_file_as_string("res://scripts/story/journal.gd") + FileAccess.get_file_as_string("res://scripts/ui/journal_ui.gd")
	check("everywhere agrees it's Booth 2", not (paper + journal_src).contains("Booth 1"))
	check("the cameras are never said to be down", not (paper + FileAccess.get_file_as_string("res://scripts/ui/crt_terminal.gd")).contains("are down") \
		and not FileAccess.get_file_as_string("res://scripts/ui/crt_terminal.gd").contains("NO SIGNAL"))
	sg.set_progress(8, 4)
	for t in [[23, 30], [3, 0]]:
		clock.set_time(t[0], t[1])
		check("the newsletter's footer has tonight's date (at %02d:%02d)" % t, str(Doris.newsletter()[2]).contains("16/10/89"), Doris.newsletter()[2])
	var pages := ""
	for k in Web._SITES:
		pages += Web.get_page("http://" + str(k), {})
	check("every web page loads", not pages.contains("{{HACKER") and not pages.contains("{{FORECAST"), "")
	check("only one Biscuit (Kevin's dog)", not pages.contains("Biscuit"))
	check("the forecast isn't still Friday's", not pages.contains("Friday the 13th brings"))
	check("the detective isn't Dr Marsh's namesake", not pages.contains("Inspector Marsh"))
	check("Sister Okafor is on Ward Seven every night", texts(N2.ward_call()).contains("Ward Seven") and texts(N3.ward_call(3)).contains("Ward Seven") and texts(N3.ward_call(4)).contains("Ward Seven"))
	shift.free()
	print("RESULT ", "PASS" if _bad == 0 else "FAIL (%d)" % _bad)
	quit(1 if _bad else 0)
