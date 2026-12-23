extends Control
## The little window that's up while a file's going to somebody in the back room (scripts/story/back_room.gd): bits
## of paper flying down the phone line, how far it's got, and how long's left. Shutting it doesn't stop the file.

const W95 := preload("res://scripts/desktop/w95.gd")
const Dialogs := preload("res://scripts/desktop/dialogs.gd")
const Records := preload("res://scripts/story/records.gd")

var os: Node
var win: Control
var br
var side := "booth"
var _pic: Control
var _what: Label
var _left: Label
var _bar: Control
var _stop: Button
var _t := 0.0
var _seen := false            ## it's been going (a co-op guest hears about it a moment later)
var _gone := 0.0              ## seconds since it finished
var _said := ""


func setup(p_os: Node, p_win: Control, _args: Dictionary) -> void:
	os = p_os
	win = p_win
	var story = os.world.story if os.world != null and "story" in os.world else null
	br = story.get("back_room") if story != null else null
	if br == null:
		return
	side = "hut" if story.events != null and story.events.hut_pc != null and os == story.events.hut_pc.desktop else "booth"
	win.position = Vector2(os.W - win.size.x - 26, os.H - os.TASKBAR_H - win.size.y - 14)   # (out of the way)
	_pic = Control.new()
	_pic.position = Vector2(12, 8)
	_pic.size = Vector2(276, 40)
	_pic.draw.connect(_draw_pic)
	add_child(_pic)
	_what = _label(Vector2(12, 54), 276)
	_bar = Dialogs._bar(Vector2(12, 74), Vector2(276, 15), W95.NAVY)
	add_child(_bar)
	_left = _label(Vector2(12, 96), 190)
	_stop = os.button("Stop")
	_stop.position = Vector2(222, 96)
	_stop.size = Vector2(66, 23)
	_stop.pressed.connect(_on_stop)
	add_child(_stop)
	_process(0.0)


func _label(pos: Vector2, w: float) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = Vector2(w, 16)
	l.clip_text = true
	add_child(l)
	return l


func _on_stop() -> void:
	var u: Dictionary = br.state.uploads[side]
	if u.is_empty():
		os.close_window(win)
		return
	os.play("click2", -14.0)
	br.act("stop", [u.job], br.story.local_player_id, side)


func _process(delta: float) -> void:
	if br == null or _stop == null:
		return
	_t += delta
	var u: Dictionary = br.state.uploads[side]
	if u.is_empty():
		_gone += delta
		if _seen and _said == "":
			_said = "Finished." if float(_bar.get_meta("v")) > 0.9 else "Stopped."
			_left.text = _said
			_stop.text = "Close"
			_bar.set_meta("v", 1.0 if _said == "Finished." else 0.0)
			_bar.queue_redraw()
			_pic.queue_redraw()
			win.set_title(_said)
		if _gone > (5.0 if _seen else 4.0):
			os.close_window(win, true)
		return
	_gone = 0.0
	_seen = true
	_said = ""
	var j: Dictionary = br.job(u.job)
	_what.text = "%s   to   %s" % [Records.file_name(u.rec), j.get("from", "")]
	_left.text = u.why if u.why != "" else Records.how_long(float(u.left)) + " left"
	_stop.text = "Stop"
	_bar.set_meta("v", float(u.p))
	_bar.queue_redraw()
	_pic.queue_redraw()
	win.set_title("%d%% of %s sent" % [int(float(u.p) * 100.0), Records.file_name(u.rec)])


func _draw_pic() -> void:
	var u: Dictionary = br.state.uploads[side]
	_pic.draw_texture(W95.icon("computer"), Vector2(6, 4))
	_pic.draw_texture(W95.icon("globe"), Vector2(_pic.size.x - 38, 4))
	var moving: bool = not u.is_empty() and u.why == ""
	for i in 3:
		if not moving:
			break
		var k := fposmod(_t * 0.4 + i / 3.0, 1.0)
		var p := Vector2(lerpf(40.0, _pic.size.x - 54.0, k), 14.0 - sin(k * PI) * 12.0).floor()
		_pic.draw_rect(Rect2(p, Vector2(12, 15)), Color.WHITE)
		_pic.draw_rect(Rect2(p, Vector2(12, 15)), Color.BLACK, false, 1.0)
		for l in 4:
			_pic.draw_rect(Rect2(p + Vector2(3, 3 + l * 3), Vector2(6, 1)), Color8(96, 96, 96))


func on_closed() -> void:
	br = null
