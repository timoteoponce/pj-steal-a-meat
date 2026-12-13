extends Screen
## Pick your kid: a live 3D card for each, with stats shown as bricks and their special move.


func build() -> void:
	Sfx.music("menu")
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 20
	v.offset_bottom = -20
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	v.add_child(UI.title("CHOOSE YOUR KID", 48))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	v.add_child(row)
	var first: Button = null
	for id in Catalog.KID_ORDER:
		var k: Dictionary = Catalog.kid(id)
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(360, 500)
		row.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)
		var sc := Showcase.new()
		sc.custom_minimum_size = Vector2(312, 200)
		sc.cam_dist = 2.6 + float(k["height"]) * 1.1
		sc.cam_height = 0.6 + float(k["height"]) * 0.7
		cv.add_child(sc)
		sc.call_deferred("show_figures", [Figure.look_for_kid(id)], false)
		var n := UI.label(k["name"], 36, UI.YELLOW, 8)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(n)
		var tag := UI.label(k["tag"], 19, Color("#cfe6ff"))
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(tag)
		cv.add_child(_stat("Speed", 2 + int(float(k["speed"]) * 1.4)))
		cv.add_child(_stat("Jump", int(float(k["jump"]) * 4.0)))
		cv.add_child(_stat("Strength", int(float(k["bat"]) * 3.0)))
		var sp := UI.label("Special: %s" % k["special"], 20, Color("#ff9f6a"))
		sp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(sp)
		var d := UI.label(k["desc"], 16, Color.WHITE)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.custom_minimum_size = Vector2(312, 0)
		cv.add_child(d)
		var chosen: bool = str(Save.data["kid"]) == id
		var b := UI.button("PLAYING" if chosen else "PICK %s" % k["name"].to_upper(), func(): _pick(id), 312)
		cv.add_child(b)
		if chosen or first == null:
			first = b
	var back := UI.button("BACK", on_back, 260)
	var bc := CenterContainer.new()
	bc.add_child(back)
	v.add_child(bc)
	focus_first(first)


func _stat(nm: String, n: int) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	var l := UI.label(nm, 18, Color.WHITE)
	l.custom_minimum_size.x = 100
	h.add_child(l)
	for i in 6:
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(28, 16)
		r.color = UI.YELLOW if i < clampi(n, 1, 6) else Color(1, 1, 1, 0.12)
		h.add_child(r)
	return h


func _pick(id: String) -> void:
	Save.data["kid"] = id
	Save.save_game()
	Game.set_solo()
	Game.goto("stages")


func on_back() -> void:
	Game.goto("title")
