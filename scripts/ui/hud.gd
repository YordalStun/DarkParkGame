extends CanvasLayer
## Minimal on-screen UI: what the cursor is pointing at, a pause screen,
## a custom cursor, and an optional weather readout (F9).

var paused := false
var _prompt: Label
var _hint: Label
var _pause: Control
var _debug: Label
var _font: FontFile
var _cursor_dot: ImageTexture
var _cursor_ring: ImageTexture
var _sub_box: PanelContainer
var _sub: RichTextLabel
var _sub_id := 0
var _sub_skip := false
signal choice_picked(entry_index: int)   ## the player clicked or pressed 1-4 on a dialog option
signal roam_pressed                       ## the GET UP / SIT DOWN button (night three on; also the G key)

## Co-op host: shared messages (subtitles, notices, objectives, tips, coins) are also sent to the other
## players through this (fn name, args). `relay_paused` keeps a message to this player only.
var relay := Callable()
var relay_paused := false
var _relaying_in := false


func _relay(fn: String, args: Array) -> void:
	if relay.is_valid() and not relay_paused and not _relaying_in:
		relay.call(fn, args)


## Co-op client: a message from the host's HUD.
const RELAYED := ["say", "notify", "add_objective", "complete_objective", "set_objectives", "tip", "set_money"]
func relay_in(fn: String, args: Array) -> void:
	if not fn in RELAYED:
		return
	_relaying_in = true
	callv(fn, args)
	_relaying_in = false


## A message for this player only (not sent to the other guards).
func notify_local(text: String, seconds := 4.0) -> void:
	var was := relay_paused
	relay_paused = true
	notify(text, seconds)
	relay_paused = was
var _choice_box: PanelContainer
var _choice_rows: Array = []              ## the option buttons
var _choice_head: Label
var _choice_bar: ProgressBar
var _choice_open := false
var _choice_can_answer := false
var _choice_count := 0
var _sub_rest_top := -190.0
var waiting_click := false   ## a click-through line is up: any click moves it on
var _note: Label
var _note_id := 0
var look_left_btn: Button   ## main.gd connects this to the camera
var look_back_btn: Button   ## the > arrow in the side-window view
const VOICE_DB := -9.0
const Babble := preload("res://scripts/ui/babble.gd")
var _voice: AudioStreamPlayer   ## the babble that stands in for speech
var _voice_id := 0              ## the line being spoken (a newer one makes older babble stale)
var on_phone := false           ## the handset's up: whoever's talking is on the other end of it
var _money_label: Label
var _obj_box: PanelContainer
var _obj_text: RichTextLabel
var _objectives: Array = []     ## [{id, text, done}]
var money := 0
var _money_shown := 0.0
var _money_tween: Tween


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = load("res://assets/fonts/VT323-Regular.ttf")

	_prompt = _label(30, Color(0.85, 0.85, 0.8, 0.9))
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_top = -86
	_prompt.offset_bottom = -50
	_prompt.offset_left = -300
	_prompt.offset_right = 300

	_hint = _label(22, Color(0.6, 0.6, 0.55, 0.8))
	_hint.modulate.a = 0.0
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_top = -46
	_hint.offset_bottom = -20
	_hint.offset_left = -300
	_hint.offset_right = 300
	_hint.text = "Right click to sit back"

	_debug = _label(20, Color(0.6, 1.0, 0.6, 0.85))
	_debug.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_debug.position = Vector2(16, 12)
	_debug.visible = false

	_pause = ColorRect.new()
	(_pause as ColorRect).color = Color(0, 0, 0, 0.72)
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.visible = false
	add_child(_pause)
	var pl := _label(40, Color(0.85, 0.85, 0.8))
	pl.reparent(_pause)
	pl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pl.text = "- PAUSED -"
	pl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# Which build this is (so two downloads can't be mixed up).
	var ver := _label(20, Color(0.55, 0.55, 0.5))
	ver.reparent(_pause)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver.offset_left = 14
	ver.offset_top = -30
	ver.offset_right = 600
	ver.offset_bottom = -8
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ver.text = "Dark Park v%s  -  build %s" % [ProjectSettings.get_setting("application/config/version", "?"), load("res://scripts/build_info.gd").BUILD]
	pl.offset_top = 26
	_build_pause_menu()
	_build_story_ui()
	_build_objectives()
	_voice = AudioStreamPlayer.new()
	_voice.bus = "UI"
	_voice.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_voice)
	Settings.mix_changed.connect(func(): _voice.volume_db = VOICE_DB + Settings.mix_db("voices"))

	_make_cursors()
	Input.set_custom_mouse_cursor(_cursor_dot, Input.CURSOR_ARROW, Vector2(8, 8))



func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font = _font
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = 6
	ls.outline_color = Color(0, 0, 0, 0.8)
	l.label_settings = ls
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _make_cursors() -> void:
	var dot := Image.create(17, 17, false, Image.FORMAT_RGBA8)
	var ring := Image.create(17, 17, false, Image.FORMAT_RGBA8)
	for y in 17:
		for x in 17:
			var d := Vector2(x - 8, y - 8).length()
			if d <= 1.6:
				dot.set_pixel(x, y, Color(0.9, 0.9, 0.85, 0.9))
			elif d <= 2.8:
				dot.set_pixel(x, y, Color(0, 0, 0, 0.6))
			if d >= 5.0 and d <= 6.4:
				ring.set_pixel(x, y, Color(0.95, 0.95, 0.85, 0.95))
			elif (d > 6.4 and d <= 7.6) or (d >= 3.8 and d < 5.0):
				ring.set_pixel(x, y, Color(0, 0, 0, 0.55))
			if d <= 1.2:
				ring.set_pixel(x, y, Color(0.95, 0.95, 0.85, 0.95))
	_cursor_dot = ImageTexture.create_from_image(dot)
	_cursor_ring = ImageTexture.create_from_image(ring)


func set_prompt(text: String) -> void:
	_prompt.text = Settings.keyed(text.replace("[E]", "[{use}]").replace("(E:", "({use}:")).to_upper()
	Input.set_custom_mouse_cursor(_cursor_ring if text != "" else _cursor_dot, Input.CURSOR_ARROW, Vector2(8, 8))


## The sit-back hint normally sits at the bottom; while the desktop is up it moves above the
## screen so it doesn't cover the taskbar.
func set_hint(text: String, top := false) -> void:
	_hint.text = text
	if top:
		_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_hint.offset_top = 12
		_hint.offset_bottom = 38
	else:
		_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_hint.offset_top = -46
		_hint.offset_bottom = -20
	_hint.offset_left = -300
	_hint.offset_right = 300


