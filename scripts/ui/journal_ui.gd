extends CanvasLayer
## The journal on screen: Dave's worn black pocket notebook, held up in both hands.
##
## J: it comes up out of the pocket, the elastic strap comes off, the cover opens, a few pages
## flick over and it lands on the Objectives spread. Tabs down the left (Objectives, Visitors,
## Guards, Mechanics) turn to their section with a page turn. J, Esc or right click closes it:
## the covers clap shut, the strap goes back on and it goes back down.
##
## Everything is drawn here (no image files): leather, cream lined paper, the flipping pages (a
## strip that curls as it turns), the tabs, the taped-in Polaroids, and the thumbs holding it.
## The world keeps going while it's open.

const Polaroids := preload("res://scripts/ui/polaroid.gd")

const PW := 460.0                     ## one page
const PH := 620.0
const W := PW * 2.0
const LINE0 := 92.0                   ## first ruled line
const LINE := 30.0                    ## ruled line spacing
const MARGIN := 58.0                  ## the red margin, from the page's left edge
const TABS := ["objectives", "visitors", "guards", "mechanics"]
const TAB_NAMES := ["Objectives", "Visitors", "Guards", "Mechanics"]
const TAB_COLS := [Color(0.95, 0.78, 0.3), Color(0.5, 0.68, 0.92), Color(0.55, 0.8, 0.5), Color(0.92, 0.52, 0.46)]
const INK := Color(0.1, 0.14, 0.32)
const PENCIL := Color(0.36, 0.36, 0.38)
const RED := Color(0.72, 0.13, 0.1)
const LEATHER := Color(0.085, 0.078, 0.072)
const LINING := Color(0.2, 0.17, 0.14)
const PAPER := Color(0.95, 0.92, 0.83)

signal opened_changed(open: bool)

var journal                           ## scripts/story/journal.gd
var ambience                          ## for the sounds
var skin := Color(0.88, 0.7, 0.58)    ## this guard's hands
var sleeve := Color(0.13, 0.17, 0.3)
var is_open := false                  ## up (or on its way up)
var busy := false                     ## an animation that can't be interrupted (the open/close itself)
var tab := 0
var selected := {"objectives": "", "visitors": "", "guards": "", "mechanics": ""}

# Animation state (all drawn from these).
var rise := 0.0                       ## 0 = down out of sight, 1 = held up
var open_t := 0.0                     ## the front cover: 0 shut, 1 open
var strap := 0.0                      ## 0 on, 1 off
var left_paper := false               ## a page is lying on the left (else the inside of the cover)
var closing_leaf := -1.0              ## while shutting: the left half's angle (pi = open, 0 = shut)
var sheets: Array = []                ## flipping pages: {"a": angle (0 = on the right, pi = on the left)}
var content_a := 0.0
var tabs_a := 0.0

var _root: Control
var _dim: ColorRect
var _book: Control                    ## the spread, in book coordinates (0,0 = top left of the left page)
var _left: Control
var _right: Control
var _fx: Control
var _tab_btns: Array = []
var _paper_l: ImageTexture
var _paper_r: ImageTexture
var _leather: ImageTexture
var _hand: Font
var _hand_b: Font
var _script: Font
var _tw: Tween
var photos: Node
var _t := 0.0


func _ready() -> void:
	layer = 15   # over the HUD
	_hand = load("res://assets/fonts/Kalam-Regular.ttf")
	_hand_b = load("res://assets/fonts/Kalam-Bold.ttf")
	_script = load("res://assets/fonts/Caveat.ttf")
	photos = Polaroids.new()
	photos.name = "Polaroids"
	add_child(photos)
	photos.made.connect(func(_k):
		if is_open and not busy and tab in [1, 2]:
			_fill())
	_make_textures()

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.0, 0.0, 0.02, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)
	_dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			close())

	_book = Control.new()
	_book.size = Vector2(W, PH)
	_book.pivot_offset = Vector2(W * 0.5, PH)
	_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.draw.connect(_draw_book)
	_root.add_child(_book)
	for i in TABS.size():
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.size = Vector2(70, 128)
		b.position = Vector2(-62, 34 + i * 138)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var idx := i
		b.draw.connect(func(): _draw_tab(b, idx))
		b.pressed.connect(func(): turn_to(idx))
		b.mouse_entered.connect(b.queue_redraw)
		b.mouse_exited.connect(b.queue_redraw)
		_book.add_child(b)
		_tab_btns.append(b)
	_left = Control.new()
	_left.position = Vector2(MARGIN + 6, 18)
	_left.size = Vector2(PW - MARGIN - 30, PH - 40)
	_book.add_child(_left)
	_right = Control.new()
	_right.position = Vector2(PW + MARGIN + 6, 18)
	_right.size = Vector2(PW - MARGIN - 34, PH - 40)
	_book.add_child(_right)
	_fx = Control.new()
	_fx.size = Vector2(W, PH)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	_book.add_child(_fx)
	get_viewport().size_changed.connect(_place)


func setup(p_journal, p_ambience) -> void:
	journal = p_journal
	ambience = p_ambience
	journal.changed.connect(func():
		if is_open and not busy:
			_fill())


