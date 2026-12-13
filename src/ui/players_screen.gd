extends Screen
## 2-player lobby: each player presses ✕ / Start on their own pad (or Space / Enter on the
## keyboard) to join, picks a kid with left/right, and presses ✕ again when ready. When both are
## ready they play split-screen, each with a pen and money of their own (Save.prof(slot)).
## Input is read raw per device here (not through ui_* actions) so the two pads never mix.

const KIDS := ["ulises", "charlie", "silvan"]

var _slots: Array = []  # [{device, kid, ready, panel, show, name, status, hint}]
var _axis_held := {}  # device -> -1/0/1, so a held stick steps once
var _t := 0.0
var _starting := false
var _pads_label: Label


func build() -> void:
	Sfx.music("menu")
	var title := UI.title("2 PLAYERS", 64)
	UI.pin(title, 0.5, 0, -400, 18, 800, 80)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var sub := UI.label("Each of you gets your own pen and your own money. Who gets richer?", 22, Color("#fff4c2"), 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.pin(sub, 0.5, 0, -400, 96, 800, 34)
	add_child(sub)
	var start_kids := [str(Save.data["kid"]), str(Save.data["kid2"])]
	for i in 2:
		var p := PanelContainer.new()
		UI.pin(p, 0.5, 0.5, -600 + i * 620, -210, 580, 440)
		add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		p.add_child(v)
		var head := UI.label("PLAYER %d" % (i + 1), 36, Stage.PLAYER_COLORS[i], 8)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(head)
		var status := UI.label("", 18, Color(1, 1, 1, 0.8))
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(status)
		var show := Showcase.new()
		show.custom_minimum_size = Vector2(540, 230)
		show.cam_dist = 3.6
		show.cam_height = 1.2
		v.add_child(show)
		var nm := UI.label("", 34, Color.WHITE, 8)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nm)
		var hint := UI.label("", 20, Color("#ffd23d"), 6)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(hint)
		var kid: String = start_kids[i] if start_kids[i] in KIDS else KIDS[i]
		_slots.append({"device": "", "kid": kid, "ready": false, "panel": p, "show": show, "name": nm, "status": status, "hint": hint})
	_pads_label = UI.label("", 18, Color(1, 1, 1, 0.75), 4)
	_pads_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.pin(_pads_label, 0.5, 1, -600, -86, 1200, 70)
	add_child(_pads_label)
	Controls.pads_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_pads_label):
		return
	var pads := Controls.pads()
	var names := []
	for id in pads:
		names.append("Pad %d: %s" % [id + 1, Input.get_joy_name(id)])
	_pads_label.text = ("Connected: " + "   ·   ".join(names) if not names.is_empty() else "No pads found: plug in the USB controllers (the keyboard can be one player).") \
		+ "\n✕ / Space: join and ready   ·   ◀ ▶: change kid   ·   ○ / Esc: back"
	for i in 2:
		var s: Dictionary = _slots[i]
		var joined := str(s["device"]) != ""
		var k: Dictionary = Catalog.kid(str(s["kid"]))
		(s["status"] as Label).text = Controls.device_label(str(s["device"])) if joined else ""
		(s["name"] as Label).text = ("◀  %s  ▶" % str(k["name"]).to_upper()) if joined and not s["ready"] else str(k["name"]).to_upper() if joined else ""
		var hint: Label = s["hint"]
		if not joined:
			hint.text = "Press ✕ on your pad\n(or Space on the keyboard) to join!"
		elif s["ready"]:
			hint.text = "READY!  Waiting for Player %d..." % (2 - i)
		else:
			hint.text = "%s  ·  press ✕ when ready" % k["special"]
		hint.add_theme_color_override("font_color", Color("#7dff8a") if s["ready"] else Color("#ffd23d"))
		var panel: PanelContainer = s["panel"]
		panel.modulate = Color.WHITE if joined else Color(1, 1, 1, 0.7)
		var show: Showcase = s["show"]
		show.visible = joined


func _show_kid(i: int) -> void:
	var s: Dictionary = _slots[i]
	(s["show"] as Showcase).show_figures([Figure.look_for_kid(str(s["kid"]))])


func _slot_of(device: String) -> int:
	for i in 2:
		if _slots[i]["device"] == device:
			return i
	return -1