func set_zoomed(z: bool) -> void:
	var tw := create_tween()
	tw.tween_property(_hint, "modulate:a", 1.0 if z else 0.0, 0.5)


func set_paused(p: bool) -> void:
	_stop_binding()
	paused = p
	_pause.visible = p
	if p:
		_pause.move_to_front()   # over everything: the objectives sat on top of QUIT
		_refresh_put_back()
	get_tree().paused = p and not Net.active()   # co-op: the night goes on for everyone else


## Small FPS counter in the top-left corner (GRAPHICS > Show FPS).
func show_fps(on: bool) -> void:
	if _fps == null:
		_fps = _label(22, Color(0.6, 1.0, 0.6, 0.85))
		_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_fps.position = Vector2(16, 690)
		_fps.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_fps.offset_left = 14
		_fps.offset_top = -34
		_fps.offset_right = 200
		_fps.offset_bottom = -8
	_fps.visible = on


var _fps: Label


func toggle_debug() -> void:
	_debug.visible = not _debug.visible


func _process(_delta: float) -> void:
	if _feed != null and _feed.visible:
		_refresh_feed()
	if _fps and _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()
	if _debug.visible:
		_debug.text = "WEATHER %s%s\nrain %.2f  wind %.2f  fog %.2f  wet %.2f\ntime %s   fps %d" % [
			Weather.profile, " (HEAVY)" if Weather.heavy else "", Weather.rain, Weather.gusty_wind(),
			Weather.fog, Weather.wetness, NightClock.time_text(), Engine.get_frames_per_second()]


## Sliders on the pause screen: master volume (shared with the PC's tray volume) and
## one per part of the mix. All saved to disk.
## The pause screen's panel: SOUND / GRAPHICS / TESTING tabs, plus Resume and Quit.
signal title_pressed          ## TITLE on the pause screen
signal test_action(id: String)
var _pages := {}
var _tab_btns := {}


func _build_pause_menu() -> void:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.05, 0.92)
	sb.border_color = Color(0.3, 0.3, 0.28)
	sb.set_border_width_all(1)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 14
	sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -420
	panel.offset_right = 420
	panel.offset_top = -270
	panel.offset_bottom = 300
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	v.add_child(tabs)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.custom_minimum_size = Vector2(796, 460)
	v.add_child(holder)
	for t in ["SOUND", "GRAPHICS", "CONTROLS", "TESTING"]:
		var b := _menu_button(t, 26)
		b.toggle_mode = true
		b.pressed.connect(func(): show_tab(t))
		tabs.add_child(b)
		_tab_btns[t] = b
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		holder.add_child(scroll)
		var page := VBoxContainer.new()
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 4)
		scroll.add_child(page)
		_pages[t] = scroll
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(sp)
	var resume := _menu_button("RESUME", 26)
	resume.pressed.connect(func(): set_paused(false))
	tabs.add_child(resume)
	var title := _menu_button("TITLE", 26)
	title.tooltip_text = "Back to the title screen (tonight starts again next time)"
	title.pressed.connect(func(): title_pressed.emit())
	tabs.add_child(title)
	var quit := _menu_button("QUIT", 26)
	quit.pressed.connect(func(): get_tree().quit())
	tabs.add_child(quit)
	_build_mixer(_pages["SOUND"].get_child(0))
	_build_graphics(_pages["GRAPHICS"].get_child(0))
	_build_controls(_pages["CONTROLS"].get_child(0))
	_build_testing(_pages["TESTING"].get_child(0))
	show_tab("SOUND")


func show_tab(t: String) -> void:
	_stop_binding()
	for k in _pages:
		_pages[k].visible = k == t
		_tab_btns[k].set_pressed_no_signal(k == t)


func _menu_button(text: String, size := 24) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", size)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var bs := StyleBoxFlat.new()
		bs.content_margin_left = 14
		bs.content_margin_right = 14
		bs.content_margin_top = 2
		bs.content_margin_bottom = 2
		bs.set_border_width_all(1)
		bs.border_color = Color(0.4, 0.4, 0.38)
		bs.bg_color = Color(0.1, 0.1, 0.1) if st == "normal" else (Color(0.91, 0.75, 0.44) if st in ["pressed", "hover_pressed"] else Color(0.2, 0.2, 0.19))
		b.add_theme_stylebox_override(st, bs)
	b.add_theme_color_override("font_color", Color(0.85, 0.85, 0.8))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 0.95))
	b.add_theme_color_override("font_pressed_color", Color(0.05, 0.05, 0.05))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.05, 0.05, 0.05))
	return b


func _caption(parent: Control, text: String) -> void:
	var l := _label(24, Color(0.91, 0.75, 0.44))
	l.reparent(parent)
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _toggle_row(parent: Control, title: String, key: String, note := "") -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var cb := CheckBox.new()
	cb.text = title
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_override("font", _font)
	cb.add_theme_font_size_override("font_size", 26)
	_style_check(cb)
	cb.button_pressed = Settings.graphics[key]
	cb.toggled.connect(func(on): Settings.set_graphics(key, on))
	row.add_child(cb)
	if note != "":
		var n := _label(22, Color(0.55, 0.55, 0.5))
		n.reparent(row)
		n.text = note


## Tick boxes you can see whether they're ticked or not.
func _style_check(cb: CheckBox) -> void:
	for st in [["checked", true], ["unchecked", false]]:
		var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
		for y in 20:
			for x in 20:
				if x < 2 or y < 2 or x > 17 or y > 17:
					img.set_pixel(x, y, Color(0.85, 0.85, 0.8))
				elif st[1] and x >= 5 and y >= 5 and x <= 14 and y <= 14:
					img.set_pixel(x, y, Color(0.91, 0.75, 0.44))
		cb.add_theme_icon_override(st[0], ImageTexture.create_from_image(img))