# ------------------------------------------------------------------ opening and closing
func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> void:
	if is_open:
		return
	is_open = true
	busy = true
	journal.reading = true
	opened_changed.emit(true)
	_root.visible = true
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	rise = 0.0
	open_t = 0.0
	strap = 0.0
	left_paper = false
	closing_leaf = -1.0
	sheets.clear()
	content_a = 0.0
	tabs_a = 0.0
	tab = 0
	_fill()
	_apply_alpha()
	_sound("journal_out", -4.0)
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.set_parallel(true)
	_tw.tween_method(func(v): rise = v; _redraw(), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_property(_dim, "color:a", 0.5, 0.5)
	_tw.tween_method(func(v): strap = v; _redraw(), 0.0, 1.0, 0.16).set_delay(0.46)
	_tw.tween_callback(_sound.bind("journal_open", -3.0)).set_delay(0.6)
	_tw.tween_method(func(v): open_t = v; _redraw(), 0.0, 1.0, 0.45).set_delay(0.62).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_callback(_sound.bind("journal_flick", -3.0)).set_delay(1.0)
	for i in 5:
		var s := {"a": 0.0}
		_tw.tween_callback(func(): sheets.append(s)).set_delay(1.02 + i * 0.1)
		_tw.tween_method(_sheet_to.bind(s), 0.0, PI, 0.3).set_delay(1.02 + i * 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_method(func(v): content_a = v; tabs_a = v; _apply_alpha(), 0.0, 1.0, 0.25).set_delay(1.55)
	_tw.chain().tween_callback(func(): busy = false)


func _sheet_to(v: float, s: Dictionary) -> void:
	s.a = v
	if v >= PI - 0.001:
		_landed(s)
	_redraw()


func _landed(s: Dictionary) -> void:
	left_paper = true
	sheets.erase(s)


func close() -> void:
	if not is_open or (busy and closing_leaf >= 0.0):
		return
	busy = true
	if _tw:
		_tw.kill()
	sheets.clear()
	left_paper = true
	open_t = 1.0
	strap = 1.0
	rise = maxf(rise, 0.0)
	_tw = create_tween()
	_tw.tween_method(func(v): content_a = v; tabs_a = v; _apply_alpha(), content_a, 0.0, 0.1)
	_tw.tween_callback(func():
		closing_leaf = PI
		_sound("journal_close", -3.0))
	_tw.tween_method(func(v): closing_leaf = v; _redraw(), PI, 0.0, 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tw.tween_callback(func():
		open_t = 0.0
		left_paper = false
		closing_leaf = -1.0)
	_tw.tween_method(func(v): strap = v; _redraw(), 1.0, 0.0, 0.14)
	_tw.set_parallel(true)
	_tw.chain().tween_method(func(v): rise = v; _redraw(), 1.0, 0.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tw.tween_property(_dim, "color:a", 0.0, 0.32)
	_tw.chain().tween_callback(func():
		busy = false
		is_open = false
		journal.reading = false
		_root.visible = false
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		opened_changed.emit(false))


## Turns to a section with one page turn (forwards or backwards).
func turn_to(i: int) -> void:
	if not is_open or busy or i == tab:
		return
	var forward := i > tab
	tab = i
	_sound("journal_page", -5.0)
	var s := {"a": 0.0 if forward else PI}
	sheets.append(s)
	var tw := create_tween()
	# The page going over hides one side: the new writing is under it when it lands.
	if forward:
		_fill(true, false)
	else:
		_fill(false, true)
	tw.tween_method(func(v): s.a = v; _redraw(), s.a, PI - s.a, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		sheets.erase(s)
		_fill()
		_redraw())
	for b in _tab_btns:
		b.queue_redraw()


func _sound(n: String, db: float) -> void:
	if ambience:
		ambience.play_ui(n, db)


func _redraw() -> void:
	_place()
	_book.queue_redraw()
	_fx.queue_redraw()


func _apply_alpha() -> void:
	_left.modulate.a = content_a
	_right.modulate.a = content_a
	for b in _tab_btns:
		b.modulate.a = tabs_a
		b.visible = tabs_a > 0.01


## Where the book is: comes up from below, tilted, and shifts so the closed book is centred.
func _place() -> void:
	var vs := _root.get_viewport_rect().size
	var sc := minf(vs.y / 720.0, vs.x / 1280.0) * 0.9
	var k := rise
	var shift := PW * 0.5 * (1.0 - _cover_open_amount())
	_book.scale = Vector2.ONE * sc * lerpf(0.86, 1.0, k)
	_book.rotation = deg_to_rad(lerpf(-9.0, -1.2, k) + sin(_t * 0.9) * 0.25 * k)
	var centre := Vector2(vs.x * 0.5 + 20.0 * sc, vs.y * 0.5 + 18.0 * sc)
	# The book scales and tilts about its middle (the pivot), so the middle lands at
	# position + pivot whatever the scale; only the closed-book shift is scaled.
	_book.pivot_offset = Vector2(W * 0.5, PH * 0.5)
	var held := centre - _book.pivot_offset - Vector2(shift, 0.0) * _book.scale.x
	var down := held + Vector2(60.0 * sc, vs.y * 0.95)
	_book.position = down.lerp(held, k)


func _cover_open_amount() -> float:
	if closing_leaf >= 0.0:
		return clampf(closing_leaf / PI, 0.0, 1.0)
	return open_t


func _process(delta: float) -> void:
	if not _root.visible:
		return
	_t += delta
	_place()   # (a gentle breathing sway in the hands)


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var does: String = Settings.action_for(event.keycode)
		match KEY_ESCAPE if does == "journal" else KEY_LEFT if does == "left" else KEY_RIGHT if does == "right" else event.keycode:
			KEY_ESCAPE:
				close()
				get_viewport().set_input_as_handled()
			KEY_TAB:
				turn_to((tab + (TABS.size() - 1 if event.shift_pressed else 1)) % TABS.size())
				get_viewport().set_input_as_handled()
			KEY_LEFT:
				turn_to(maxi(0, tab - 1))
				get_viewport().set_input_as_handled()
			KEY_RIGHT:
				turn_to(mini(TABS.size() - 1, tab + 1))
				get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ drawing the book
func _make_textures() -> void:
	_paper_l = ImageTexture.create_from_image(_paper(int(PW), int(PH), 11, false))
	_paper_r = ImageTexture.create_from_image(_paper(int(PW), int(PH), 23, true))
	var lw := int(W + 28)
	var lh := int(PH + 28)
	var img := Image.create(lw, lh, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var nz := FastNoiseLite.new()
	nz.seed = 3
	nz.frequency = 0.09
	var nz2 := FastNoiseLite.new()
	nz2.seed = 8
	nz2.frequency = 0.012
	for y in lh:
		for x in lw:
			var g := nz.get_noise_2d(x, y) * 0.5 + 0.5
			var w := nz2.get_noise_2d(x, y) * 0.5 + 0.5
			var edge := minf(minf(x, lw - 1 - x), minf(y, lh - 1 - y))
			var scuff := clampf(1.0 - edge / 9.0, 0.0, 1.0) * (0.4 + 0.6 * w)
			var v := LEATHER.lerp(Color(0.16, 0.15, 0.14), g * 0.5 + w * 0.25)
			v = v.lerp(Color(0.33, 0.3, 0.27), scuff * 0.55)
			if rng.randf() < 0.002:
				v = v.lightened(0.18)
			img.set_pixel(x, y, v)
	_leather = ImageTexture.create_from_image(img)


func _paper(w: int, h: int, sd: int, right: bool) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var nz := FastNoiseLite.new()
	nz.seed = sd
	nz.frequency = 0.25
	var nz2 := FastNoiseLite.new()
	nz2.seed = sd + 1
	nz2.frequency = 0.008
	var ring_c := Vector2(w * 0.72, h * 0.83) if right else Vector2(-999, -999)
	for y in h:
		for x in w:
			var f := nz.get_noise_2d(x, y) * 0.5 + 0.5
			var big := nz2.get_noise_2d(x, y) * 0.5 + 0.5
			var c := PAPER.darkened(f * 0.035 + big * 0.05)
			# Yellowed at the outer edges, shadowed into the spine.
			var outer := float(w - 1 - x) if right else float(x)
			var spine := float(x) if right else float(w - 1 - x)
			c = c.lerp(Color(0.84, 0.76, 0.58), clampf(1.0 - outer / 26.0, 0.0, 1.0) * 0.35)
			c = c.lerp(Color(0.84, 0.76, 0.58), clampf(1.0 - minf(y, h - 1 - y) / 22.0, 0.0, 1.0) * 0.3)
			c = c.darkened(clampf(1.0 - spine / 60.0, 0.0, 1.0) * 0.28)
			# A faint coffee ring on the right-hand page.
			var d := Vector2(x, y).distance_to(ring_c)
			if absf(d - 46.0) < 3.5:
				c = c.lerp(Color(0.62, 0.45, 0.25), 0.16 * (1.0 - absf(d - 46.0) / 3.5) * (0.6 + 0.4 * big))
			img.set_pixel(x, y, c)
	return img


func _draw_book() -> void:
	var b := _book
	var open := _cover_open_amount()
	# The shadow it casts (soft).
	for i in 6:
		var g := 26.0 - i * 4.0
		var sx := lerpf(PW, 0.0, open) - g - 14.0
		b.draw_rect(Rect2(sx + 10, -g + 18, (W - lerpf(PW, 0.0, open)) + g * 2 + 28, PH + g * 2 + 4), Color(0, 0, 0, 0.06 * rise))
	# The back cover (always under the right-hand side); the front cover lies open on the left.
	var back := Rect2(PW - 2, -14, PW + 16, PH + 28)
	_leather_rect(b, back)
	if open >= 0.999 or closing_leaf >= 0.0 and closing_leaf > PI * 0.5 - 0.001 or closing_leaf < 0.0 and open > 0.5:
		pass
	if closing_leaf < 0.0 and open >= 0.999:
		_leather_rect(b, Rect2(-14, -14, PW + 16, PH + 28))
	# Page block edges (right, bottom): the pages that make up the thickness.
	for i in 4:
		var o := 4.0 - i
		b.draw_rect(Rect2(PW, o, PW + o * 1.2, PH - o * 0.5), Color(0.86, 0.82, 0.72).darkened(0.05 * i))
	b.draw_texture_rect(_paper_r, Rect2(PW, 0, PW, PH), false)
	_lines(b, PW, 0.0, 1.0)
	if closing_leaf < 0.0 and open >= 0.999:
		if left_paper:
			for i in 4:
				var o := 4.0 - i
				b.draw_rect(Rect2(-o * 1.2, o, PW + o, PH - o * 0.5), Color(0.86, 0.82, 0.72).darkened(0.05 * i))
			b.draw_texture_rect(_paper_l, Rect2(0, 0, PW, PH), false)
			_lines(b, 0.0, 0.0, 1.0)
		else:
			b.draw_rect(Rect2(4, 4, PW - 4, PH - 8), LINING)
			b.draw_string(_script, Vector2(70, 160), "If found, please return to", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(0.75, 0.7, 0.6, 0.6))
			b.draw_string(_script, Vector2(100, 200), "Booth 2, Lot C, Ashford", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(0.75, 0.7, 0.6, 0.6))
	# The spine: a soft shadow down the middle.
	if open > 0.0:
		var pts := PackedVector2Array([Vector2(PW - 40, 0), Vector2(PW, 0), Vector2(PW, PH), Vector2(PW - 40, PH)])
		b.draw_polygon(pts, PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.32), Color(0, 0, 0, 0.32), Color(0, 0, 0, 0)]))
		pts = PackedVector2Array([Vector2(PW, 0), Vector2(PW + 34, 0), Vector2(PW + 34, PH), Vector2(PW, PH)])
		b.draw_polygon(pts, PackedColorArray([Color(0, 0, 0, 0.3), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.3)]))
	# A pencil tucked in the spine.
	if open >= 0.999 and closing_leaf < 0.0:
		b.draw_line(Vector2(PW + 2, -26), Vector2(PW - 2, PH - 120), Color(0.85, 0.62, 0.12), 9.0)
		b.draw_line(Vector2(PW + 2, -26), Vector2(PW + 1.8, -6), Color(0.85, 0.5, 0.5), 9.0)
		b.draw_line(Vector2(PW - 2, PH - 120), Vector2(PW - 2.4, PH - 100), Color(0.85, 0.72, 0.5), 7.0)


func _leather_rect(ci: CanvasItem, r: Rect2) -> void:
	var sb := StyleBoxTexture.new()
	sb.texture = _leather
	ci.draw_texture_rect_region(_leather, r, Rect2(Vector2.ZERO, r.size))
	# Rounded-looking corners: knock the corners back with the background.
	var c := 7.0
	for p in [r.position, Vector2(r.end.x - c, r.position.y), Vector2(r.position.x, r.end.y - c), r.end - Vector2(c, c)]:
		ci.draw_rect(Rect2(p, Vector2(c, c)), Color(0.07, 0.065, 0.06))


## Ruled lines and the red margin on a page whose left edge is at `x0`. `sx` squashes it (a
## page partway through a turn is drawn by _leaf instead).
func _lines(ci: CanvasItem, x0: float, _y0: float, a: float) -> void:
	var y := LINE0
	while y < PH - 20:
		ci.draw_line(Vector2(x0 + 8, y), Vector2(x0 + PW - 8, y), Color(0.5, 0.64, 0.84, 0.5 * a), 1.2)
		y += LINE
	ci.draw_line(Vector2(x0 + MARGIN, 6), Vector2(x0 + MARGIN, PH - 6), Color(0.86, 0.36, 0.36, 0.5 * a), 1.4)


func _draw_fx() -> void:
	var f := _fx
	# Pages turning.
	for s in sheets:
		_leaf(f, float(s.a), "paper", "paper")
	# The front cover opening (lying on the right when shut), or the left half closing over.
	if closing_leaf >= 0.0:
		_leaf(f, closing_leaf, "leather", "paper")
	elif open_t < 0.999:
		_leaf(f, open_t * PI, "leather", "lining")
	if (open_t < 0.999 or closing_leaf >= 0.0) and strap < 0.999:
		_strap(f)
	elif closing_leaf < 0.0 and open_t < 0.001:
		_strap(f)
	_hands(f)


## One leaf turning about the spine. `a` = 0 lying on the right, PI lying on the left. It curls:
## the free edge trails behind the spine end, and comes towards you as it lifts.
func _leaf(ci: CanvasItem, a: float, front: String, back: String) -> void:
	const N := 18
	var lift := sin(a)
	var bend := 0.55 * lift * (1.0 if a < PI * 0.5 else 0.9)
	var xs := [PW]
	var zs := [0.0]
	var angs := []
	var x := PW
	var z := 0.0
	for i in N:
		var u := (i + 0.5) / N
		var ph := clampf(a - bend * u * (1.0 if a <= PI * 0.5 else -1.0) * (1.0 - absf(a - PI * 0.5) / (PI * 0.5) * 0.3), 0.0, PI)
		ph = clampf(a + (bend * u if a > PI * 0.5 else -bend * u), 0.0, PI)
		angs.append(ph)
		x += cos(ph) * PW / N
		z += sin(ph) * PW / N
		xs.append(x)
		zs.append(z)
	var tex_f: Texture2D = _leather if front == "leather" else _paper_r
	for i in N:
		var ph: float = angs[i]
		var showing_front := ph < PI * 0.5
		var kind := front if showing_front else back
		var y0a := _ylift(float(zs[i]))
		var y0b := _ylift(float(zs[i + 1]))
		var p := PackedVector2Array([Vector2(xs[i], -y0a), Vector2(xs[i + 1], -y0b), Vector2(xs[i + 1], PH + y0b), Vector2(xs[i], PH + y0a)])
		var shade := 0.62 + 0.38 * absf(cos(ph))
		var col: Color
		match kind:
			"leather":
				col = Color(0.2, 0.19, 0.18) * shade
				col.a = 1.0
			"lining":
				col = LINING * shade
				col.a = 1.0
			_:
				col = PAPER * shade
				col.a = 1.0
		if kind == "leather":
			var u0 := float(i) / N
			var u1 := float(i + 1) / N
			var uv := PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)])
			ci.draw_polygon(p, PackedColorArray([col * 2.2, col * 2.2, col * 2.2, col * 2.2]), uv, _leather)
		else:
			ci.draw_polygon(p, PackedColorArray([col, col, col, col]))
		# Ruled lines across the paper as it turns.
		if kind == "paper":
			var y := LINE0
			while y < PH - 20:
				var ya := lerpf(-y0a, PH + y0a, y / PH)
				var yb := lerpf(-y0b, PH + y0b, y / PH)
				ci.draw_line(Vector2(xs[i], ya), Vector2(xs[i + 1], yb), Color(0.5, 0.64, 0.84, 0.45 * shade), 1.0)
				y += LINE
	# Edge: a darker line along the free edge, and a shadow it throws on the page under it.
	var ex: float = xs[N]
	var ey := _ylift(float(zs[N]))
	ci.draw_line(Vector2(ex, -ey), Vector2(ex, PH + ey), Color(0, 0, 0, 0.25), 2.0)
	if lift > 0.05:
		var under := 1.0 if a < PI * 0.5 else -1.0
		var sw := 40.0 * lift
		var sp := PackedVector2Array([Vector2(ex, 0), Vector2(ex + sw * under, 0), Vector2(ex + sw * under, PH), Vector2(ex, PH)])
		ci.draw_polygon(sp, PackedColorArray([Color(0, 0, 0, 0.22 * lift), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.22 * lift)]))


