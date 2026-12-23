extends Control
## The little animated picture of the radio link: the booth on the left, the old hut on the right, a mast
## on each, and whatever's going over the air between them. Used by the set-up window (link_setup.gd) and
## by HutNet (apps/hutnet.gd). Set the vars; it redraws itself.

const W95 := preload("res://scripts/desktop/w95.gd")

var signal_k := 1.0          ## 0..1
var lost := false            ## lightning's knocked it out
var calling := false         ## looking for the other end: rings go out, nothing's settled yet
var linked := true
var flow := ""               ## "hut" or "booth": a file's on its way there
var line := true             ## the booth's sharing its phone line
var show_line := true        ## draw the phone line at all (not while it's being set up)
var on_line := false         ## the old PC's using the internet or the hospital's gateway

var _t := 0.0
var _stars: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 34:
		_stars.append(Vector2(rng.randf(), rng.randf() * 0.72))


func _process(delta: float) -> void:
	_t += delta
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var ground := h - 16.0
	draw_rect(Rect2(0, 0, w, h), Color8(0, 0, 48))
	draw_rect(Rect2(0, h * 0.55, w, h * 0.45), Color8(0, 0, 72))
	for i in _stars.size():
		var s: Vector2 = _stars[i]
		if fmod(_t * 0.7 + i * 0.37, 3.0) > 0.25:
			draw_rect(Rect2((s * Vector2(w, h)).floor(), Vector2(1, 1)), Color8(150, 150, 190) if i % 3 else Color.WHITE)
	draw_rect(Rect2(0, ground, w, 16), Color8(16, 48, 32))
	draw_rect(Rect2(0, ground, w, 1), Color8(48, 96, 64))
	var a := Vector2(w * 0.24, ground)      # the feet of the two masts
	var b := Vector2(w * 0.8, ground)
	_hut(Vector2(a.x - 34, ground), Color8(168, 160, 136), true)
	_hut(Vector2(b.x + 34, ground), Color8(80, 104, 80), false)
	var ta := _mast(a, linked or calling)
	var tb := _mast(b, linked)
	if show_line:
		_phone_line(Vector2(a.x - 52, ground), ground)
	# What's in the air: rings from whichever end's talking, and the packets.
	var col := Color8(255, 224, 64) if signal_k > 0.6 else (Color8(255, 160, 32) if signal_k > 0.35 else Color8(255, 80, 32))
	if lost:
		_zigzag((ta + tb) * 0.5)
	elif calling:
		_rings(ta, col, 1.0, w)
		_rings(tb, col, -1.0, w)
	elif linked:
		var from := tb if flow == "booth" else ta
		var to := ta if flow == "booth" else tb
		var busy := flow != "" or on_line
		if flow == "" and on_line:
			from = ta if fmod(_t, 3.0) < 1.9 else tb
			to = tb if from == ta else ta
		if busy:
			_rings(from, col, signf(to.x - from.x), w)
			_packets(from, to)
		else:   # idle: a dotted line and a blip each way now and then
			for i in 26:
				var p := _arc(ta, tb, i / 25.0)
				if i % 2 == 0:
					draw_rect(Rect2(p.floor(), Vector2(2, 1)), Color(col, 0.35 + 0.3 * signal_k))
			var k := fmod(_t * 0.35, 2.0)
			var q := _arc(ta, tb, k if k < 1.0 else 2.0 - k)
			draw_rect(Rect2(q.floor() - Vector2(1, 1), Vector2(3, 3)), Color.WHITE)
	var f := W95.font("sans")
	draw_string(f, Vector2(a.x - 78, h - 4), "BOOTH2-PC", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
	draw_string(f, Vector2(b.x + 8, h - 4), "OLD-PC", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)


## A hut with a lit window and a computer in it (foot-middle at `at`).
func _hut(at: Vector2, col: Color, booth: bool) -> void:
	var r := Rect2(at.x - 22, at.y - 30, 44, 30)
	draw_rect(r, col)
	draw_rect(Rect2(r.position.x, r.position.y, 2, 30), col.lightened(0.25))
	draw_rect(Rect2(r.end.x - 3, r.position.y, 3, 30), col.darkened(0.35))
	draw_rect(Rect2(at.x - 26, at.y - 35, 52, 5), Color8(56, 56, 64) if booth else Color8(40, 40, 40))
	var win := Rect2(at.x - 15, at.y - 25, 22, 14)
	draw_rect(win, Color8(255, 216, 120) if booth else Color8(120, 104, 56))
	draw_rect(Rect2(at.x + 10, at.y - 24, 8, 24), col.darkened(0.45))
	# The monitor in the window.
	draw_rect(Rect2(at.x - 10, at.y - 21, 11, 9), Color8(176, 176, 168))
	draw_rect(Rect2(at.x - 9, at.y - 20, 9, 6), Color8(0, 128, 128) if fmod(_t, 1.6) < 1.4 else Color8(64, 176, 176))
	draw_rect(win, Color8(32, 32, 32), false, 1.0)


## A mast with its aerial; returns where the aerial's tip is.
func _mast(at: Vector2, on: bool) -> Vector2:
	var top := at - Vector2(0, 48)
	draw_rect(Rect2(at.x - 1, at.y - 48, 2, 48), Color8(168, 168, 176))
	draw_rect(Rect2(at.x - 4, at.y - 24, 8, 7), Color8(112, 112, 120))
	draw_rect(Rect2(at.x + 1, at.y - 21, 2, 2), Color8(255, 128, 32) if on else Color8(64, 32, 16))
	draw_line(top, top - Vector2(0, 16), Color8(224, 224, 232), 1.0)
	for s in [-1.0, 1.0]:
		draw_line(top, top + Vector2(7 * s, 4), Color8(200, 200, 208), 1.0)
	if on and fmod(_t, 1.6) < 0.9:
		draw_rect(Rect2(top.x - 2, top.y - 2, 4, 4), Color8(255, 32, 32))
	return top - Vector2(0, 10)


func _arc(a: Vector2, b: Vector2, k: float) -> Vector2:
	return a.lerp(b, k) - Vector2(0, sin(k * PI) * 18.0)


func _rings(at: Vector2, col: Color, dir: float, w: float) -> void:
	for i in 4:
		var k := fmod(_t * 0.7 + i * 0.25, 1.0)
		var r := 6.0 + k * w * 0.26
		var mid := 0.0 if dir > 0.0 else PI
		draw_arc(at, r, mid - 0.62, mid + 0.62, 14, Color(col, (1.0 - k) * (0.35 + 0.65 * signal_k)), 2.0 if k < 0.5 else 1.0)


## Little sheets of paper hopping across.
func _packets(from: Vector2, to: Vector2) -> void:
	for i in 5:
		var k := fmod(_t * (0.18 + 0.32 * signal_k) + i * 0.2, 1.0)
		var p := (_arc(from, to, k) + Vector2(0, sin(_t * 9.0 + i) * 1.0)).floor()
		draw_rect(Rect2(p - Vector2(4, 5), Vector2(8, 10)), Color.WHITE)
		draw_rect(Rect2(p - Vector2(4, 5), Vector2(8, 10)), Color8(64, 64, 96), false, 1.0)
		for l in 3:
			draw_rect(Rect2(p + Vector2(-2, -3 + l * 2), Vector2(4, 1)), Color8(96, 96, 160))


## The booth's telephone wire, off to the left: dots run along it while the line's shared.
func _phone_line(at: Vector2, ground: float) -> void:
	var pole := Vector2(12, ground - 40)
	draw_rect(Rect2(pole.x - 1, pole.y, 2, 40), Color8(96, 72, 48))
	draw_rect(Rect2(pole.x - 6, pole.y + 3, 12, 2), Color8(96, 72, 48))
	var hook := Vector2(at.x - 10, ground - 33)
	var last := pole + Vector2(5, 3)
	for i in range(1, 9):
		var k := i / 8.0
		var p := (pole + Vector2(5, 3)).lerp(hook, k) + Vector2(0, sin(k * PI) * 5.0)
		draw_line(last, p, Color8(144, 144, 144), 1.0)
		last = p
	if line and on_line:
		var q := (pole + Vector2(5, 3)).lerp(hook, fmod(_t * 0.9, 1.0))
		draw_rect(Rect2(q + Vector2(-1, 2), Vector2(3, 3)), Color8(96, 255, 96))
	if not line:
		var c := (pole + hook) * 0.5 + Vector2(2, 6)
		draw_line(c - Vector2(5, 5), c + Vector2(5, 5), Color8(255, 48, 48), 2.0)
		draw_line(c - Vector2(5, -5), c + Vector2(5, -5), Color8(255, 48, 48), 2.0)


func _zigzag(at: Vector2) -> void:
	if fmod(_t, 0.6) > 0.42:
		return
	var p := at + Vector2(8, -34)
	for d in [Vector2(-10, 14), Vector2(7, 2), Vector2(-12, 18)]:
		draw_line(p, p + d, Color8(255, 255, 160), 2.0)
		p += d
	var f := W95.font("sansb")
	draw_string(f, at + Vector2(-32, 24), "NO CARRIER", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(255, 96, 96))


## Five bars, like a tape deck's meter. Draw it on any control at `pos`.
static func bars(ci: Control, pos: Vector2, k: float) -> void:
	for i in 5:
		var hgt := 5.0 + i * 4.0
		var r := Rect2(pos + Vector2(i * 9.0, 21.0 - hgt), Vector2(7, hgt))
		var on := k > (i + 0.35) / 5.0 or (i == 0 and k > 0.02)
		var col := Color8(0, 144, 0) if k > 0.6 else (Color8(208, 144, 0) if k > 0.35 else Color8(192, 0, 0))
		ci.draw_rect(r, col if on else Color8(160, 160, 160))
		ci.draw_rect(r, Color8(64, 64, 64), false, 1.0)