func _choice_row(parent: Control, title: String, key: String, options: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var l := _label(26, Color(0.85, 0.85, 0.8))
	l.reparent(row)
	l.text = title
	l.custom_minimum_size = Vector2(200, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var group := ButtonGroup.new()
	for i in options.size():
		var b := _menu_button(options[i], 22)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = Settings.graphics[key] == i
		b.pressed.connect(func(): Settings.set_graphics(key, i))
		row.add_child(b)


func _build_graphics(page: Control) -> void:
	_caption(page, "PICTURE")
	_choice_row(page, "Pixel size", "pixels", ["PS1 360", "480", "720", "FULL"])
	_choice_row(page, "Frame cap", "fps_cap", ["OFF", "30", "60", "120", "144"])
	_toggle_row(page, "Fullscreen", "fullscreen", "  (F11)")
	_toggle_row(page, "VSync", "vsync")
	_toggle_row(page, "Show FPS", "show_fps")
	_caption(page, "COMFORT")
	_choice_row(page, "Camera motion", "motion", ["FULL", "REDUCED", "MINIMAL"])
	_caption(page, "EFFECTS  (turn off for speed)")
	_toggle_row(page, "Mist and light beams", "mist", "  (biggest cost)")
	_toggle_row(page, "Wet reflections", "reflections")
	_toggle_row(page, "Corner shading", "ao")
	_toggle_row(page, "Bounced light", "bounce")
	_toggle_row(page, "Glow", "glow")
	_toggle_row(page, "Shadows", "shadows", "  (applies after a restart)")
	_caption(page, "RETRO LOOK")
	_toggle_row(page, "15-bit colour and dither", "retro_colour")
	_toggle_row(page, "Film grain", "grain")


# ------------------------------------------------------------------ CONTROLS
var _binding := ""            ## the job waiting for a key ("" = none)
var _key_btns := {}
var _key_note: Label
var _look_row: Dictionary
var _look_tick: CheckBox
const FIXED_KEYS := [["Mouse, left button", "Use what you're pointing at"], ["Mouse, right button", "Step back, sit back"],
	["Arrow keys", "Walk, as well as the keys above"], ["Esc", "Close, step back, then this screen"],
	["Space, Enter or a click", "Next line, on the phone"], ["1 to 4, or a click", "Pick what to say"],
	["Tab", "Turn the journal's page"], ["F11", "Full screen"], ["F12", "The testing menu"]]


func _build_controls(page: Control) -> void:
	_caption(page, "MOUSE, WHEN YOU'RE ON YOUR FEET")
	_look_row = _slider_row(page, "Speed", 1.0, func(v): Settings.set_look(v, Settings.look_invert))
	_look_row.slider.max_value = Settings.LOOK_MAX
	_look_row.slider.min_value = Settings.LOOK_MIN
	_look_row.slider.step = 0.05
	_look_row.row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_look_row.row.get_child(0).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_look_row.row.get_child(0).custom_minimum_size = Vector2(80, 0)
	_look_tick = CheckBox.new()
	_look_tick.text = "Upside down (push the mouse away to look down)"
	_look_tick.focus_mode = Control.FOCUS_NONE
	_look_tick.add_theme_font_override("font", _font)
	_look_tick.add_theme_font_size_override("font_size", 26)
	_style_check(_look_tick)
	_look_tick.toggled.connect(func(on): Settings.set_look(Settings.look_speed, on))
	page.add_child(_look_tick)
	_caption(page, "KEYS  (click one to change it)")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 4)
	page.add_child(grid)
	var ids: Array = Settings.KEY_ROWS.keys()
	for i in ids.size() - 4:          # walking on the left, everything else on the right
		for id in [ids[i] if i < 4 else "", ids[i + 4]]:
			if id == "":
				grid.add_child(Control.new())
				grid.add_child(Control.new())
				continue
			var l := _label(26, Color(0.85, 0.85, 0.8))
			l.reparent(grid)
			l.text = Settings.KEY_ROWS[id]
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			l.custom_minimum_size = Vector2(200, 0)
			var b := _menu_button("", 24)
			b.custom_minimum_size = Vector2(160, 0)
			b.pressed.connect(_start_binding.bind(id))
			grid.add_child(b)
			_key_btns[id] = b
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	page.add_child(row)
	var back := _menu_button("PUT THEM ALL BACK", 22)
	back.pressed.connect(func():
		_stop_binding()
		Settings.reset_controls()
		_key_note.text = "Everything's back to how it came.")
	row.add_child(back)
	_key_note = _label(22, Color(0.5, 0.78, 1.0))
	_key_note.reparent(row)
	_key_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_caption(page, "THESE STAY AS THEY ARE")
	var fixed := GridContainer.new()
	fixed.columns = 2
	fixed.add_theme_constant_override("h_separation", 24)
	page.add_child(fixed)
	for f in FIXED_KEYS:
		for i in 2:
			var l := _label(22, Color(0.85, 0.85, 0.8) if i == 0 else Color(0.6, 0.6, 0.55))
			l.reparent(fixed)
			l.text = f[i]
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	Settings.keys_changed.connect(_show_keys)
	_show_keys()


func _show_keys() -> void:
	for id in _key_btns:
		_key_btns[id].text = Settings.key_name(id)
	_look_row.slider.set_value_no_signal(Settings.look_speed)
	_look_row.pct.text = "%d%%" % int(round(Settings.look_speed * 100.0))
	_look_tick.set_pressed_no_signal(Settings.look_invert)
	if _roam_btn:
		_roam_btn.text = Settings.keyed(_roam_btn.get_meta("text", ""))
	if _objectives.size() > 0:
		_refresh_objectives()


func _start_binding(id: String) -> void:
	_stop_binding()
	_binding = id
	_key_btns[id].text = "PRESS A KEY"
	_key_note.text = "Esc leaves it as it is."


func _stop_binding() -> void:
	if _binding == "":
		return
	_binding = ""
	_key_note.text = ""
	_show_keys()


func _bind(code: int) -> void:
	var id := _binding
	if code == KEY_ESCAPE:
		_stop_binding()
		return
	if not Settings.key_free(code):
		_key_note.text = "%s always does the same job. Try another." % Settings.KEYS_TAKEN.get(code, OS.get_keycode_string(code))
		return
	_stop_binding()
	var other: String = Settings.set_key(id, code)
	_key_note.text = "%s: %s." % [Settings.KEY_ROWS[id], Settings.key_name(id)]
	if other != "":
		_key_note.text = "Swapped: %s is now %s." % [Settings.KEY_ROWS[other].to_lower(), Settings.key_name(other)]


## Buttons for trying things out without playing a whole night. main.gd does the work.
const TESTS := [
	["TIME", [["01:00", "time_1"], ["04:55 sunrise", "time_455"], ["06:58 shift end", "time_658"]]],
	["CARS", [["Next car now", "next_car"], ["Next car, at the window", "car_now"], ["Send a car home", "leaver"]]],
	["END OF NIGHT", [["Go to clock-out", "clockout"], ["Get up and leave", "leave"], ["End screen", "report"]]],
	["WEATHER", [["Clear", "w_clear"], ["Rain", "w_rain"], ["Storm", "w_storm"], ["Fog", "w_fog"], ["Lightning", "w_flash"]]],
	["BOOTH", [["Night 1 look", "booth_a"], ["Night 2 look", "booth_b"], ["Light flicker", "flicker"], ["Barrier", "gate"]]],
	["OUTSIDE", [["Ambulance on a call", "ambulance"], ["A fox", "fox"]]],
	["JUMP TO NIGHT", [["Night 1", "night_1"], ["Night 2", "night_2"], ["Night 3", "night_3"], ["Night 4", "night_4"], ["Night 5", "night_5"], ["Night 6", "night_6"]]],
	["NIGHT THREE ON", [["Unlock second hut + PC", "hut"], ["Car alarm", "alarm"], ["Police walk-round", "police"], ["Somebody back to their car", "owner"], ["Supervisor's spot check", "check"], ["Baxter at the back fence", "baxter"], ["Things in the crate", "crate"], ["Buy pick lock (free)", "picklock"], ["Boot wedge (free)", "wedge"], ["BootScan (free)", "scanner"]]],
	["BAXTER TONIGHT", [["Steady", "bx_steady"], ["Greedy", "bx_greedy"], ["Jumpy", "bx_jumpy"], ["Desperate", "bx_desperate"], ["Rough", "bx_rough"], ["Wants the ghetto blaster", "bx_want"]]],
	["THE BACK ROOM", [["Log me in to the hospital", "br_in"], ["Janet Lowe's file on the PC", "br_file"], ["A file nearly sent", "br_send"], ["Keith on the line", "br_keith"], ["Trace the call", "br_trace"], ["Police to the PC", "br_police"]]],
	["CO-OP: THE TWO HUTS", [["Radio set in my hands", "radio_kit"], ["Both masts up", "masts"], ["Radio link up", "link"]]],
	["SAVE", [["+5 coins", "coins"], ["Put my save back", "put_back"], ["Reset to night 1", "reset"], ["Weather readout", "readout"]]],
]


func _build_testing(page: Control) -> void:
	for group in TESTS:
		_caption(page, group[0])
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		page.add_child(row)
		for t in group[1]:
			var b := _menu_button(t[0], 22)
			var id: String = t[1]
			b.pressed.connect(func():
				if id in TESTS_SURE and not b.has_meta("sure"):
					_ask_sure(b, t[0])
				else:
					test_action.emit(id))
			row.add_child(b)
			if id == "put_back":
				_put_back_btn = b
	_caption(page, "Nothing here can lose your progress: your save is put to one side the first time a button changes it.")


## These start the night again, so they want a second click.
const TESTS_SURE := ["reset", "put_back", "night_1", "night_2", "night_3", "night_4", "night_5", "night_6"]
var _put_back_btn: Button


func _ask_sure(b: Button, text: String) -> void:
	b.set_meta("sure", true)
	b.text = "Sure? Click again"
	await get_tree().create_timer(3.0).timeout   # (runs while paused)
	if is_instance_valid(b):
		b.remove_meta("sure")
		b.text = text
		_refresh_put_back()


## "Put my save back" says what it would put back, and is only there when there's something to.
func _refresh_put_back() -> void:
	var d := SaveGame.copy_kept()
	_put_back_btn.visible = not d.is_empty()
	if not d.is_empty() and not _put_back_btn.has_meta("sure"):
		_put_back_btn.text = "Put my save back (night %d, %d coins)" % [int(d.get("night", 1)), int(d.get("coins", 0))]


func _build_mixer(box: Control) -> void:

	var master := _slider_row(box, "VOLUME", Settings.volume, func(v): Settings.set_volume(v))
	var mute := CheckBox.new()
	mute.text = "MUTE"
	mute.add_theme_font_override("font", _font)
	mute.add_theme_font_size_override("font_size", 26)
	_style_check(mute)
	mute.button_pressed = Settings.muted
	mute.toggled.connect(func(on): Settings.set_muted(on))
	master.row.add_child(mute)
	Settings.volume_changed.connect(func(v: float, m: bool):
		if not is_equal_approx(master.slider.value, v):
			master.slider.set_value_no_signal(v)
		master.pct.text = "%d%%" % int(round(v * 100.0))
		mute.set_pressed_no_signal(m))
	for key in Settings.CHANNELS:
		var k: String = key
		var r := _slider_row(box, Settings.CHANNELS[k], Settings.mix[k], func(v): Settings.set_mix(k, v))
		var pad := Control.new()
		pad.custom_minimum_size = Vector2(mute.get_combined_minimum_size().x, 0)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.row.add_child(pad)


func _slider_row(parent: Control, title: String, value: float, on_change: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var lbl := _label(28, Color(0.85, 0.85, 0.8))
	lbl.reparent(row)
	lbl.text = title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.custom_minimum_size = Vector2(230, 0)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.01
	sl.value = value
	sl.custom_minimum_size = Vector2(220, 28)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sl)
	var pct := _label(28, Color(0.85, 0.85, 0.8))
	pct.reparent(row)
	pct.custom_minimum_size = Vector2(60, 0)
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	pct.text = "%d%%" % int(round(value * 100.0))
	sl.value_changed.connect(func(v):
		pct.text = "%d%%" % int(round(v * 100.0))
		on_change.call(v))
	return {"row": row, "slider": sl, "pct": pct}


# ============================================================ story UI
## Subtitles: one line at a time with the speaker's name. Returns when the line is done
## (after `seconds`, or sooner if the player clicks to skip).
## click_through: stay up until the player clicks (phone calls), however long that takes.
func say(speaker: String, text: String, seconds := -1.0, click_through := false) -> void:
	if Net.active():
		click_through = false   # co-op: nobody waits for one player's click
	_relay("say", [speaker, text, seconds, click_through])
	text = Settings.keyed(text)
	if overhearing:   # co-op: someone else's conversation goes in the small feed under the objectives
		overheard(speaker, text)
		if seconds < 0.0:
			seconds = clampf(1.6 + text.length() * 0.075, 3.0, 9.0)
		await _sleep(seconds)
		return
	if seconds < 0.0:
		seconds = clampf(1.6 + text.length() * 0.075, 3.0, 9.0)
	if click_through:
		seconds = INF
	waiting_click = click_through
	_sub_id += 1
	var id := _sub_id
	_sub.text = ("[color=#e8c070]%s:[/color]  %s" % [speaker.to_upper(), text]) if speaker != "" else "[i]%s[/i]" % text
	if click_through:
		_sub.text += "\n[right][color=#8a8a80][font_size=22]click to continue[/font_size][/color][/right]"
	_sub_box.visible = true
	_sub_skip = false
	_speak(speaker, text)
	var left := seconds
	while left > 0.0 and not _sub_skip and id == _sub_id:
		await _frame()
		if not get_tree().paused:
			left -= get_process_delta_time()
	if id == _sub_id:
		_sub_box.visible = false
		waiting_click = false
		_voice.stop()


## Click while a line is showing: move on to the next one.
signal _never   ## never emitted: a coroutine waiting on it is parked for good


## Frame and timer waits that park (instead of spinning) if the HUD has left the scene tree.
func _frame() -> void:
	if is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		await _never


func _sleep(sec: float) -> void:
	if is_inside_tree():
		await get_tree().create_timer(sec).timeout
	if not is_inside_tree():
		await _never


func skip_line() -> bool:
	if _sub_box.visible:
		_sub_skip = true
		_voice_id += 1
		_voice.stop()
		return true
	return false


func clear_lines() -> void:
	_sub_id += 1
	_sub_box.visible = false
	waiting_click = false
	_voice.stop()


func _speak(speaker: String, text: String) -> void:
	_voice.stop()
	_voice_id += 1
	if speaker == "":   # a narrated line: nobody is talking
		return
	Babble.ask(text, speaker, _say_babble.bind(_voice_id))   # (a tenth of a second's work)


func _exit_tree() -> void:
	Babble.finish()


## Somebody talking whose words are already on the screen (the haggling panel): just the voice.
var _aside := false
func voice_only(speaker: String, text: String) -> void:
	_aside = true
	_speak(speaker, text)


func voice_stop() -> void:
	_aside = false
	_voice.stop()


func _say_babble(wav: AudioStreamWAV, id: int) -> void:
	if id != _voice_id or not (_sub_box.visible or _aside):
		return   # they've moved on
	_voice.stream = wav
	_voice.bus = "Phone" if on_phone else "UI"
	_voice.volume_db = VOICE_DB + (1.0 if on_phone else 0.0) + Settings.mix_db("voices")
	_voice.play()


## A short notice at the top of the screen ("A car has pulled up at the barrier").
func notify(text: String, seconds := 4.0) -> void:
	_relay("notify", [text, seconds])
	# Under the coins and left of the objectives, over as many lines as it takes: long ones used to run
	# through the coins and off the edge of a small window.
	var half := clampf(get_viewport().get_visible_rect().size.x / 2.0 - 316.0, 200.0, 460.0)
	_note.offset_left = -half
	_note.offset_right = half
	_note.text = Settings.keyed(text)
	_note.offset_bottom = _note.offset_top + 36.0   # (it grows down from here to fit)
	_note_id += 1
	var id := _note_id
	var tw := create_tween()
	tw.tween_property(_note, "modulate:a", 1.0, 0.3)
	await _sleep(seconds)
	if id == _note_id:
		create_tween().tween_property(_note, "modulate:a", 0.0, 0.8)


## The arrows at the screen edges: < turns to the side window, > turns back to the desk.
func set_look_left(show: bool) -> void:
	look_left_btn.visible = show


func set_look_back(show: bool) -> void:
	look_back_btn.visible = show


## End-of-night report card. Click to dismiss.
signal overlay_changed(open: bool)


func show_report(text: String) -> void:
	overlay_changed.emit(true)
	_obj_box.visible = false
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.86)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	move_child(bg, 1)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 120
	scroll.offset_right = -120
	scroll.offset_top = 30
	scroll.offset_bottom = -30
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS   # clicks still reach the backdrop and close the report
	bg.add_child(scroll)
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for n in ["normal_font", "bold_font", "italics_font", "mono_font"]:
		l.add_theme_font_override(n, _font)
	for n in ["normal_font_size", "bold_font_size", "italics_font_size", "mono_font_size"]:
		l.add_theme_font_size_override(n, 26)
	l.add_theme_color_override("default_color", Color(0.85, 0.92, 0.85))
	l.text = text + "\n\n[center][color=#8a8a80](click to carry on sitting in the booth)[/color][/center]"
	scroll.add_child(l)
	bg.modulate.a = 0.0
	create_tween().tween_property(bg, "modulate:a", 1.0, 1.5)
	bg.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			overlay_changed.emit(false)
			bg.queue_free())


