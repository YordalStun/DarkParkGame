extends Control
## "New Hardware Found" on the old hut's PC, once both radio masts are up (co-op, night_events.gd): the
## set-up of the radio link, step by step, with a picture of what's going on. The transfer itself is
## `events.radio.progress` (the host runs it, faster or slower with the signal); this only shows it.

const W95 := preload("res://scripts/desktop/w95.gd")
const Dialogs := preload("res://scripts/desktop/dialogs.gd")
const LinkPicture := preload("res://scripts/desktop/link_picture.gd")

## [up to this much of the transfer, what the step's called, what it says while it's going].
const STEPS := [
	[0.08, "Tune the radio", "Tuning CB RADIO MODEM (COM2) to channel 14..."],
	[0.18, "Call the other computer", "Calling BOOTH2-PC..."],
	[0.86, "Copy the network files", ""],
	[1.0, "Test the link", "Testing: sending the quick brown fox and checking what comes back..."],
]
## What's copied over, and its share of the third step.
const FILES := [["RADIO.DRV", 118, 0.2], ["PROTOCOL.INI", 4, 0.03], ["PHONEBK.DAT", 31, 0.09], ["HUTNET.EXE", 402, 0.68]]

var os: Node
var events
var _pic: Control
var _marks: Array = []
var _names: Array = []
var _text: Label
var _bar: Control
var _left: Label
var _go: Button
var _step := -2


static func open(p_os: Node, p_events) -> Control:
	var win: Control = Dialogs.make(p_os, "New Hardware Found", "modem", Vector2(412, 284))
	var me: Control = load("res://scripts/desktop/link_setup.gd").new()
	me.name = "LinkSetup"
	me.set_anchors_preset(Control.PRESET_FULL_RECT)
	me.mouse_filter = Control.MOUSE_FILTER_PASS
	win.client.add_child(me)
	me._build(p_os, p_events, win)
	p_os.show_dialog(win, false)
	return win


func _build(p_os: Node, p_events, win: Control) -> void:
	os = p_os
	events = p_events
	_pic = LinkPicture.new()
	_pic.position = Vector2(10, 10)
	_pic.size = Vector2(win.client.size.x - 20, 104)
	_pic.linked = false
	_pic.show_line = false
	add_child(_pic)
	for i in STEPS.size():
		var m := Control.new()
		m.position = Vector2(14, 122 + i * 17)
		m.size = Vector2(12, 12)
		m.set_meta("s", 0)
		m.draw.connect(_draw_mark.bind(m))
		add_child(m)
		_marks.append(m)
		var l := Label.new()
		l.text = STEPS[i][1]
		l.position = Vector2(32, 121 + i * 17)
		add_child(l)
		_names.append(l)
	_text = Label.new()
	_text.position = Vector2(186, 122)
	_text.size = Vector2(206, 66)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(_text)
	_bar = Dialogs._bar(Vector2(14, 202), Vector2(win.client.size.x - 28, 16), W95.NAVY)
	add_child(_bar)
	_left = Label.new()
	_left.position = Vector2(14, 224)
	add_child(_left)
	_go = os.button("Set up link")
	_go.position = Vector2(288, 224)
	_go.size = Vector2(100, 24)
	_go.pressed.connect(func():
		_go.disabled = true
		os.play("radio_click", -8.0)
		events.start_link())
	add_child(_go)
	_process(0.0)


## A step's box: empty, an arrow for the one that's going, a tick for done.
func _draw_mark(m: Control) -> void:
	var s: int = m.get_meta("s")
	m.draw_rect(Rect2(0, 0, 12, 12), Color.WHITE if s != 1 else Color8(255, 255, 192))
	m.draw_rect(Rect2(0, 0, 12, 12), Color8(96, 96, 96), false, 1.0)
	if s == 2:
		m.draw_polyline(PackedVector2Array([Vector2(3, 6), Vector2(5, 9), Vector2(10, 3)]), Color8(0, 112, 0), 2.0)
	elif s == 1 and fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.5:
		m.draw_colored_polygon(PackedVector2Array([Vector2(4, 2), Vector2(9, 6), Vector2(4, 10)]), W95.NAVY)


func _process(_delta: float) -> void:
	if events == null:
		return
	var r: Dictionary = events.radio
	var p := float(r.progress)
	var step := -1
	if r.started:
		step = 0
		while step < STEPS.size() - 1 and p >= float(STEPS[step][0]):
			step += 1
	for i in _marks.size():
		(_marks[i] as Control).set_meta("s", 0 if i > step else (1 if i == step else 2))
		(_marks[i] as Control).queue_redraw()
	_bar.set_meta("v", p)
	_bar.queue_redraw()
	_go.visible = not r.started
	var lost: bool = events.link.lost()
	var rate: float = events.link.rate()
	_pic.signal_k = float(events.link.state.signal)
	_pic.lost = lost and step >= 1
	_pic.calling = step in [0, 1]
	_pic.linked = step >= 2
	_pic.flow = "hut" if step == 2 else ("booth" if step == 3 and fmod(p * 90.0, 1.0) > 0.5 else ("hut" if step == 3 else ""))
	if step != _step:
		if step == 1:
			os.play("dialup", -16.0)
		elif step == 2:
			os.play("radio_click", -10.0)
			_note("BOOTH2-PC answered.")
		_step = step
	if step < 0:
		_text.text = "NightWin has found new hardware:\n\nCB RADIO MODEM (COM2)\n\nAnother computer's in range: BOOTH2-PC."
		_left.text = "It takes a few minutes. You can leave it running."
		return
	if lost:
		_text.text = "NO CARRIER.\n\nThe lightning's knocked the signal out. Waiting for it to come back..."
	elif step == 2:
		var k := (p - float(STEPS[1][0])) / (float(STEPS[2][0]) - float(STEPS[1][0]))
		for f in FILES:
			if k < float(f[2]) or f == FILES[-1]:
				_text.text = "BOOTH2-PC answered. Copying over the radio:\n\n%s\n%d of %d KB" % [f[0], int(clampf(k / float(f[2]), 0.0, 1.0) * float(f[1])), f[1]]
				break
			k -= float(f[2])
	else:
		_text.text = STEPS[step][2]
	var secs := int((1.0 - p) * events.LINK_SECONDS / maxf(rate, 0.2))
	_left.text = "About %d:%02d left. You can leave this running.%s" % [secs / 60, secs % 60, "" if rate > 0.75 else "  (Weak signal: the rain)"]


func _note(t: String) -> void:
	_text.text = t