func _ylift(z: float) -> float:
	return z / PW * 22.0


## The elastic strap round the closed book (slides off to the right).
func _strap(ci: CanvasItem) -> void:
	var x := W - 46.0 + strap * 90.0
	var a := 1.0 - strap
	ci.draw_rect(Rect2(x, -16, 16, PH + 32), Color(0.05, 0.05, 0.05, a))
	ci.draw_rect(Rect2(x + 3, -16, 2, PH + 32), Color(0.2, 0.2, 0.2, a * 0.8))
	ci.draw_rect(Rect2(x + 11, -16, 2, PH + 32), Color(0.2, 0.2, 0.2, a * 0.6))
	# The bit of masking tape with his name on, on the front cover.
	if open_t < 0.5 and closing_leaf < 0.0 or closing_leaf >= 0.0 and closing_leaf < PI * 0.5:
		var t := Transform2D(deg_to_rad(-4.0), Vector2(PW + 90, 120))
		ci.draw_set_transform_matrix(t)
		ci.draw_rect(Rect2(0, 0, 230, 56), Color(0.9, 0.85, 0.7, 0.92))
		ci.draw_string(_script, Vector2(14, 40), "DAVE  -  NIGHTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, INK)
		ci.draw_set_transform_matrix(Transform2D())


## Two thumbs holding it at the bottom, the hands and sleeves going off the bottom of the screen.
func _hands(ci: CanvasItem) -> void:
	var open := _cover_open_amount()
	var lx := lerpf(PW + 70.0, 70.0, open)
	var rx := W - 70.0
	for side in [[lx, 1.0], [rx, -1.0]]:
		var x: float = side[0]
		var s: float = side[1]
		var base := Vector2(x, PH + 8)
		# Sleeve and wrist (down and out towards the bottom corners of the screen).
		var cuff := base + Vector2(-s * 70, 240)
		var sl := PackedVector2Array([cuff + Vector2(-80, 0), cuff + Vector2(80, 0), cuff + Vector2(110, 400), cuff + Vector2(-110, 400)])
		ci.draw_colored_polygon(sl, sleeve)
		ci.draw_line(cuff + Vector2(-82, 2), cuff + Vector2(82, 2), sleeve.lightened(0.2), 4.0)
		# The hand behind the book: palm and fingers under the bottom edge.
		var palm := PackedVector2Array()
		for i in 20:
			var t := TAU * i / 20.0
			palm.append(base + Vector2(-s * 30, 120) + Vector2(cos(t) * 82, sin(t) * 120).rotated(-s * 0.25))
		ci.draw_colored_polygon(palm, skin.darkened(0.12))
		# The thumb over the edge of the page.
		var th := PackedVector2Array()
		var tip := base + Vector2(s * 12, -54)
		for i in 24:
			var t := TAU * i / 24.0
			th.append(tip + Vector2(cos(t) * 24, sin(t) * 46).rotated(s * 0.35) + Vector2(0, 26))
		ci.draw_colored_polygon(th, skin)
		ci.draw_polyline(th + PackedVector2Array([th[0]]), skin.darkened(0.3), 1.6, true)
		var nail := PackedVector2Array()
		for i in 16:
			var t := TAU * i / 16.0
			nail.append(tip + Vector2(cos(t) * 13, sin(t) * 16).rotated(s * 0.35) + Vector2(s * 2, -4))
		ci.draw_colored_polygon(nail, skin.lightened(0.25))
		ci.draw_polyline(nail + PackedVector2Array([nail[0]]), skin.darkened(0.15), 1.0, true)


func _draw_tab(b: Button, i: int) -> void:
	var sel := i == tab
	var col: Color = TAB_COLS[i]
	if not sel:
		col = col.darkened(0.25)
	if b.is_hovered() and not sel:
		col = col.lightened(0.15)
	var x := 0.0 if sel else 10.0
	var r := Rect2(x, 0, 76 - x, 128)
	b.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.3))
	b.draw_rect(r, col)
	b.draw_rect(Rect2(r.position, Vector2(r.size.x, 5)), col.lightened(0.2))
	b.draw_rect(r, col.darkened(0.3), false, 1.2)
	# The name, written up the tab.
	b.draw_set_transform(Vector2(x + 44, 118), -PI * 0.5)
	b.draw_string(_hand_b, Vector2(0, 0), TAB_NAMES[i], HORIZONTAL_ALIGNMENT_CENTER, 108, 21, INK if sel else INK.lerp(col, 0.3))
	b.draw_set_transform(Vector2.ZERO)