# ============================================================ objectives and coins
func _build_objectives() -> void:
	_money_label = _label(32, Color(0.96, 0.84, 0.4))
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_money_label.offset_left = -300
	_money_label.offset_right = -16
	_money_label.offset_top = 10
	_money_label.offset_bottom = 46
	_money_label.modulate.a = 0.55
	_show_money(0.0)

	_obj_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.5)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	sb.set_corner_radius_all(3)
	_obj_box.add_theme_stylebox_override("panel", sb)
	_obj_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_obj_box.offset_left = -316
	_obj_box.offset_right = -16
	_obj_box.offset_top = 50
	_obj_box.offset_bottom = 50
	_obj_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_box.visible = false
	add_child(_obj_box)
	_obj_text = RichTextLabel.new()
	_obj_text.bbcode_enabled = true
	_obj_text.fit_content = true
	_obj_text.scroll_active = false
	_obj_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_text.add_theme_font_override("normal_font", _font)
	_obj_text.add_theme_font_size_override("normal_font_size", 22)
	_obj_text.add_theme_color_override("default_color", Color(0.9, 0.9, 0.85))
	_obj_box.add_child(_obj_text)


var night := 0   ## the night being played (shown beside the coins); 0 = not shown
var _status_label: Label


## A choice box in the middle of the screen. Returns the index of the button pressed.
func choose(title: String, text: String, options: Array) -> int:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.06, 0.96)
	sb.border_color = Color(0.91, 0.75, 0.44)
	sb.set_border_width_all(2)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 18
	sb.content_margin_bottom = 20
	box.add_theme_stylebox_override("panel", sb)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	box.add_child(v)
	var t := _label(34, Color(0.91, 0.75, 0.44))
	t.reparent(v)
	t.text = title
	var b := _label(26, Color(0.9, 0.9, 0.85))
	b.reparent(v)
	b.text = text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(520, 0)
	# One under the other: side by side, the Nite Stop's ran off both edges of a small window.
	var row := VBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var picked := [-1]
	for i in options.size():
		var btn := _menu_button(str(options[i]), 24)
		var idx := i
		btn.pressed.connect(func(): picked[0] = idx)
		row.add_child(btn)
	while picked[0] < 0:
		await get_tree().process_frame
	dim.queue_free()
	return picked[0]


