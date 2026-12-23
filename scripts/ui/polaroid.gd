extends Node
## Little instant photos for the journal's Visitors and Guards pages: the person's own 3D model,
## head and shoulders, lit by a camera flash against a breeze-block wall, then given an old
## Polaroid look (warm, washed out, a bit soft, dark corners). Made once and kept.
##
##   polaroids.photo(key, spec_fn) -> Texture2D   # a grey "developing" square until it's ready

const PersonModel := preload("res://scripts/world/person_model.gd")
const PlayerModel := preload("res://scripts/world/player_model.gd")
const SIZE := 192

signal made(key: String)

var _cache := {}         ## key -> ImageTexture
var _queue: Array = []   ## [key, build: Callable -> Node3D]
var _busy := false
var _blank: ImageTexture


func _blank_tex() -> ImageTexture:
	if _blank == null:
		var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
		img.fill(Color(0.32, 0.3, 0.27))
		_blank = ImageTexture.create_from_image(img)
	return _blank


func has(key: String) -> bool:
	return _cache.has(key)


func photo(key: String, build: Callable) -> Texture2D:
	if _cache.has(key):
		return _cache[key]
	for q in _queue:
		if q[0] == key:
			return _blank_tex()
	_queue.append([key, build])
	if not _busy:
		_next()
	return _blank_tex()


## A visitor, from what the journal kept of their arrival.
static func visitor_builder(p: Dictionary) -> Callable:
	return func() -> Node3D:
		var n := PersonModel.from_arrival(p, false)
		return n


static func guard_builder(index: int) -> Callable:
	return func() -> Node3D:
		return PlayerModel.build(index, false)


## Roy: the photo cut out of his MISSING poster.
func roy() -> Texture2D:
	if _cache.has("roy"):
		return _cache.roy
	var src: Texture2D = load("res://assets/textures/poster_missing.png")
	var img := src.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var w := img.get_width()
	var h := img.get_height()
	var r := Rect2i(int(w * 0.215), int(h * 0.215), int(w * 0.57), int(w * 0.57))
	var crop := img.get_region(r)
	crop.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	_age(crop, 0.55)
	_cache.roy = ImageTexture.create_from_image(crop)
	return _cache.roy


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var q: Array = _queue.pop_front()
	var key: String = q[0]
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE * 2, SIZE * 2)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.2, 0.2, 0.22)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.48, 0.45)
	e.ambient_light_energy = 0.35
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	vp.add_child(env)
	# A breeze-block wall behind them, a little out of focus.
	var wall := MeshInstance3D.new()
	var wm := QuadMesh.new()
	wm.size = Vector2(3, 3)
	wall.mesh = wm
	wall.position = Vector3(0, 1.6, -0.7)
	wall.material_override = MK.mat(Color(0.42, 0.43, 0.42), "concrete", 0.95)
	vp.add_child(wall)
	var person: Node3D = (q[1] as Callable).call()
	vp.add_child(person)
	person.rotation.y = deg_to_rad(randf_range(-14.0, 14.0))
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0.0, 1.62, 0.95)
	vp.add_child(cam)
	cam.look_at(Vector3(0.0, 1.6, 0.0))
	cam.current = true
	# The flash: a hard light from the camera, a softer fill, and a hint of rim.
	var flash := OmniLight3D.new()
	flash.position = Vector3(0.05, 1.7, 0.9)
	flash.omni_range = 4.0
	flash.light_energy = 1.25
	flash.light_color = Color(1.0, 0.97, 0.9)
	flash.shadow_enabled = true
	vp.add_child(flash)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-0.6, 2.0, -0.4)
	rim.omni_range = 2.0
	rim.light_energy = 0.7
	rim.light_color = Color(0.7, 0.8, 1.0)
	vp.add_child(rim)
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img != null and not img.is_empty():
		img.convert(Image.FORMAT_RGB8)
		img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		_age(img, 0.0)
		_cache[key] = ImageTexture.create_from_image(img)
		made.emit(key)
	_next()


## The instant-film look: warm highlights, lifted greenish shadows, lower contrast, a flash
## hotspot, dark corners and a little grain. `fade` washes it out further (an old photo).
static func _age(img: Image, fade: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var rng := RandomNumberGenerator.new()
	rng.seed = w * 31 + h
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			var u := (float(x) / w - 0.5) * 2.0
			var v := (float(y) / h - 0.45) * 2.0
			var d := u * u + v * v
			var lum := c.get_luminance()
			# Curves: lift the blacks (teal), soften the whites (cream).
			c = c.lerp(Color(lum, lum, lum), 0.18 + fade * 0.4)
			c = Color(c.r * 0.86 + 0.09, c.g * 0.84 + 0.085, c.b * 0.76 + 0.075)
			c = c.lerp(Color(1.0, 0.93, 0.8), 0.06 + fade * 0.25)
			# Flash hotspot and vignette.
			var k := exp(-d * 1.6) * 0.12 - d * 0.16
			c = Color(c.r + k, c.g + k * 0.95, c.b + k * 0.85)
			var g := rng.randf_range(-0.025, 0.025)
			img.set_pixel(x, y, Color(clampf(c.r + g, 0, 1), clampf(c.g + g, 0, 1), clampf(c.b + g, 0, 1)))