# ------------------------------------------------------------------ the pages
## Rebuilds the two pages for the current tab. `skip_left` / `skip_right` leave that side blank
## (a page is turning over it).
func _fill(skip_left := false, skip_right := false) -> void:
	for c in _left.get_children():
		c.queue_free()
	for c in _right.get_children():
		c.queue_free()
	if journal == null:
		return
	var which: String = TABS[tab]
	match which:
		"objectives":
			_objectives(skip_left, skip_right)
		"visitors":
			_people(journal.visitors(), "visitors", "Visitors", skip_left, skip_right)
		"guards":
			_people(journal.guards(), "guards", "Guards", skip_left, skip_right)
		"mechanics":
			_mechanics(skip_left, skip_right)
	for b in _tab_btns:
		b.queue_redraw()


## A line of handwriting placed on the ruled lines: `row` 0 is the first line under the heading.
func _text(parent: Control, bb: String, row: float, size := 21, font: Font = null, col := INK, indent := 0.0, width := -1.0) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f: Font = font if font else _hand
	l.add_theme_font_override("normal_font", f)
	l.add_theme_font_override("bold_font", _hand_b)
	l.add_theme_font_size_override("normal_font_size", size)
	l.add_theme_font_size_override("bold_font_size", size)
	l.add_theme_color_override("default_color", col)
	var h := f.get_height(size)
	l.add_theme_constant_override("line_separation", int(LINE - h))
	l.position = Vector2(indent, LINE0 - 18 - h * 0.78 + row * LINE)
	l.size = Vector2((parent.size.x - indent) if width < 0 else width, 0)
	l.text = bb
	parent.add_child(l)
	return l


