extends Node
## Your nerves. When somebody who mustn't see gets near, you can hear your own heart: slow at first, then
## not. The edges of what you can see close in a little with it. And if a car pulls in while you're stood at
## an open boot, you know about it.
##
## It never beats for nothing. What counts:
##   - the police (or the supervisor) coming towards you while you're at an open boot or carrying something
##   - the police getting close to a boot that's open, wherever you are
##   - a car's owner on the way back to the one you're at
##   - in the hut: somebody at the door, and something in there they'd find
##
## CO-OP: every machine works it out for its own guard. Nothing is sent.

const AT := 3.6               ## metres from an open boot that's "at it"
const NEAR := 4.0             ## as bad as it gets
const FAR := 16.0             ## and where it starts
const SLOW := 64.0            ## beats a minute
const FAST := 134.0

var story
var world
var hud
var worry := 0.0              ## 0..1, eased
var beats := 0                ## (for the test)
var _next := 0.0
var _pulse := 0.0
var _jolt := 0.0
var _arrived := {}            ## cars that have already been seen pulling in
var _edge: TextureRect


func setup(p_story) -> void:
	story = p_story
	world = p_story.world
	hud = p_story.hud
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0.02, 0.0, 0.0, 1))
	g.add_point(0.45, Color(0, 0, 0, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 160
	t.height = 90
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.12, 0.5)
	_edge = TextureRect.new()
	_edge.name = "Nerves"
	_edge.texture = t
	_edge.stretch_mode = TextureRect.STRETCH_SCALE
	_edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.modulate.a = 0.0
	hud.add_child(_edge)
	hud.move_child(_edge, 0)
	_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_cars_pulling_in()
	_jolt = move_toward(_jolt, 0.0, delta * 0.14)
	var want := 0.0 if story.ending else maxf(danger(), _jolt)
	worry = move_toward(worry, want, delta * (0.9 if want > worry else 0.3))
	_pulse = move_toward(_pulse, 0.0, delta * 3.2)
	_edge.modulate.a = worry * (0.55 + 0.3 * _pulse)
	if worry < 0.06:
		_next = 0.0
		return
	_next -= delta
	if _next <= 0.0:
		_next = 60.0 / lerpf(SLOW, FAST, worry)
		_pulse = 1.0
		beats += 1
		world.ambience.play_ui("heartbeat", lerpf(-21.0, -9.0, sqrt(worry)))   # (any louder and it pounds: it can go on for a while)


## How bad is it, right now? 0 (fine) to 1.
func danger() -> float:
	var ev = story.events
	if ev == null or story.roam == null:
		return 0.0
	var me: Vector3 = story.camera.global_position
	var out: bool = story.roam.outside
	var worst := 0.0
	var officer: bool = is_instance_valid(ev.police)
	var sup: Node3D = story.spot_check.man if story.spot_check != null else null
	if out and at_it():
		if officer:
			worst = maxf(worst, _near(ev.police, me))
		if is_instance_valid(sup):
			worst = maxf(worst, _near(sup, me))
	if out and is_instance_valid(ev.owners.figure) and is_instance_valid(ev.owners.car) and ev.owners.car.boot_open \
			and ev.owners.state == "coming" and _flat(ev.owners.car.global_position, me) < 7.0:
		worst = maxf(worst, _near(ev.owners.figure, ev.owners.car.global_position, 20.0))
	# He's about to find one that's open.
	if officer and not ev._diverted:
		for m in open_boots():
			worst = maxf(worst, _near(ev.police, m.global_position) * 0.7)
	# In the hut, with something to hide, and somebody coming to look.
	if not out and not story.guest and not ev._booth_hot().is_empty():
		if officer and ev._diverted:
			worst = maxf(worst, _near(ev.police, world.booth.global_position, 20.0) * 0.9)
		if is_instance_valid(sup) and story.spot_check.state in ["walking", "door", "waiting", "inside"]:
			worst = maxf(worst, _near(sup, world.booth.global_position) * 0.9)
	return worst


## Would it look bad if somebody saw you now?
func at_it() -> bool:
	for id in story.carrying:
		if not BootItems.is_story(id):
			return true
	return _at_a_boot()


func _at_a_boot() -> bool:
	if story.roam == null or not story.roam.outside:
		return false
	for m in open_boots():
		if _flat(m.global_position, story.camera.global_position) < AT:
			return true
	return false


func open_boots() -> Array:
	return story.events.owners._cars().filter(func(m): return m.boot_open)


func _cars_pulling_in() -> void:
	for c in get_tree().get_nodes_in_group("splash_car"):
		if c.get("state") != "approach" or _arrived.has(c.get_instance_id()):
			continue
		_arrived[c.get_instance_id()] = true
		if _at_a_boot() and not story.ending:
			_jolt = 0.65
			hud.notify_local("Headlights. Somebody's pulling in, and you're stood at an open boot.", 4.0)


func _near(n: Node3D, p: Vector3, far := FAR) -> float:
	return clampf((far - _flat(n.global_position, p)) / (far - NEAR), 0.0, 1.0)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
