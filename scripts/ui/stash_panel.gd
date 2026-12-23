extends CanvasLayer
## The storage crate and the buyer's deal, as small panels in the middle of the screen.
##   await crate(stash, carrying, hidden)  -> {"act": "take"|"put"|"put_all"|"hide"|"unhide"|"close", "i": index}
##   haggle(view) draws Baxter's side of the deal and `haggled` says what the player did about it

const W := 760.0
var _font: Font
var _dim: ColorRect
var _back: Callable   ## what Esc or a right click does while a panel's up (close it / not tonight)


## Esc or right click: the same as CLOSE. (Otherwise Esc would bring up the pause menu behind the panel.)
func _input(event: InputEvent) -> void:
	if _dim == null or not _back.is_valid():
		return
	if (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		get_viewport().set_input_as_handled()
		_back.call()


func _ready() -> void:
	layer = 12
	_font = load("res://assets/fonts/VT323-Regular.ttf")


func _label(text: String, size: int, col: Color, parent: Control) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func _button(text: String, parent: Control, gold := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 22)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.set_border_width_all(1)
		sb.border_color = Color(0.4, 0.4, 0.38)
		sb.bg_color = (Color(0.91, 0.75, 0.44) if gold else Color(0.12, 0.12, 0.12)) if st != "hover" else Color(0.3, 0.28, 0.2)
		if st == "disabled":
			sb.bg_color = Color(0.08, 0.08, 0.08)
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05) if gold else Color(0.88, 0.88, 0.82))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 0.95))
	b.add_theme_color_override("font_disabled_color", Color(0.35, 0.35, 0.33))
	parent.add_child(b)
	return b


func _frame(title: String) -> VBoxContainer:
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.065, 0.06, 0.97)
	sb.border_color = Color(0.91, 0.75, 0.44)
	sb.set_border_width_all(2)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 16
	sb.content_margin_bottom = 18
	box.add_theme_stylebox_override("panel", sb)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(W, 0)
	_dim.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	box.add_child(v)
	_label(title, 34, Color(0.91, 0.75, 0.44), v)
	return v


func _row(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	parent.add_child(h)
	return h


func _spacer(parent: Control) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)


func _close() -> void:
	if _dim:
		_dim.queue_free()
		_dim = null


## The crate: what's in it (take out), what's in your hands (put in), and hiding it.
func crate(stash: Array, carrying: Array, hidden: bool, slots_free: int, title := "STORAGE CRATE", can_hide := true) -> Dictionary:
	var used := 0   # spaces: big things take two
	for id in stash:
		used += int(BootItems.info(id)[3])
	var room: int = SaveGame.CRATE_SIZE - used
	var v := _frame("%s   %d/%d spaces" % [title, used, SaveGame.CRATE_SIZE])
	var picked := [{}]
	if hidden:
		_label("It's pushed under the desk, out of sight. Pull it out to use it.", 24, Color(0.75, 0.75, 0.7), v)
	else:
		_label("IN THE CRATE" if can_hide else "IN THE BOX", 24, Color(0.91, 0.75, 0.44), v)
		if stash.is_empty():
			_label("  (empty)", 22, Color(0.55, 0.55, 0.5), v)
		for i in stash.size():
			var d: Array = BootItems.info(stash[i])
			var h := _row(v)
			_label("  " + str(d[0]) + ("   (yours to keep)" if BootItems.is_story(stash[i]) else "   worth %d" % d[1]) + ("   BIG" if BootItems.is_big(stash[i]) else ""), 22, Color(0.88, 0.88, 0.82), h)
			_spacer(h)
			var b := _button("TAKE OUT", h)
			b.disabled = int(d[3]) > slots_free
			var idx := i
			b.pressed.connect(func(): picked[0] = {"act": "take", "i": idx})
		_label("IN YOUR HANDS", 24, Color(0.91, 0.75, 0.44), v)
		if carrying.is_empty():
			_label("  (nothing)", 22, Color(0.55, 0.55, 0.5), v)
		for i in carrying.size():
			var h2 := _row(v)
			_label("  " + str(BootItems.info(carrying[i])[0]) + ("   BIG (2 spaces)" if BootItems.is_big(carrying[i]) else ""), 22, Color(0.88, 0.88, 0.82), h2)
			_spacer(h2)
			var b2 := _button("PUT IN", h2)
			b2.disabled = int(BootItems.info(carrying[i])[3]) > room
			var idx2 := i
			b2.pressed.connect(func(): picked[0] = {"act": "put", "i": idx2})
	var bottom := _row(v)
	if not hidden and not carrying.is_empty():
		var all := _button("PUT EVERYTHING IN", bottom, true)
		all.disabled = room <= 0
		all.pressed.connect(func(): picked[0] = {"act": "put_all"})
	_spacer(bottom)
	var big_in := stash.any(func(id): return BootItems.is_big(id))
	if can_hide and not hidden and big_in:
		_label("Big things won't fit under the desk: hide the crate and they'll still be in plain sight.", 20, Color(1.0, 0.6, 0.4), v)
	if can_hide:
		var hb := _button("PULL IT OUT" if hidden else "HIDE IT UNDER THE DESK", bottom)
		hb.pressed.connect(func(): picked[0] = {"act": "unhide" if hidden else "hide"})
	else:
		_label("Nobody comes back here. Just shut the door behind you.", 20, Color(0.75, 0.75, 0.7), v)
	var c := _button("CLOSE", bottom)
	_back = func(): picked[0] = {"act": "close"}
	c.pressed.connect(_back)
	while picked[0].is_empty():
		await get_tree().process_frame
	_close()
	return picked[0]


