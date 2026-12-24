extends Node
## Walkie-talkies (co-op): everybody has one on their shoulder. The radio key brings up four things to say,
## which depend on whether you're in the hut or out on the lot; a number (or a click) says it. The others hear
## a crackly voice and read it on their own set. That makes keeping a lookout a job worth doing.
##
## Heavy rain gets into it: words drop out, and in a proper storm half of it's gone.
##
## CO-OP: a guest asks (`Net.request("walkie", [place, n])`), the host works out what got through and sends it to
## everybody (`Net.send("walkie", [who, text, crackle])`), so everyone hears the same.

const Babble := preload("res://scripts/ui/babble.gd")
const PlayerModel := preload("res://scripts/world/player_model.gd")

## What there is to say: [what it is, the words].
const CALLS := {
	"lot": [["police", "Police. Keep your head down."], ["owner", "Owner coming back. Shut it."],
		["clear", "All clear out here."], ["hand", "Give us a hand out here?"]],
	"hut": [["police", "Police about. Mind yourself."], ["car", "Car coming in. Mind the road."],
		["clear", "All clear."], ["back", "Can you come back to the hut?"]],
}
const EVERY := 2.0            ## seconds between one guard's calls
const SHOWN := 6.0            ## how long a call stays up
const RAIN_FROM := 0.55       ## how hard it has to rain before words go missing
const SEES := 45.0            ## metres: near enough to really have seen the police

var story
var world
var hud
var test_on := false          ## (testing: works with nobody else in the game)
var is_open := false
var heard: Array = []         ## [who, text] of every call this machine heard
var _place := "hut"
var _last := {}               ## who -> when they last said something
var _talk_until := 0.0
var _box: PanelContainer
var _head: Label
var _msg: Label
var _rows: Array = []
var _hide_at := 0.0
var _voice: AudioStreamPlayer
var _call_n := 0


func setup(p_story) -> void:
	story = p_story
	world = p_story.world
	hud = p_story.hud
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Phone"
	add_child(_voice)
	_voice.finished.connect(func(): world.ambience.play_ui("radio_click", -16.0))
	_build()


func works() -> bool:
	return Net.active() or test_on


## The radio key.
func toggle() -> void:
	if story.ending or not story.started:
		return
	if not works():
		world.ambience.play_ui("radio_static", -20.0)
		hud.notify_local("The handset hisses. There's nobody on the other end. (The radios are for co-op.)", 4.0)
		return
	if is_open:
		_shut()
		return
	if hud._choice_open and hud._choice_can_answer:   # (the number keys are theirs)
		hud.notify_local("Answer them first.", 2.0)
		return
	is_open = true
	_place = "lot" if story.roam and story.roam.outside else "hut"
	world.ambience.play_ui("radio_click", -12.0)
	_head.text = "RADIO   say what?   (%s: put it away)" % Settings.key_name("radio")
	_head.add_theme_color_override("font_color", Color(0.6, 0.66, 0.55))
	_msg.visible = false
	for i in _rows.size():
		_rows[i].text = "%d   %s" % [i + 1, CALLS[_place][i][1]]
		_rows[i].visible = true
	_show()


func _shut() -> void:
	is_open = false
	_box.visible = false


## The handset's up to this guard's mouth (the others see it).
func talking() -> bool:
	return is_open or Time.get_ticks_msec() * 0.001 < _talk_until


func _process(_delta: float) -> void:
	if is_open and (story.ending or (hud._choice_open and hud._choice_can_answer)):
		_shut()
	if not is_open and _box.visible and Time.get_ticks_msec() * 0.001 > _hide_at:
		_box.visible = false


func _input(event: InputEvent) -> void:
	if not is_open or hud.paused or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var n: int = event.keycode - KEY_1
	if n >= 0 and n < 4:
		get_viewport().set_input_as_handled()
		pick(n)


func pick(n: int) -> void:
	if not is_open:
		return
	_shut()
	_talk_until = Time.get_ticks_msec() * 0.001 + 2.5
	if story.guest:
		Net.request("walkie", [_place, n])
	else:
		call_in(story.local_player_id, _place, n)