var _carry_label: Label


## What the guard is carrying (bottom right), e.g. "CARRYING: guitar, radio  (3/3)".
func set_carry(text: String) -> void:
	if _carry_label == null:
		_carry_label = _label(24, Color(0.95, 0.85, 0.55))
		_carry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_carry_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_carry_label.offset_left = -700
		_carry_label.offset_right = -20
		_carry_label.offset_top = -100
		_carry_label.offset_bottom = -72
	_carry_label.text = text
	_carry_label.visible = text != ""


## Single player: the survival meters, Dale's reports and the risk, under the coins.
##   HEAT ||.  FOOD |||  RENT |||     REPORTS 2/10   RISK 15%
func set_status(meters: Dictionary, reports: int, risk: int) -> void:
	if _status_label == null:
		_status_label = _label(22, Color(0.85, 0.8, 0.6))
		_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_status_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_status_label.offset_left = -640
		_status_label.offset_right = -16
		_status_label.offset_top = 44
		_status_label.offset_bottom = 70
		_status_label.modulate.a = 0.75
		_obj_box.offset_top = 80
		_obj_box.offset_bottom = 80
	var t := ""
	for k in ["heat", "food", "rent"]:
		var n := int(meters.get(k, 3))
		t += "%s %s%s   " % [k.to_upper(), "|".repeat(n), ".".repeat(maxi(0, 3 - n))]
	t += "  REPORTS %d/10" % reports
	if risk > 0:
		t += "   RISK %d%%" % risk
	_status_label.text = t
	var danger := reports >= 7 or risk >= 70
	for k in meters:
		if int(meters[k]) <= 1:
			danger = true
	_status_label.label_settings.font_color = Color(1.0, 0.5, 0.4) if danger else Color(0.85, 0.8, 0.6)


