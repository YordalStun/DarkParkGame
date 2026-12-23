extends SceneTree
## Finds surfaces that would flicker (see scripts/bot/surface_scan.gd). Builds the real world for one night.
##
##   godot --headless --path . -s tools/overlap_test.gd -- --night=4


func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await create_timer(8.0).timeout
	var scan = load("res://scripts/bot/surface_scan.gd").new()
	var bad: Array = scan.run(root.get_node("Main").world)
	for line in bad:
		print("  FAIL  ", line)
	print("  %d faces in %d objects, %d flickering" % [scan.faces(), scan.objects(), bad.size()])
	print("RESULT: ", "PASS" if bad.is_empty() else "FAIL")
	quit(0 if bad.is_empty() else 1)
