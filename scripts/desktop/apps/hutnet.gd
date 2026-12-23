extends Control
## HutNet: the radio link between the two huts (co-op), on both PCs once it's set up. The signal, the
## switch for the booth's phone line, sending files to the other PC, and the log of what the old PC's
## been doing. Everything goes through night_events' `link` (radio_link.gd); this only shows and asks.

const W95 := preload("res://scripts/desktop/w95.gd")
const Dialogs := preload("res://scripts/desktop/dialogs.gd")
const LinkPicture := preload("res://scripts/desktop/link_picture.gd")

var os: Node
var win: Control
var story
var link                       ## radio_link.gd
var side := "booth"            ## which PC this is
var _pic: Control
var _meter: Control
var _sig: Label
var _share: CheckBox
var _line: Label
var _files: ItemList
var _list: Array = []          ## the files shown, as link.files_on() gives them
var _send: Button
var _bar: Control
var _status: Label
var _log: RichTextLabel
var _shown := ""               ## the log as it's drawn (so it's only redone when it changes)
var _files_shown := ""


func setup(p_os: Node, p_win: Control, _args: Dictionary) -> void:
	os = p_os
	win = p_win
	story = os.world.story if os.world != null and "story" in os.world else null
	link = story.events.link if story != null and story.events != null else null
	if link == null or not link.up():
		_label("No radio link on this computer.", Vector2(16, 16))
		return
	side = link.side_of(os)
	_build()
	link.changed.connect(_refresh)
	_refresh()


func _label(text: String, pos: Vector2, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	if bold:
		l.add_theme_font_override("font", W95.font("sansb"))
	add_child(l)
	return l


func _build() -> void:
	var w: float = win.client.size.x
	_pic = LinkPicture.new()
	_pic.position = Vector2(8, 8)
	_pic.size = Vector2(w - 16, 96)
	add_child(_pic)
	# The signal, and the phone line.
	_meter = Control.new()
	_meter.position = Vector2(12, 112)
	_meter.size = Vector2(48, 22)
	_meter.draw.connect(func(): LinkPicture.bars(_meter, Vector2.ZERO, link.rate()))
	add_child(_meter)
	_sig = _label("", Vector2(66, 118))
	if side == "booth":
		_share = CheckBox.new()
		_share.text = "Let OLD-PC use the phone line"
		_share.position = Vector2(w - 212, 112)
		_share.toggled.connect(func(on: bool):
			os.play("click2", -14.0)
			_say(link.set_share(on, _pid(), side)))
		add_child(_share)
	else:
		_line = _label("", Vector2(w - 212, 118))
	# Files.
	var other: String = link.NAMES[link.other(side)]
	_label("Send a file to %s:" % other, Vector2(10, 142), true)
	_files = ItemList.new()
	_files.position = Vector2(10, 160)
	_files.size = Vector2(196, 118)
	_files.add_theme_stylebox_override("panel", W95.pressed())   # (grey: small text on white glares on this screen)
	add_child(_files)
	_send = os.button("Send >")
	_send.position = Vector2(10, 284)
	_send.size = Vector2(66, 23)
	_send.pressed.connect(_on_send)
	add_child(_send)
	_bar = Dialogs._bar(Vector2(98, 288), Vector2(108, 14), W95.NAVY)
	add_child(_bar)
	_status = _label("", Vector2(10, 315))
	_status.size = Vector2(w - 20, 14)
	_status.clip_text = true
	# The log.
	_label("Log", Vector2(216, 142), true)
	var box := Panel.new()
	box.add_theme_stylebox_override("panel", W95.field())
	box.position = Vector2(216, 160)
	box.size = Vector2(w - 226, 147)
	add_child(box)
	var dark := ColorRect.new()
	dark.color = Color8(0, 12, 6)
	dark.position = Vector2(2, 2)
	dark.size = box.size - Vector2(4, 4)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(dark)
	_log = RichTextLabel.new()
	_log.position = Vector2(4, 3)
	_log.size = box.size - Vector2(8, 6)
	_log.scroll_following = true
	_log.bbcode_enabled = false
	_log.add_theme_font_override("normal_font", W95.font("mono"))
	_log.add_theme_font_size_override("normal_font_size", 11)
	_log.add_theme_color_override("default_color", Color8(112, 240, 128))
	box.add_child(_log)


func _pid() -> int:
	return story.local_player_id


func _say(why: String) -> void:
	if why != "":
		_status.text = why
		_refresh()


func _on_send() -> void:
	if not (link.state.send as Dictionary).is_empty():
		link.cancel_send(side, _pid())
		return
	var sel := _files.get_selected_items()
	if sel.is_empty():
		_status.text = "Pick a file first."
		return
	var f: Dictionary = _list[sel[0]]
	os.play("radio_click", -10.0)
	_say(link.send_file(side, f, _pid()))


func _process(_delta: float) -> void:
	if link == null or _pic == null:
		return
	var st: Dictionary = link.state
	var send: Dictionary = st.send
	_pic.signal_k = float(st.signal)
	_pic.lost = link.lost()
	_pic.line = bool(st.share)
	_pic.flow = link.other(send.from) if not send.is_empty() else ""
	_pic.on_line = link.online() and (link.pc("hut").net_connected or (story.hack != null and story.hack.state.connected and story.hack.state.via_hut))
	_meter.queue_redraw()
	var pct := int(round(link.rate() * 100.0))
	_sig.text = "No carrier" if link.lost() else "Signal %d%%%s" % [pct, "" if pct > 75 else (" (rain)" if pct > 45 else " (storm)")]
	_bar.set_meta("v", float(send.get("progress", 0.0)))
	_bar.queue_redraw()


func _refresh() -> void:
	if _pic == null or not is_inside_tree():
		return
	var st: Dictionary = link.state
	if _share:
		_share.set_pressed_no_signal(bool(st.share))
	if _line:
		_line.text = "Phone line: %s" % ("shared by BOOTH2-PC" if st.share else "CUT OFF by BOOTH2-PC")
	var send: Dictionary = st.send
	_send.text = "Send >" if send.is_empty() else "Cancel"
	_send.disabled = not send.is_empty() and send.from != side
	if not send.is_empty():
		_status.text = ("Sending %s to %s..." if send.from == side else "%s is on its way to %s...") % [send.file.name, link.NAMES[link.other(send.from)]]
	elif _status.text.contains("..."):
		_status.text = "Done. It's in C:\\RECEIVED on the other PC." if _status.text.begins_with("Sending") else "Done. It's in C:\\RECEIVED."
	elif _status.text == "":
		_status.text = "With somebody at each PC, they share the line and both are slower." if st.share else "OLD-PC can't get online. Files still go over the radio."
	var text := "\n".join(PackedStringArray(st.log))
	if text != _shown:
		_shown = text
		_log.text = text
	_fill()


func _fill() -> void:
	_list = link.files_on(os)
	var key := ",".join(PackedStringArray(_list.map(func(f): return f.path)))
	if key == _files_shown:
		return
	_files_shown = key
	_files.clear()
	for f in _list:
		_files.add_item(f.name, W95.icon("doc", true))


func on_closed() -> void:
	link = null