func _show_money(v: float) -> void:
	_money_shown = v
	_money_label.text = ("NIGHT %d     " % night if night > 0 else "") + "COINS: %d" % int(round(v))


const NIGHT_WORDS := ["ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE", "TEN"]


## Which night it is: shown top right all night, and as a title in the middle as the night begins.
func set_night(n: int, date_text := "", show_title := true) -> void:
	night = n
	_show_money(_money_shown)
	if not show_title:
		return
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.offset_left = -400
	box.offset_right = 400
	box.offset_top = -140
	box.offset_bottom = -20
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var t := Label.new()
	t.text = "NIGHT " + (NIGHT_WORDS[n - 1] if n >= 1 and n <= NIGHT_WORDS.size() else str(n))
	t.add_theme_font_override("font", _font)
	t.add_theme_font_size_override("font_size", 84)
	t.add_theme_color_override("font_color", Color(0.91, 0.75, 0.44))
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	t.add_theme_constant_override("shadow_offset_x", 3)
	t.add_theme_constant_override("shadow_offset_y", 3)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	if date_text != "":
		var d := Label.new()
		d.text = date_text
		d.add_theme_font_override("font", _font)
		d.add_theme_font_size_override("font_size", 32)
		d.add_theme_color_override("font_color", Color(0.85, 0.84, 0.78))
		d.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(d)
	box.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(box, "modulate:a", 1.0, 1.2)
	tw.tween_interval(3.0)
	tw.tween_property(box, "modulate:a", 0.0, 1.5)
	tw.tween_callback(box.queue_free)


## How many coins the player has. It counts there slowly (about a third of a second per coin).
func set_money(v: int, animate := true) -> void:
	_relay("set_money", [v, animate])
	money = v
	if _money_tween:
		_money_tween.kill()
	if not animate:
		_show_money(float(v))
		return
	_money_tween = create_tween()
	_money_tween.tween_property(_money_label, "modulate:a", 1.0, 0.3)
	_money_tween.tween_method(_show_money, _money_shown, float(v), maxf(0.4, absf(v - _money_shown) * 0.35))
	_money_tween.tween_interval(0.8)
	_money_tween.tween_property(_money_label, "modulate:a", 0.55, 1.2)


func set_objectives(list: Array) -> void:
	_relay("set_objectives", [list])
	_objectives.clear()
	for o in list:
		_objectives.append({"id": o[0], "text": o[1], "done": false})
	_refresh_objectives()


func add_objective(id: String, text: String) -> void:
	_relay("add_objective", [id, text])
	for o in _objectives:
		if o.id == id:
			return
	_objectives.append({"id": id, "text": text, "done": false})
	_refresh_objectives()


func complete_objective(id: String) -> void:
	_relay("complete_objective", [id])
	for o in _objectives:
		if o.id == id and not o.done:
			o.done = true
			_refresh_objectives()


var _main := ""   ## the journal's main job, pinned at the top of the box


## The journal's main job (pinned there for everyone in co-op); "" takes it off.
func set_main(text: String) -> void:
	_main = text
	_refresh_objectives()


func _refresh_objectives() -> void:
	var t := ""
	if _main != "":
		t += "[color=#f0a0a0]MAIN JOB[/color]  [color=#9a9a90](%s)[/color]\n[color=#f4dcc0]%s[/color]\n" % [Settings.key_name("journal"), _main]
	t += "[color=#e8c070]OBJECTIVES[/color]"
	for o in _objectives:
		if o.done:
			t += "\n[color=#7d8a74][lb]x[rb] [s]%s[/s][/color]" % o.text
		else:
			t += "\n[lb]  [rb] %s" % o.text
	_obj_text.text = Settings.keyed(t)
	_obj_box.visible = not _objectives.is_empty() or _main != ""


## Co-op: while another guard is in a conversation, its lines go in a small feed under the objectives
## (so the others can follow it, and see the options, without the big subtitles in their way).
var overhearing := false
var _feed: RichTextLabel
var _feed_lines: Array = []   ## [text, time shown]


func overheard(speaker: String, text: String, col := Color(0.91, 0.75, 0.44)) -> void:
	if _feed == null:
		_feed = RichTextLabel.new()
		_feed.bbcode_enabled = true
		_feed.fit_content = true
		_feed.scroll_active = false
		_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_feed.add_theme_font_override("normal_font", _font)
		_feed.add_theme_font_override("italics_font", _font)
		_feed.add_theme_font_size_override("normal_font_size", 17)
		_feed.add_theme_font_size_override("italics_font_size", 17)
		var fb := StyleBoxFlat.new()
		fb.bg_color = Color(0, 0, 0, 0.55)
		fb.content_margin_left = 10
		fb.content_margin_right = 10
		fb.content_margin_top = 5
		fb.content_margin_bottom = 6
		fb.set_corner_radius_all(3)
		_feed.add_theme_stylebox_override("normal", fb)
		_feed.add_theme_color_override("default_color", Color(0.85, 0.85, 0.8))
		_feed.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		_feed.add_theme_constant_override("shadow_offset_x", 1)
		_feed.add_theme_constant_override("shadow_offset_y", 1)
		_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_feed.offset_left = -316
		_feed.offset_right = -16
		add_child(_feed)
	var t := ("[color=#%s]%s:[/color] %s" % [col.to_html(false), speaker.to_upper(), text]) if speaker != "" else "[color=#a0a090]%s[/color]" % text
	_feed_lines.append([t, Time.get_ticks_msec()])
	while _feed_lines.size() > 4:
		_feed_lines.pop_front()
	_refresh_feed()


