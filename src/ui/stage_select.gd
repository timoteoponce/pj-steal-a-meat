extends Screen
## Pick a stage: NOOB (House of Sara), MEDIUM (House of Lucy), HIGH MEDIUM (Cage of Koga).
## Harder stages cost money to unlock; their animals are faster and their meat is better.

var _coins: Label


func build() -> void:
	Sfx.music("menu")
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 20
	v.offset_bottom = -20
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	v.add_child(UI.title("WHERE DO WE STEAL?", 56))
	_coins = UI.label("", 26, UI.YELLOW, 6)
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_coins)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	v.add_child(row)
	var first: Button = null
	for id in Catalog.STAGE_ORDER:
		var sd: Dictionary = Catalog.stage(id)
		var unlocked := Save.is_unlocked(id)
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(360, 480)
		row.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)
		var badge := UI.label(sd["level"], 30, sd["color"], 8)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(badge)
		var sc := Showcase.new()
		sc.custom_minimum_size = Vector2(312, 180)
		sc.cam_dist = 4.0
		sc.cam_height = 0.8
		sc.spin_speed = 1.5
		if id == "koga":
			sc.bg_top = Color("#0b1030")
			sc.bg_bottom = Color("#4a3a6a")
		elif id == "lucy":
			sc.bg_top = Color("#5a7fe0")
			sc.bg_bottom = Color("#ffcf9a")
		cv.add_child(sc)
		var cr := Critter.new()
		cr.build("koga" if id == "koga" else ("mittens" if id == "lucy" else "cat"), 0)
		if id == "lucy":
			cr.scale = Vector3.ONE * 1.2
		sc.call_deferred("add_prop", cr, Vector3(0, 0, 0))
		var n := UI.label(sd["name"], 30, Color.WHITE, 8)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(n)
		var d := UI.label(sd["blurb"], 17, Color("#cfe6ff"))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.custom_minimum_size = Vector2(312, 0)
		cv.add_child(d)
		var who := "Wolves" if sd["chaser"] == "wolf" else "Cats"
		var spd := int(round(float(sd["speed"]) / 2.2))
		var info := UI.label("%s: %d   ·   Speed %s" % [who, int(sd["count"]), "★".repeat(clampi(spd, 1, 5))], 18, Color("#ffcf9a"))
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(info)
		var best := ""
		for m in sd["special"]:
			best += ("" if best == "" else ", ") + str(Catalog.meat(m)["name"])
		var bl := UI.label("Rare: %s" % best, 16, Catalog.RARITY_COLORS[int(Catalog.meat(sd["special"][0])["rarity"])])
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(bl)
		var b: Button
		if unlocked:
			b = UI.button("PLAY!", func(): Game.play(id), 312)
		else:
			b = UI.button("UNLOCK  %s" % Catalog.money(float(sd["unlock"])), func(): _unlock(id), 312)
			if Save.coins() < float(sd["unlock"]):
				b.modulate = Color(1, 1, 1, 0.6)
		cv.add_child(b)
		if first == null:
			first = b
	var back := UI.button("BACK", on_back, 260)
	var bc := CenterContainer.new()
	bc.add_child(back)
	v.add_child(bc)
	focus_first(first)


func _process(_dt: float) -> void:
	if _coins:
		_coins.text = "You have %s" % Catalog.money(Save.coins())


func _unlock(id: String) -> void:
	if Save.unlock_stage(id):
		Sfx.play("buy")
		Game.goto("stages")
	else:
		Sfx.play("denied")


func on_back() -> void:
	Game.goto("title")