# ------------------------------------------------------------------ haggling (scripts/story/haggle.gd has the rules)
signal haggled(what: String, arg)      ## what the player did: show (indices), ask (n), shake, ok, another, walk
var auto_sell := false                 ## testing: show him the first thing, ask for one more, then shake on it
var _ask_for := 0
var _asked_auto := false
const GOLD := Color(0.91, 0.75, 0.44)
const PALE := Color(0.88, 0.88, 0.82)
const DULL := Color(0.62, 0.62, 0.57)


const HELP := {
	"show": "Tick what to show him. He'll make you an offer for the lot.",
	"talk": "Name your price, or shake on his. Listen to him: that's how you know how much further he'll go. Some nights he'll call you back if you walk away. Some nights he won't.",
}


func haggling() -> bool:
	return _dim != null and _dim.has_meta("haggle")


func end_haggle() -> void:
	if haggling():
		_close()


## Draws what's going on (view() in haggle.gd): what he's saying, what's on the table and what you can do.
func haggle(v: Dictionary) -> void:
	end_haggle()
	var box := _frame("BAXTER")
	_dim.set_meta("haggle", true)
	_dim.color = Color(0, 0, 0, 0.2)            # (low down, so you can still see him: he's half of what he's telling you)
	var panel: PanelContainer = box.get_parent()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var q := _label("\"%s\"" % str(v.say).strip_edges(), 27, PALE, box)
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q.custom_minimum_size = Vector2(W - 52, 0)
	_label(v.looks, 21, DULL, box)
	if not SaveGame.tip_seen("haggle_" + v.stage):   # the first time through
		var t := _label(HELP.get(v.stage, ""), 20, Color(0.5, 0.78, 1.0), box)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(W - 52, 0)
	_gap(box, 6)
	if v.stage == "show":
		_show_goods(v, box)
	else:
		_name_price(v, box)