func _refresh_feed() -> void:
	if _feed == null:
		return
	var now := Time.get_ticks_msec()
	_feed_lines = _feed_lines.filter(func(l): return now - int(l[1]) < 12000)
	var out := []
	for l in _feed_lines:
		out.append(l[0])
	_feed.text = "\n".join(out)
	_feed.visible = not out.is_empty()
	_feed.offset_top = _obj_box.offset_top + (_obj_box.size.y + 6.0 if _obj_box.visible else 0.0)
	_feed.offset_bottom = _feed.offset_top + 220.0


## Standing up: a dot in the middle of the view to aim with.
func set_crosshair(on: bool) -> void:
	if _cross == null:
		_cross = ColorRect.new()
		_cross.color = Color(0.92, 0.92, 0.86, 0.85)
		_cross.size = Vector2(4, 4)
		_cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_cross.offset_left = -2
		_cross.offset_top = -2
		_cross.offset_right = 2
		_cross.offset_bottom = 2
		_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_cross)
		move_child(_cross, 0)
	_cross.visible = on


## A big button at the bottom of the screen (e.g. "GET UP"). Returns when it's pressed.
# ============================================================ dialog choices


func _build_choices() -> void:
	_choice_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.7)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	sb.set_corner_radius_all(4)
	_choice_box.add_theme_stylebox_override("panel", sb)
	_choice_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_choice_box.offset_left = -430
	_choice_box.offset_right = 430
	_choice_box.grow_vertical = Control.GROW_DIRECTION_BEGIN   # sizes to its rows and grows upward
	_choice_box.offset_top = -30
	_choice_box.offset_bottom = -30
	_choice_box.visible = false
	add_child(_choice_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_choice_box.add_child(v)
	_choice_head = Label.new()
	_choice_head.add_theme_font_override("font", _font)
	_choice_head.add_theme_font_size_override("font_size", 22)
	_choice_head.add_theme_color_override("font_color", Color(0.75, 0.75, 0.7))
	v.add_child(_choice_head)
	for i in 4:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_override("font", _font)
		b.add_theme_font_size_override("font_size", 28)
		for st in ["normal", "hover", "pressed", "disabled"]:
			var f := StyleBoxFlat.new()
			f.bg_color = Color(1, 1, 1, 0.0) if st == "normal" else (Color(0.91, 0.75, 0.44, 0.28) if st != "disabled" else Color(1, 1, 1, 0.0))
			f.content_margin_left = 8
			f.content_margin_right = 8
			f.content_margin_top = 2
			f.content_margin_bottom = 2
			f.set_corner_radius_all(3)
			b.add_theme_stylebox_override(st, f)
		b.add_theme_color_override("font_color", Color(0.92, 0.92, 0.88))
		b.add_theme_color_override("font_hover_color", Color(1, 0.92, 0.6))
		b.add_theme_color_override("font_disabled_color", Color(0.55, 0.55, 0.52))
		b.pressed.connect(_pick_choice.bind(i))
		b.visible = false
		v.add_child(b)
		_choice_rows.append(b)
	_choice_bar = ProgressBar.new()
	_choice_bar.show_percentage = false
	_choice_bar.custom_minimum_size = Vector2(0, 8)
	_choice_bar.max_value = 1.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.12)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.91, 0.75, 0.44)
	_choice_bar.add_theme_stylebox_override("background", bg)
	_choice_bar.add_theme_stylebox_override("fill", fg)
	v.add_child(_choice_bar)


## Show the numbered options under the speaker. `entries` = [{text, safe, ...}] from the dialog runner.
## `can_answer` is false for players who are only watching someone else answer.
func show_choices(entries: Array, seconds: float, can_answer: bool, owner_label: String) -> void:
	if overhearing and not can_answer:
		var opts := []
		for i in entries.size():
			opts.append("%d %s" % [i + 1, entries[i].text])
		overheard("", "%s is choosing:  %s" % [owner_label, "   ".join(opts)])
		return
	_choice_open = true
	_choice_can_answer = can_answer
	_choice_count = entries.size()
	for i in _choice_rows.size():
		var b: Button = _choice_rows[i]
		b.visible = i < entries.size()
		if i < entries.size():
			b.text = "%d   %s" % [i + 1, entries[i].text]
			b.disabled = not can_answer
	_choice_head.text = "Choose a reply  (click, or press 1-%d)" % entries.size() if can_answer else "%s is choosing a reply..." % owner_label
	_choice_bar.visible = seconds > 0.0
	_choice_bar.value = 1.0
	_choice_box.visible = true
	_prompt.visible = false
	_hint.visible = false
	# The speaker's last line stays up above the options.
	var shift := 70.0 + 42.0 * entries.size()
	_sub_box.visible = true
	_sub_box.offset_top = _sub_rest_top - shift
	_sub_box.offset_bottom = _sub_rest_top + 90.0 - shift


func hide_choices() -> void:
	_choice_open = false
	_choice_box.visible = false
	_prompt.visible = true
	_hint.visible = true
	_sub_box.visible = false
	_sub_box.offset_top = _sub_rest_top
	_sub_box.offset_bottom = _sub_rest_top + 90.0


func update_choice_time(left: float, total: float) -> void:
	_choice_bar.value = left / total if total > 0.0 else 1.0
	if total > 0.0 and left < total * 0.25:
		_choice_head.text = "Choose a reply  -  %d seconds left" % int(ceil(left)) if _choice_can_answer else _choice_head.text


func _pick_choice(i: int) -> void:
	if _choice_open and _choice_can_answer and i < _choice_count:
		choice_picked.emit(i)


func _input(event: InputEvent) -> void:
	if _binding != "" and event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			_bind(event.keycode)
		return
	if not _choice_open or not _choice_can_answer or paused:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k >= KEY_1 and k <= KEY_4 and k - KEY_1 < _choice_count:
			get_viewport().set_input_as_handled()
			_pick_choice(k - KEY_1)


## What the player said. If the timer ran out and the safe option was picked for them, say so.
func say_player(label: String, text: String, auto: bool) -> void:
	if overhearing:
		overheard(label, text + ("  (timed out)" if auto else ""), Color(0.5, 0.78, 1.0))
		return
	var t := "[color=#7fc8ff]%s:[/color]  %s" % [label, text]
	if auto:
		t += "\n[color=#ff9060][i]No answer - the safe option was chosen for you.[/i][/color]"
	_sub_id += 1
	var id := _sub_id
	_sub.text = t
	_sub_box.visible = true
	_sub_skip = false
	_voice.stop()
	var left := 3.2 if not auto else 4.5
	while left > 0.0 and not _sub_skip and id == _sub_id:
		await _frame()
		if not get_tree().paused:
			left -= get_process_delta_time()
	if id == _sub_id:
		_sub_box.visible = false


