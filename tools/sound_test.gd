extends SceneTree
## Every sound the game asks for is there, everything that's there is used, and the credits know
## about all of it.   godot --headless --path . -s tools/sound_test.gd
const DIR := "res://assets/audio/"
## Started by name from a variable (radio.gd's playlist, the journal's own sounds...).
const BY_NAME := ["radio_1", "radio_2", "radio_3", "radio_4", "radio_5"]
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _scripts(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(d)))
	return out


func _initialize() -> void:
	var have := {}
	for f in DirAccess.get_files_at(DIR):
		if f.get_extension() in ["ogg", "wav"]:
			have[f.get_basename()] = f
	check(have.size() > 60, "%d sounds in the folder" % have.size())

	var code := ""
	for p in _scripts("res://scripts"):
		code += FileAccess.get_file_as_string(p) + "\n"
	var variants: Dictionary = load("res://scripts/world/ambience.gd").get_script_constant_map().VARIANTS

	# What the code asks for by name.
	var asked := {}
	var re := RegEx.new()
	for pat in ["(?:play_at|play_ui|_loop2d|_loop3d|_one_shot_3d|_one_shot|_stream|_player|os\\.play|sound\\.emit|_sfx)\\(\"([a-z0-9_]+)\"",
			"play_(?:at|ui)\\(\"[a-z0-9_]+\" if [^\"]+ else \"([a-z0-9_]+)\"", "res://assets/audio/([a-z0-9_]+)\\.(?:ogg|wav)"]:
		re.compile(pat)
		for m in re.search_all(code):
			asked[m.get_string(1)] = true
	var missing := []
	for n in asked:
		if variants.has(n):
			for i in int(variants[n]):
				if not have.has("%s_%d" % [n, i + 1]):
					missing.append("%s_%d" % [n, i + 1])
		elif not have.has(n):
			missing.append(n)
	check(asked.size() > 40, "the scripts ask for %d sounds by name" % asked.size())
	check(missing.is_empty(), "every one of them exists %s" % [missing])

	# Everything in the folder is wanted by something, loads, and is credited.
	var credits := FileAccess.get_file_as_string(DIR + "CREDITS.md")
	var unused := []
	var bad := []
	var uncredited := []
	for n in have:
		var stem: String = n
		var cut: int = n.rfind("_")
		if cut > 0 and n.substr(cut + 1).is_valid_int() and variants.has(n.left(cut)):
			stem = n.left(cut)
		if not BY_NAME.has(n) and not code.contains("\"" + stem + "\"") and not code.contains("/" + stem + "."):
			unused.append(n)
		var s := load(DIR + have[n]) as AudioStream
		if s == null or s.get_length() <= 0.01:
			bad.append(n)
		if not credits.contains(stem):
			uncredited.append(n)
	check(unused.is_empty(), "nothing in the folder is left over %s" % [unused])
	check(bad.is_empty(), "they all load %s" % [bad])
	check(uncredited.is_empty(), "the credits list them all %s" % [uncredited])

	# No filter may be set above half the device's rate, whatever the device (see ambience.gd).
	var A = load("res://scripts/world/ambience.gd")
	A.setup_buses()
	var high := []
	for b in AudioServer.bus_count:
		for e in AudioServer.get_bus_effect_count(b):
			var fx := AudioServer.get_bus_effect(b, e)
			if fx is AudioEffectFilter and fx.cutoff_hz > A.MAX_FILTER_HZ:
				high.append("%s %s %.0f" % [AudioServer.get_bus_name(b), fx.get_class(), fx.cutoff_hz])
	check(high.is_empty(), "no bus has a filter that could run away on a headset %s" % [high])
	var p3 := AudioStreamPlayer3D.new()
	await process_frame   # (nothing is in the tree before the first frame)
	root.add_child(p3)
	check(p3.attenuation_filter_cutoff_hz <= A.MAX_FILTER_HZ, "nor has any 3D sound (%.0f Hz)" % p3.attenuation_filter_cutoff_hz)
	re.compile("cutoff_hz *= *[^\\n]*?([0-9]{4,}(?:\\.[0-9]+)?)")
	for m in re.search_all(code):
		if float(m.get_string(1)) > A.MAX_FILTER_HZ:
			high.append(m.get_string())
	check(high.is_empty(), "and none is moved there later %s" % [high])

	# The voices: the same person always sounds the same, whatever the subtitle calls them.
	var B = load("res://scripts/ui/babble.gd")
	check(B.voice("Woman") == B.voice("Margaret"), "the woman on the phone is Margaret all along")
	check(B.voice("Ward 7") == B.voice("Sister Okafor"), "Ward 7 is Sister Okafor")
	check(B.voice("Dale") != B.voice("Officer"), "Dale doesn't sound like the police")
	check(B.voice("Some Stranger") == B.voice("Some Stranger"), "a stranger keeps their voice")
	var w: AudioStreamWAV = B.make("Evening. All quiet?", "Dale")
	check(w.get_length() > 0.5 and w.get_length() < 4.0, "a short line is a short noise (%.1f s)" % w.get_length())
	var peak := 0
	for i in range(0, w.data.size() - 1, 2):
		peak = maxi(peak, absi(w.data.decode_s16(i)))
	check(peak < 24000 and peak > 3000, "and not a loud one (peak %d)" % peak)
	# (Closing the game while a voice was still being made used to crash it.)
	B.ask("Evening. The hospital says somebody on this line's been in their computer.", "Officer", func(_w): pass)
	B.finish()
	check(B._busy.is_empty(), "a voice that's still being made is finished before the game closes")
	check(load("res://scripts/ui/hud.gd").source_code.contains("func _exit_tree() -> void:\n\tBabble.finish()"), "and the game asks for that when it closes")
	print("RESULT: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
