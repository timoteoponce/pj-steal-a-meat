extends Screen
## The buttons, for keyboard and for USB pads (PS2 adapters included), plus connected pads.


func build() -> void:
	var v := UI.center_box(self, 900)
	v.add_child(UI.title("CONTROLS", 56))
	var p := PanelContainer.new()
	v.add_child(p)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 40)
	g.add_theme_constant_override("v_separation", 8)
	p.add_child(g)
	var rows := [
		["", "KEYBOARD", "PAD"],
		["Move", "WASD / Arrows", "Left stick / D-pad"],
		["Turn camera", "J / L  or right mouse drag", "Right stick"],
		["Jump", "Space", "Cross ✕"],
		["Steal (hold) / Shop", "E", "Circle ○"],
		["Bat", "F / left click", "Square ▢ or R1"],
		["Bear trap", "Q", "L1"],
		["Special move", "R", "Triangle △"],
		["Pause", "Esc", "Start"],
		["Fullscreen / FPS", "F11 / F3", ""],
	]
	for r in rows:
		for i in 3:
			var l := UI.label(r[i], 22 if r[0] != "" else 20, UI.YELLOW if r[0] == "" or i == 0 else Color.WHITE)
			g.add_child(l)
	var pads := Controls.pads()
	var names := []
	for id in pads:
		names.append(Input.get_joy_name(id))
	var pl := UI.label("Pads connected: %s" % (", ".join(names) if not names.is_empty() else "none"), 18, Color("#cfe6ff"))
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(pl)
	var b := UI.button("BACK", on_back, 300)
	var c := CenterContainer.new()
	c.add_child(b)
	v.add_child(c)
	focus_first(b)


func on_back() -> void:
	Game.goto("title")
