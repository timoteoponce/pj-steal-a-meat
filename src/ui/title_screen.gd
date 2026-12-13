extends Screen
## Main menu: the three kids on a turntable, a bouncing title and big buttons.

var _title: Label
var _t := 0.0
var _show: Showcase


func build() -> void:
	Sfx.music("menu")
	_show = Showcase.new()
	_show.cam_dist = 6.2
	_show.cam_height = 1.3
	UI.pin(_show, 0.5, 0.5, 40, -230, 560, 460)
	add_child(_show)
	var looks := []
	for id in Catalog.KID_ORDER:
		looks.append(Figure.look_for_kid(id))
	_show.call_deferred("show_figures", looks, false)
	var steak := MeatModel.build("tbone", 1.4)
	_show.call_deferred("add_prop", steak, Vector3(0, 2.9, 0))
	var v := VBoxContainer.new()
	UI.pin(v, 0.5, 0.5, -580, -300, 560, 600)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	_title = UI.title("STEAL A MEAT!", 76)
	v.add_child(_title)
	var sub := UI.label("Sneak in. Grab the meat. RUN HOME!", 24, Color("#fff4c2"), 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	v.add_child(gap)
	var play := UI.big_button("PLAY!", func():
		Game.set_solo()
		Game.goto("stages"), UI.YELLOW, 460, 92, 40)
	v.add_child(play)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(top)
	top.add_child(UI.big_button("2 PLAYERS", func(): Game.goto("players"), Color("#ff8a2b"), 224, 74, 26))
	top.add_child(UI.big_button("CHOOSE KID", func(): Game.goto("kids"), UI.BLUE, 224, 74, 26))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	row.add_child(UI.big_button("SETTINGS", func(): Game.goto("settings"), UI.GREEN, 224, 64, 22))
	row.add_child(UI.big_button("CONTROLS", func(): Game.goto("controls"), UI.GREEN, 224, 64, 22))
	v.add_child(UI.big_button("QUIT", func(): get_tree().quit(), UI.RED, 460, 56, 22))
	var info := UI.label("%s  ·  playing as %s" % [Catalog.money(Save.coins()), Catalog.kid(Save.data["kid"])["name"]], 22, Color.WHITE, 6)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	focus_first(play)


func _process(dt: float) -> void:
	_t += dt
	if _title:
		_title.pivot_offset = _title.size * 0.5
		_title.rotation = sin(_t * 2.0) * 0.03
		_title.scale = Vector2.ONE * (1.0 + sin(_t * 3.0) * 0.03)


func on_back() -> void:
	pass
