extends Screen
## Volumes, fullscreen, camera speed, coach tips and a progress reset (asks twice).

var _reset_armed := false


func build() -> void:
	var v := UI.center_box(self, 620)
	v.add_child(UI.title("SETTINGS", 56))
	var first := _slider(v, "Music", "music")
	_slider(v, "Sound effects", "sfx")
	_slider(v, "Camera speed", "cam_sens", 0.3, 2.0)
	v.add_child(_toggle("Fullscreen (F11)", "fullscreen"))
	v.add_child(_toggle("Help tips", "tips"))
	v.add_child(_toggle("Stop-motion movie look", "stop_motion"))
	var reset := UI.button("RESET PROGRESS", Callable(), 600)
	reset.pressed.connect(func():
		if not _reset_armed:
			_reset_armed = true
			reset.text = "SURE? PRESS AGAIN TO ERASE EVERYTHING"
			Sfx.play("denied")
			return
		var settings: Dictionary = Save.data["settings"]
		Save.data = Save.defaults()
		Save.data["settings"] = settings
		Save.save_game()
		Sfx.play("back")
		reset.text = "PROGRESS RESET")
	v.add_child(reset)
	v.add_child(UI.button("BACK", on_back, 600))
	focus_first(first)


func _slider(v: VBoxContainer, label: String, key: String, lo := 0.0, hi := 1.0) -> HSlider:
	var h := HBoxContainer.new()
	var l := UI.label(label, 22)
	l.custom_minimum_size.x = 240
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = float(Save.setting(key, 0.8))
	s.custom_minimum_size = Vector2(340, 36)
	s.focus_mode = Control.FOCUS_ALL
	s.value_changed.connect(func(val):
		Save.set_setting(key, val)
		Sfx.play("click"))
	h.add_child(s)
	v.add_child(h)
	return s


func _toggle(label: String, key: String) -> Button:
	var b := UI.button("", Callable(), 600)
	var refresh := func(): b.text = "%s:  %s" % [label, "ON" if Save.setting(key, false) else "OFF"]
	refresh.call()
	b.pressed.connect(func():
		Save.set_setting(key, not Save.setting(key, false))
		Sfx.play("select")
		refresh.call())
	return b


func on_back() -> void:
	Game.goto("title")
