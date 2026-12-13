extends Screen
## The buttons, for keyboard and for USB pads (PS2 adapters included), the connected pads, a
## live button tester and pad remapping (generic adapters often number their buttons oddly).

var _rows := {}  # action -> Button
var _waiting := ""
var _pads: Label
var _tester: Label
var _first: Button


func build() -> void:
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 30)
	UI.pin(root, 0.5, 0.5, -610, -330, 1220, 660)
	add_child(root)
	# left: keyboard table
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 640
	root.add_child(left)
	left.add_child(UI.title("CONTROLS", 52))
	var p := PanelContainer.new()
	left.add_child(p)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 30)
	g.add_theme_constant_override("v_separation", 6)
	p.add_child(g)
	var rows := [
		["", "KEYBOARD"],
		["Move", "WASD / Arrows"],
		["Turn camera", "J / L  or right mouse drag"],
		["Jump", "Space"],
		["Steal (hold) / Shop", "E"],
		["Bat", "F / left click"],
		["Bear trap", "Q"],
		["Special move", "R"],
		["Pause", "Esc"],
		["Fullscreen / FPS", "F11 / F3"],
	]
	for r in rows:
		for i in 2:
			g.add_child(UI.label(r[i], 21, UI.YELLOW if r[0] == "" or i == 0 else Color.WHITE))
	var two := UI.label("2 PLAYERS: each player uses their own pad (or one uses the keyboard). Pads move with the left stick or D-pad and turn the camera with the right stick.", 17, Color(1, 1, 1, 0.8))
	two.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(two)
	var back := UI.button("BACK", on_back, 300)
	left.add_child(back)
	# right: pads, tester, remap
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 540
	root.add_child(right)
	var pp := PanelContainer.new()
	right.add_child(pp)
	var pv := VBoxContainer.new()
	pp.add_child(pv)
	pv.add_child(UI.label("GAMEPADS (PS2 USB)", 22, UI.YELLOW, 5))
	_pads = UI.label("", 17)
	pv.add_child(_pads)
	_tester = UI.label("Press any pad button to test it...", 17, Color("#7fd16b"))
	pv.add_child(_tester)
	right.add_child(UI.label("Pad buttons (all pads): pick one, then press the pad button", 16, Color(1, 1, 1, 0.8)))
	for a in Controls.REMAPPABLE:
		var b := UI.button("", func(): _start_remap(a), 540)
		b.custom_minimum_size.y = 44
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		right.add_child(b)
		_rows[a] = b
		if _first == null:
			_first = b
	right.add_child(UI.button("Reset pad layout", func():
		Controls.reset_pad_map()
		Sfx.play("select")
		_refresh(), 540))
	Controls.pads_changed.connect(_refresh_pads)
	_refresh()
	_refresh_pads()
	focus_first(back)


func _refresh() -> void:
	var m := Controls.pad_map()
	for a in _rows:
		var names: Array = m[a].map(func(b): return Controls.BTN_NAMES.get(b, "Button %d" % b))
		var b: Button = _rows[a]
		b.text = "%s:   %s" % [Controls.ACTION_NAMES[a], " / ".join(names)]
		if _waiting == a:
			b.text = "%s:   ...press a pad button (Esc cancels)" % Controls.ACTION_NAMES[a]


func _refresh_pads() -> void:
	if not is_instance_valid(_pads):
		return
	var pads := Controls.pads()
	if pads.is_empty():
		_pads.text = "No pads detected. Plug in your USB controllers."
		return
	var t := []
	for id in pads:
		t.append("Pad %d: %s%s" % [id + 1, Input.get_joy_name(id), "" if Input.is_joy_known(id) else "  (unknown: remap below)"])
	_pads.text = "\n".join(t)


func _start_remap(a: String) -> void:
	_waiting = a
	_refresh()


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed:
		_tester.text = "Pad %d pressed: %s (button %d)" % [e.device + 1, Controls.BTN_NAMES.get(e.button_index, "?"), e.button_index]
		if _waiting != "":
			Controls.set_pad_button(_waiting, e.button_index)
			Sfx.play("buy")
			var a := _waiting
			_waiting = ""
			_refresh()
			get_viewport().set_input_as_handled()
			(_rows[a] as Button).call_deferred("grab_focus")
	elif e is InputEventJoypadMotion and absf(e.axis_value) > 0.6:
		_tester.text = "Pad %d axis %d: %.2f" % [e.device + 1, e.axis, e.axis_value]
	elif e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE and _waiting != "":
		_waiting = ""
		_refresh()
		get_viewport().set_input_as_handled()


func on_back() -> void:
	if _waiting != "":
		return
	Game.goto("title")