func _heading(parent: Control, text: String, sub := "") -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _script)
	var fs := 46
	var room := parent.size.x - (130.0 if sub != "" else 10.0)
	while fs > 26 and _script.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 2
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", INK)
	l.position = Vector2(-4, (46 - fs) * 0.6)
	l.rotation = deg_to_rad(-1.5)
	parent.add_child(l)
	var u := Line2D.new()
	u.points = PackedVector2Array([Vector2(0, 58), Vector2(l.get_minimum_size().x * 0.9, 55), Vector2(l.get_minimum_size().x + 6, 57)])
	u.width = 2.0
	u.default_color = INK
	parent.add_child(u)
	if sub != "":
		var s := Label.new()
		s.text = sub
		s.add_theme_font_override("font", _script)
		s.add_theme_font_size_override("font_size", 26)
		s.add_theme_color_override("font_color", PENCIL)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		s.position = Vector2(parent.size.x - 220, 16)
		s.size = Vector2(220, 30)
		parent.add_child(s)


## A clickable line on the left page (a job, a person, a page).
func _row(parent: Control, row: float, bb: String, on_click: Callable, chosen: bool, box := "", star := false) -> void:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.position = Vector2(-6, LINE0 - 18 - LINE + row * LINE + 2)
	b.size = Vector2(parent.size.x + 6, LINE)
	parent.add_child(b)
	var hl := ColorRect.new()   # a highlighter stroke behind the chosen one
	hl.color = Color(1.0, 0.92, 0.25, 0.42)
	hl.position = Vector2(0, 6)
	hl.size = Vector2(parent.size.x - 10, LINE - 8)
	hl.rotation = deg_to_rad(-0.6)
	hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hl.visible = chosen
	b.add_child(hl)
	var hover := ColorRect.new()
	hover.color = Color(0.1, 0.14, 0.32, 0.06)
	hover.size = b.size
	hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover.visible = false
	b.add_child(hover)
	b.mouse_entered.connect(func(): hover.visible = true)
	b.mouse_exited.connect(func(): hover.visible = false)
	var ix := 6.0
	if box != "":
		var cb := Control.new()
		cb.position = Vector2(6, 6)
		cb.size = Vector2(20, 20)
		cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ticked := box == "x"
		cb.draw.connect(func():
			var pts := PackedVector2Array([Vector2(1, 2), Vector2(18, 1), Vector2(19, 18), Vector2(2, 19), Vector2(1, 2)])
			cb.draw_polyline(pts, INK, 1.6, true)
			if ticked:
				cb.draw_polyline(PackedVector2Array([Vector2(3, 10), Vector2(8, 16), Vector2(21, -2)]), INK, 2.4, true))
		b.add_child(cb)
		ix = 34.0
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("normal_font", _hand)
	l.add_theme_font_size_override("normal_font_size", 21)
	l.add_theme_color_override("default_color", INK)
	l.position = Vector2(ix, LINE - _hand.get_height(21) * 0.78 - 16 + 2)
	l.size = Vector2(b.size.x - ix - 50, LINE)
	l.clip_contents = true
	l.text = bb
	b.add_child(l)
	if star:
		var st := Label.new()
		st.text = "MAIN"
		st.add_theme_font_override("font", _script)
		st.add_theme_font_size_override("font_size", 26)
		st.add_theme_color_override("font_color", RED)
		st.position = Vector2(b.size.x - 62, -4)
		st.rotation = deg_to_rad(-8)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(st)
	b.pressed.connect(func():
		_sound("journal_tap", -10.0)
		on_click.call())