func _gap(parent: Control, h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	parent.add_child(c)


## Whatever's pressed goes to the host once; the panel waits for his answer.
func _do(what: String, arg = null) -> void:
	if not haggling() or _dim.has_meta("sent"):
		return
	_dim.set_meta("sent", true)
	if what in ["show", "shake"]:
		SaveGame.mark_tip("haggle_show" if what == "show" else "haggle_talk")
	haggled.emit(what, arg)


func _coins(n: int) -> String:
	return "%d coin%s" % [n, "" if n == 1 else "s"]


func _ok_button(v: Dictionary, row: Control) -> void:
	var ok := _button("ARE YOU ALL RIGHT?", row)
	ok.visible = v.ok
	ok.pressed.connect(func(): _do("ok"))


func _show_goods(v: Dictionary, box: Control) -> void:
	_label("FROM YOUR CRATE", 24, GOLD, box)
	var ticks := []
	var total := [null, null]   # (filled in below; the closure reads them from here)
	var refresh := func():
		var t := 0
		var n := 0
		for tk in ticks:
			if tk[0].button_pressed:
				t += tk[1]
				n += 1
		if total[0]:
			total[0].text = "WORTH ABOUT: %s" % _coins(t) if n > 0 else "Tick what you want to show him."
			total[1].disabled = n == 0
	for g in v.goods:
		var d: Array = BootItems.info(g.id)
		var h := _row(box)
		var cb := _tick("  " + str(d[0]), h)
		cb.disabled = g.no
		_spacer(h)
		if g.no:
			_label("he won't be seen with it", 21, Color(0.85, 0.5, 0.4), h)
		elif g.wants:
			_label("worth %d, and he's after one" % d[1], 21, GOLD, h)
		else:
			_label("worth %d" % d[1], 21, Color(0.5, 0.88, 0.54), h)
		ticks.append([cb, int(d[1]), g.i])
		cb.toggled.connect(func(_on): refresh.call())
	_gap(box, 4)
	total[0] = _label("", 26, GOLD, box)
	var row := _row(box)
	_ok_button(v, row)
	_spacer(row)
	var show_b := _button("SHOW HIM", row, true)
	total[1] = show_b
	var picks := func():
		var out := []
		for tk in ticks:
			if tk[0].button_pressed:
				out.append(tk[2])
		return out
	show_b.pressed.connect(func(): _do("show", picks.call()))
	var no := _button("NOT TONIGHT", row)
	_back = func(): _do("walk")
	no.pressed.connect(_back)
	refresh.call()
	if auto_sell:
		await get_tree().create_timer(1.0).timeout
		for tk in ticks:
			if is_instance_valid(tk[0]) and not tk[0].disabled:
				tk[0].button_pressed = true
				break
		_asked_auto = false
		_do("show", picks.call())


func _name_price(v: Dictionary, box: Control) -> void:
	var names := []
	for id in v.lot:
		names.append(str(BootItems.info(id)[0]))
	var on := _label("ON THE GROUND BETWEEN YOU:  " + ", ".join(names), 22, PALE, box)
	on.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	on.custom_minimum_size = Vector2(W - 52, 0)
	_label("Worth about %s." % _coins(int(v.guide)), 21, DULL, box)
	_gap(box, 4)
	_label("HE'LL PAY:  %s" % _coins(int(v.offer)), 32, Color(0.5, 0.88, 0.54), box)
	if not v.final:
		_ask_for = maxi(_ask_for, int(v.offer) + 1) if v.lot == _last_lot else maxi(int(v.offer) + 1, int(v.guide))
		_last_lot = v.lot
		var h := _row(box)
		_label("YOUR PRICE:", 26, GOLD, h)
		var less := _button("  -  ", h)
		var n := _label("", 30, PALE, h)
		n.custom_minimum_size = Vector2(46, 0)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var more := _button("  +  ", h)
		var ask := _button("", h, true)
		var draw := func():
			n.text = str(_ask_for)
			ask.text = "ASK FOR %d" % _ask_for
			less.disabled = _ask_for <= int(v.offer) + 1
		less.pressed.connect(func():
			_ask_for = maxi(_ask_for - 1, int(v.offer) + 1)
			draw.call())
		more.pressed.connect(func():
			_ask_for = mini(_ask_for + 1, 99)
			draw.call())
		ask.pressed.connect(func(): _do("ask", _ask_for))
		draw.call()
	_gap(box, 6)
	var row := _row(box)
	_ok_button(v, row)
	var other := _button("SHOW HIM SOMETHING ELSE", row)
	other.pressed.connect(func(): _do("another"))
	_spacer(row)
	var yes := _button("SHAKE ON %d" % v.offer, row, true)
	yes.pressed.connect(func(): _do("shake"))
	var off := _button("WALK AWAY", row)
	_back = func(): _do("walk")
	off.pressed.connect(_back)
	if auto_sell:
		await get_tree().create_timer(1.0).timeout
		if _asked_auto or v.final:
			_do("shake")
		else:
			_asked_auto = true
			_do("ask", int(v.offer) + 1)


var _last_lot: Array = []


func _tick(text: String, parent: Control) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = text
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_override("font", _font)
	cb.add_theme_font_size_override("font_size", 22)
	cb.add_theme_color_override("font_color", PALE)
	cb.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.42))
	for st in [["checked", true, 0.85], ["unchecked", false, 0.85], ["unchecked_disabled", false, 0.35]]:
		var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
		for y in 18:
			for x in 18:
				if x < 2 or y < 2 or x > 15 or y > 15:
					img.set_pixel(x, y, Color(st[2], st[2], st[2] - 0.05))
				elif st[1] and x > 4 and y > 4 and x < 13 and y < 13:
					img.set_pixel(x, y, GOLD)
		cb.add_theme_icon_override(st[0], ImageTexture.create_from_image(img))
	parent.add_child(cb)
	return cb