# ------------------------------------------------------------------ the host
func call_in(who: int, place: String, n: int) -> void:
	if not CALLS.has(place) or n < 0 or n >= CALLS[place].size():
		return
	var now := Time.get_ticks_msec() * 0.001 * Engine.time_scale
	if now - float(_last.get(who, -99.0)) < EVERY:
		return
	_last[who] = now
	var c: Array = CALLS[place][n]
	var bad := clampf((Weather.rain - RAIN_FROM) / (1.0 - RAIN_FROM), 0.0, 1.0)
	var text := garble(c[1], bad)
	Net.send("walkie", [who, text, bad])
	hear(who, text, bad)
	if c[0] == "police" and place == "lot" and story.events and is_instance_valid(story.events.police) \
			and story.events.task_open("t_lookout") and _where(who).distance_to(story.events.police.global_position) < SEES:
		story.events.task_done("t_lookout")
		story._tell(who, "Good spot. They'll have heard that in the hut.", 4.0)


func _where(who: int) -> Vector3:
	if who != story.local_player_id:
		var coop = get_tree().root.find_child("Coop", true, false)
		if coop and coop._guards.has(who):
			return (coop._guards[who].xf as Transform3D).origin
	return story.camera.global_position


## What gets through: up to half the words are lost, never all of them.
static func garble(text: String, bad: float) -> String:
	if bad <= 0.0:
		return text
	var words := text.split(" ", false)
	var out := PackedStringArray()
	var lost := 0
	for w in words:
		if randf() < bad * 0.55 and lost < words.size() / 2:
			lost += 1
			if out.is_empty() or out[out.size() - 1] != "...":
				out.append("...")
		else:
			out.append(w)
	return " ".join(out)


# ------------------------------------------------------------------ everybody
func hear(who: int, text: String, bad: float) -> void:
	heard.append([who, text])
	var me: bool = who == story.local_player_id
	var g := Net.guard_of(who)
	_head.text = "RADIO   %s" % ("you" if me else "P%d" % (g + 1))
	_head.add_theme_color_override("font_color", (PlayerModel.DESIGNS[g % PlayerModel.DESIGNS.size()].accent as Color).lightened(0.25))
	_msg.text = text
	_msg.visible = true
	for r in _rows:
		r.visible = false
	is_open = false
	_hide_at = Time.get_ticks_msec() * 0.001 + (2.5 if me else SHOWN)
	_show()
	world.ambience.play_ui("radio_click", -14.0 if me else -8.0)
	if me:
		return
	world.ambience.play_ui("radio_static", lerpf(-26.0, -10.0, bad))
	_call_n += 1
	_voice.volume_db = hud.VOICE_DB + 2.0 - 5.0 * bad + Settings.mix_db("voices")
	Babble.ask(text.replace("...", ","), "Guard %d" % (g + 1), _speak.bind(_call_n))


func _exit_tree() -> void:
	Babble.finish()


func _speak(wav: AudioStreamWAV, n: int) -> void:
	if n == _call_n:
		_voice.stream = wav
		_voice.play()


# ------------------------------------------------------------------ what you see of it
func _build() -> void:
	_box = PanelContainer.new()
	_box.name = "Walkie"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.045, 0.055, 0.045, 0.88)
	sb.border_color = Color(0.32, 0.36, 0.28)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	_box.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_box.add_child(v)
	_head = _text(20, Color(0.6, 0.66, 0.55))
	v.add_child(_head)
	_msg = _text(25, Color(0.86, 0.93, 0.74))
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_msg)
	for i in 4:
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_override("font", hud._font)
		b.add_theme_font_size_override("font_size", 23)
		b.add_theme_color_override("font_color", Color(0.86, 0.93, 0.74))
		b.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.6))
		b.pressed.connect(pick.bind(i))
		v.add_child(b)
		_rows.append(b)
	hud.add_child(_box)
	_box.visible = false


func _text(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", hud._font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _show() -> void:
	_box.visible = true
	_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_box.offset_left = -372
	_box.offset_right = -18
	_box.offset_top = -116
	_box.offset_bottom = -116
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.mouse_filter = Control.MOUSE_FILTER_STOP if is_open else Control.MOUSE_FILTER_IGNORE