func _objectives(skip_l: bool, skip_r: bool) -> void:
	var jobs: Array = journal.jobs()
	var sel: String = selected.objectives
	var ids := jobs.map(func(j): return j.id)
	if sel == "" or not ids.has(sel):
		sel = journal.state.pinned if ids.has(journal.state.pinned) else (ids[1] if ids.size() > 1 else ids[0])
		selected.objectives = sel
	if not skip_l:
		_heading(_left, "Jobs", "Night %d" % journal.story.night)
		var r := 1.0
		for j in jobs:
			var t: String = j.title
			if j.done:
				t = "[s]%s[/s]" % t
			var jid: String = j.id
			_row(_left, r, t, func():
				selected.objectives = jid
				_fill(), jid == sel, "x" if j.done else "o", j.pinned)
			r += 1.0
		_text(_left, "Tap a job to see what to do.", r + 0.4, 19, _hand, PENCIL)
	if skip_r:
		return
	var j: Dictionary = {}
	for x in jobs:
		if x.id == sel:
			j = x
	if j.is_empty():
		return
	_heading(_right, j.title)
	var row := 1.0
	for d in j.done_steps:
		var l := _text(_right, "[s]%s[/s]" % d, row, 19, _hand, PENCIL)
		row += _rows_of(l)
	if j.has("list"):
		for o in j.list:
			var t: String = o[0]
			_text(_right, ("[s]%s[/s]" % t) if o[1] else t, row, 20, _hand, PENCIL if o[1] else INK, 30)
			var tick := "x" if o[1] else "o"
			_mini_box(_right, row, tick == "x")
			row += 1.0
	if str(j.text) != "":
		var l2 := _text(_right, j.text, row, 21)
		row += _rows_of(l2) + 0.3
	# Nudges: the ones asked for (red pen), then the offer of another once he's been stuck a while.
	var nudges: Array = j.nudges
	for k in int(j.shown):
		var l3 := _text(_right, "[b]Nudge:[/b] " + str(nudges[k]), row, 20, _hand, RED)
		row += _rows_of(l3) + 0.2
	if int(j.ready) > int(j.shown) and int(j.shown) < nudges.size():
		var jid: String = j.id
		var nb := _link(_right, row, "Stuck? Need a nudge...", PENCIL, func():
			_sound("journal_write", -6.0)
			journal.nudge(jid))
		nb.tooltip_text = "A hint, more direct each time."
		row += 1.2
	# Make this the main job.
	var jid2: String = j.id
	var co := "  (for everyone)" if Net.active() else ""
	var txt := ("Main job  -  tap to unpin" if j.pinned else "Make this my main job") + co
	_pin_button(_right, txt, j.pinned, func():
		_sound("journal_pin", -6.0)
		journal.pin(jid2))