func big_button(text: String) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 34)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.91, 0.75, 0.44) if st != "hover" else Color(1.0, 0.85, 0.55)
		sb.content_margin_left = 30
		sb.content_margin_right = 30
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		b.add_theme_stylebox_override(st, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color(0.05, 0.05, 0.05))
	b.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	b.offset_left = -110
	b.offset_right = 110
	b.offset_top = -150
	b.offset_bottom = -96
	add_child(b)
	await b.pressed
	b.queue_free()


var _cross: ColorRect
var _tip_box: PanelContainer
var _tip_label: Label
var _tips: Array = []
var _tip_busy := false


## A guide tip in the bottom-left corner ("TIP: you can write things down..."). Each one is
## shown once per save slot (id), then never again.
func tip(id: String, text: String, seconds := 11.0) -> void:
	_relay("tip", [id, text, seconds])
	if SaveGame.tip_seen(id):
		return
	SaveGame.mark_tip(id)
	_tips.append([text, seconds])
	if not _tip_busy:
		_next_tip()


func _next_tip() -> void:
	if _tips.is_empty():
		_tip_busy = false
		return
	_tip_busy = true
	if _tip_box == null:
		_tip_box = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.07, 0.06, 0.88)
		sb.border_color = Color(0.91, 0.75, 0.44)
		sb.border_width_left = 4
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		sb.content_margin_top = 10
		sb.content_margin_bottom = 12
		_tip_box.add_theme_stylebox_override("panel", sb)
		_tip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_tip_box)
		move_child(_tip_box, 0)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tip_box.add_child(v)
		var head := _label(22, Color(0.91, 0.75, 0.44))
		head.reparent(v)
		head.text = "TIP"
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_tip_label = _label(24, Color(0.9, 0.9, 0.85))
		_tip_label.reparent(v)
		_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_tip_label.custom_minimum_size = Vector2(420, 0)
	var t: Array = _tips.pop_front()
	_tip_label.text = Settings.keyed(t[0])
	_tip_box.visible = true
	_tip_box.modulate.a = 0.0
	await _frame()
	var h := _tip_box.get_combined_minimum_size().y
	_tip_box.size = Vector2(452, h)
	_tip_box.position = Vector2(18, get_viewport().get_visible_rect().size.y - 70 - h)
	_tip_box.modulate.a = 0.0
	_tip_box.visible = true
	var tw := create_tween()
	tw.tween_property(_tip_box, "modulate:a", 1.0, 0.4)
	tw.tween_interval(t[1])
	tw.tween_property(_tip_box, "modulate:a", 0.0, 0.8)
	await tw.finished
	_tip_box.visible = false
	_next_tip()


func _build_story_ui() -> void:
	_sub_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.62)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	_sub_box.add_theme_stylebox_override("panel", sb)
	_sub_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_sub_box.offset_left = -430
	_sub_box.offset_right = 430
	_sub_box.offset_top = -190
	_sub_box.offset_bottom = -100
	_sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_box.visible = false
	add_child(_sub_box)
	move_child(_sub_box, 0)
	_sub = RichTextLabel.new()
	_sub.bbcode_enabled = true
	_sub.fit_content = true
	_sub.scroll_active = false
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.add_theme_font_override("normal_font", _font)
	_sub.add_theme_font_override("italics_font", _font)
	_sub.add_theme_font_size_override("normal_font_size", 30)
	_sub.add_theme_font_size_override("italics_font_size", 30)
	_sub.add_theme_color_override("default_color", Color(0.92, 0.92, 0.88))
	_sub_box.add_child(_sub)

	_note = _label(30, Color(0.95, 0.85, 0.55))
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_note.offset_top = 78
	_note.offset_bottom = 114
	_note.offset_left = -324
	_note.offset_right = 324
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.modulate.a = 0.0

	_build_choices()
	look_left_btn = _edge_button("<", true)
	look_back_btn = _edge_button(">", false)


func _edge_button(text: String, left: bool) -> Button:
	var look_left_btn := Button.new()
	look_left_btn.text = text
	look_left_btn.focus_mode = Control.FOCUS_NONE
	look_left_btn.add_theme_font_override("font", _font)
	look_left_btn.add_theme_font_size_override("font_size", 54)
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0, 0, 0, 0.0)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0, 0, 0, 0.35)
	look_left_btn.add_theme_stylebox_override("normal", flat)
	look_left_btn.add_theme_stylebox_override("hover", hover)
	look_left_btn.add_theme_stylebox_override("pressed", hover)
	look_left_btn.add_theme_color_override("font_color", Color(0.85, 0.85, 0.8, 0.45))
	look_left_btn.add_theme_color_override("font_hover_color", Color(1, 0.9, 0.6, 0.95))
	look_left_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT if left else Control.PRESET_CENTER_RIGHT)
	look_left_btn.offset_left = 0 if left else -54
	look_left_btn.offset_right = 54 if left else 0
	look_left_btn.offset_top = -70
	look_left_btn.offset_bottom = 70
	look_left_btn.visible = false
	add_child(look_left_btn)
	return look_left_btn


# ============================================================ get up / sit down (night three on)
var _roam_btn: Button


## The small button in the bottom-right corner. "" hides it.
func set_roam_button(text: String) -> void:
	if _roam_btn == null:
		_roam_btn = Button.new()
		_roam_btn.focus_mode = Control.FOCUS_NONE
		_roam_btn.add_theme_font_override("font", _font)
		_roam_btn.add_theme_font_size_override("font_size", 26)
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0, 0, 0, 0.45) if st == "normal" else Color(0.91, 0.75, 0.44, 0.3)
			sb.border_color = Color(0.91, 0.75, 0.44, 0.6)
			sb.set_border_width_all(1)
			sb.content_margin_left = 14
			sb.content_margin_right = 14
			_roam_btn.add_theme_stylebox_override(st, sb)
		_roam_btn.add_theme_color_override("font_color", Color(0.85, 0.84, 0.78))
		_roam_btn.add_theme_color_override("font_hover_color", Color(1, 0.9, 0.6))
		_roam_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_roam_btn.offset_left = -230
		_roam_btn.offset_right = -18
		_roam_btn.offset_top = -64
		_roam_btn.offset_bottom = -22
		_roam_btn.pressed.connect(func(): roam_pressed.emit())
		add_child(_roam_btn)
	_roam_btn.text = Settings.keyed(text)
	_roam_btn.set_meta("text", text)      # (with the key left open, for when it's changed)
	_roam_btn.visible = text != ""