## Which device an event came from, in Controls' device names.
func _device(e: InputEvent) -> String:
	if e is InputEventKey:
		return "kb"
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		return "pad%d" % e.device
	return ""


func _input(e: InputEvent) -> void:
	if _starting:
		return
	var dev := _device(e)
	if dev == "":
		return
	var cmd := _command(e, dev)
	if cmd == "":
		return
	get_viewport().set_input_as_handled()
	var i := _slot_of(dev)
	match cmd:
		"accept":
			if i < 0:
				_join(dev)
			elif not _slots[i]["ready"]:
				_slots[i]["ready"] = true
				Sfx.play("select")
				_try_start()
		"back":
			if i < 0:
				# a device that hasn't joined backs out only when nobody has joined yet
				if _slots[0]["device"] == "" and _slots[1]["device"] == "":
					Sfx.play("back")
					Game.goto("title")
				return
			Sfx.play("back")
			if _slots[i]["ready"]:
				_slots[i]["ready"] = false
			else:
				_slots[i]["device"] = ""
				if _slots[0]["device"] == "" and _slots[1]["device"] == "":
					Game.goto("title")
					return
		"left", "right":
			if i < 0 or _slots[i]["ready"]:
				return
			var k := KIDS.find(str(_slots[i]["kid"]))
			k = wrapi(k + (1 if cmd == "right" else -1), 0, KIDS.size())
			_slots[i]["kid"] = KIDS[k]
			Sfx.play("click")
			_show_kid(i)
	_refresh()


func _command(e: InputEvent, dev: String) -> String:
	if e is InputEventKey:
		if not e.pressed or e.echo:
			return ""
		match e.physical_keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E:
				return "accept"
			KEY_ESCAPE, KEY_BACKSPACE:
				return "back"
			KEY_A, KEY_LEFT:
				return "left"
			KEY_D, KEY_RIGHT:
				return "right"
		return ""
	if e is InputEventJoypadButton:
		if not e.pressed:
			return ""
		match e.button_index:
			JOY_BUTTON_A, JOY_BUTTON_START:
				return "accept"
			JOY_BUTTON_B, JOY_BUTTON_BACK:
				return "back"
			JOY_BUTTON_DPAD_LEFT:
				return "left"
			JOY_BUTTON_DPAD_RIGHT:
				return "right"
		return ""
	if e is InputEventJoypadMotion and e.axis == JOY_AXIS_LEFT_X:
		var dir := 0
		if e.axis_value > 0.6:
			dir = 1
		elif e.axis_value < -0.6:
			dir = -1
		var was: int = _axis_held.get(dev, 0)
		_axis_held[dev] = dir if absf(e.axis_value) > 0.3 else 0
		if dir != 0 and was == 0:
			return "right" if dir > 0 else "left"
	return ""


func _join(dev: String) -> void:
	for i in 2:
		if _slots[i]["device"] == "":
			_slots[i]["device"] = dev
			_slots[i]["ready"] = false
			Sfx.play("hup")
			_show_kid(i)
			var panel: PanelContainer = _slots[i]["panel"]
			panel.pivot_offset = panel.size * 0.5
			panel.scale = Vector2.ONE * 1.06
			create_tween().tween_property(panel, "scale", Vector2.ONE, 0.2)
			return


func _try_start() -> void:
	for s in _slots:
		if s["device"] == "" or not s["ready"]:
			return
	_starting = true
	Save.data["kid"] = str(_slots[0]["kid"])
	Save.data["kid2"] = str(_slots[1]["kid"])
	Save.save_game()
	Game.set_duo(str(_slots[0]["device"]), str(_slots[1]["device"]))
	Sfx.play("buy")
	get_tree().create_timer(0.35).timeout.connect(func(): Game.goto("stages"))


func _process(dt: float) -> void:
	_t += dt
	for i in 2:
		var s: Dictionary = _slots[i]
		if s["device"] == "" and is_instance_valid(s["hint"]):
			(s["hint"] as Label).modulate.a = 0.6 + 0.4 * sin(_t * 5.0)
		elif is_instance_valid(s["hint"]):
			(s["hint"] as Label).modulate.a = 1.0


func on_back() -> void:
	pass  # handled per device in _input