func _rows_of(l: RichTextLabel) -> float:
	var lines := maxi(1, l.get_line_count())
	return float(lines)


func _mini_box(parent: Control, row: float, ticked: bool) -> void:
	var cb := Control.new()
	cb.position = Vector2(2, LINE0 - 18 - LINE + row * LINE + 8 + LINE)
	cb.size = Vector2(18, 18)
	cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cb.draw.connect(func():
		cb.draw_polyline(PackedVector2Array([Vector2(1, 2), Vector2(16, 1), Vector2(17, 16), Vector2(2, 17), Vector2(1, 2)]), INK, 1.4, true)
		if ticked:
			cb.draw_polyline(PackedVector2Array([Vector2(3, 9), Vector2(7, 14), Vector2(19, -2)]), INK, 2.2, true))
	parent.add_child(cb)


func _link(parent: Control, row: float, text: String, col: Color, on_click: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.text = text
	b.add_theme_font_override("font", _script)
	b.add_theme_font_size_override("font_size", 30)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", RED)
	b.position = Vector2(0, LINE0 - 18 - LINE + row * LINE - 6 + LINE)
	parent.add_child(b)
	b.pressed.connect(on_click)
	var u := Line2D.new()   # a wavy pencil underline
	var pts := PackedVector2Array()
	for i in 24:
		pts.append(Vector2(4 + i * 10.0, 40 + sin(i * 1.3) * 1.5))
	u.points = pts
	u.width = 1.2
	u.default_color = Color(col, 0.6)
	b.add_child(u)
	return b


func _pin_button(parent: Control, text: String, on: bool, on_click: Callable) -> void:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.size = Vector2(parent.size.x, 44)
	b.position = Vector2(0, parent.size.y - 52)
	parent.add_child(b)
	var pin := Control.new()
	pin.size = Vector2(36, 40)
	pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin.draw.connect(func():
		# A red drawing pin, pushed in (or lying on its side when it isn't).
		if on:
			pin.draw_circle(Vector2(18, 16), 12, RED)
			pin.draw_circle(Vector2(15, 12), 4, RED.lightened(0.5))
			pin.draw_circle(Vector2(20, 24), 5, Color(0, 0, 0, 0.2))
		else:
			pin.draw_line(Vector2(6, 30), Vector2(20, 20), Color(0.6, 0.6, 0.6), 2.0)
			pin.draw_circle(Vector2(24, 16), 9, RED.darkened(0.1))
			pin.draw_circle(Vector2(22, 13), 3, RED.lightened(0.5)))
	b.add_child(pin)
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _script)
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", RED if on else INK)
	l.position = Vector2(44, 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	b.mouse_entered.connect(func(): l.add_theme_color_override("font_color", RED))
	b.mouse_exited.connect(func(): l.add_theme_color_override("font_color", RED if on else INK))
	b.pressed.connect(on_click)


func _people(list: Array, key: String, title: String, skip_l: bool, skip_r: bool) -> void:
	var sel: String = selected[key]
	var names := list.map(func(p): return p.name)
	if (sel == "" or not names.has(sel)) and not names.is_empty():
		sel = names[0]
		selected[key] = sel
	if not skip_l:
		_heading(_left, title)
		var r := 1.0
		if list.is_empty():
			_text(_left, "Nobody yet.", r, 21, _hand, PENCIL)
		for p in list:
			var nm: String = p.name
			var tag := ""
			if not (p.get("took", []) as Array).is_empty():
				tag = "   [color=#b8221a](boot)[/color]"
			_row(_left, r, nm + tag, func():
				selected[key] = nm
				_fill(), nm == sel)
			r += 1.0
		if key == "visitors" and journal.unmet_count() > 0:
			_text(_left, "...and %d I haven't met." % journal.unmet_count(), r + 0.4, 19, _hand, PENCIL)
	if skip_r or list.is_empty():
		return
	var p: Dictionary = {}
	for x in list:
		if x.name == sel:
			p = x
	if p.is_empty():
		return
	# The Polaroid, taped in at the top.
	var tex: Texture2D
	if key == "guards":
		tex = photos.roy() if p.guard < 0 else photos.photo(p.key, Polaroids.guard_builder(int(p.guard)))
	else:
		tex = photos.photo("v:" + str(p.name), Polaroids.visitor_builder(p))
	# First names on the visitors' photos ("Dr Marsh" and "Kessler", not "Dr" and "R.").
	var bits: PackedStringArray = p.name.split(" ")
	var first: String = bits[0]
	if first == "Dr":
		first = "Dr " + bits[-1]
	elif first.ends_with("."):
		first = bits[-1]
	_polaroid(_right, tex, first if key == "visitors" else ("Roy" if p.guard < 0 else p.name), hash(p.name))
	var nm_l := Label.new()
	nm_l.text = p.name
	nm_l.add_theme_font_override("font", _script)
	var nfs := 40
	while nfs > 24 and _script.get_string_size(str(p.name), HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > _right.size.x - 182:
		nfs -= 2
	nm_l.add_theme_font_size_override("font_size", nfs)
	nm_l.add_theme_color_override("font_color", INK)
	nm_l.position = Vector2(178, 6)
	nm_l.size = Vector2(_right.size.x - 178, 50)
	_right.add_child(nm_l)
	var row := 0.0
	if key == "visitors":
		var sub := "%s%s" % [p.get("role", ""), (", " + str(p.dept)) if p.has("dept") else ""]
		_text(_right, sub, row, 18, _hand, PENCIL, 178)
		row += 1.0
		if p.has("reg"):
			_text(_right, "Car: [b]%s[/b]" % p.reg, row, 19, _hand, INK, 178)
		row += 1.0
		_text(_right, "Met: night %d" % int(p.get("night", 1)), row, 18, _hand, PENCIL, 178)
		row = 5.1
		var l := _text(_right, str(p.blurb), row, 20)
		row += _rows_of(l) + 0.2
		var facts: Array = p.get("facts", [])
		if not facts.is_empty():
			_text(_right, "[b]What I know[/b]", row, 20)
			row += 1.0
			for f in facts:
				var lf := _text(_right, "- " + str(f), row, 20, _hand, INK, 12)
				row += _rows_of(lf)
		var took: Array = p.get("took", [])
		row += 0.2
		if took.is_empty():
			_text(_right, "Their boot: haven't touched it.", row, 19, _hand, PENCIL)
		else:
			_text(_right, "Their boot: took %s." % ", ".join(took.map(func(x): return str(x).to_lower())), row, 20, _hand, RED)
	else:
		row = 5.1
		_text(_right, str(p.text), row, 20)


func _polaroid(parent: Control, tex: Texture2D, caption: String, seed_v: int) -> void:
	var c := Control.new()
	c.size = Vector2(160, 190)
	c.position = Vector2(-6, 4)
	c.pivot_offset = c.size * 0.5
	c.rotation = deg_to_rad(-5.0 + float(absi(seed_v) % 7) - 3.0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		c.draw_rect(Rect2(Vector2(4, 6), c.size), Color(0, 0, 0, 0.25))
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.96, 0.95, 0.9))
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.8, 0.78, 0.72), false, 1.0)
		c.draw_texture_rect(tex, Rect2(10, 10, 140, 140), false)
		c.draw_string(_script, Vector2(14, 178), caption, HORIZONTAL_ALIGNMENT_CENTER, 132, 26, INK)
		# A strip of tape across the top.
		c.draw_set_transform(Vector2(80, 0), deg_to_rad(4.0))
		c.draw_rect(Rect2(-46, -12, 92, 26), Color(0.95, 0.92, 0.75, 0.55))
		c.draw_set_transform(Vector2.ZERO))
	parent.add_child(c)


func _mechanics(skip_l: bool, skip_r: bool) -> void:
	var list: Array = journal.mechanics()
	var sel: String = selected.mechanics
	var ids := list.map(func(m): return m.id)
	if (sel == "" or not ids.has(sel)) and not ids.is_empty():
		sel = ids[0]
		selected.mechanics = sel
	if not skip_l:
		_heading(_left, "How things work")
		var r := 1.0
		for m in list:
			var mid: String = m.id
			_row(_left, r, m.title, func():
				selected.mechanics = mid
				_fill(), mid == sel)
			r += 1.0
		var left: int = journal.locked_mechanics()
		if left > 0:
			_text(_left, "%d pages still blank." % left, r + 0.4, 19, _hand, PENCIL)
	if skip_r:
		return
	for m in list:
		if m.id == sel:
			_heading(_right, m.title)
			_text(_right, m.text, 1.0, 21)
