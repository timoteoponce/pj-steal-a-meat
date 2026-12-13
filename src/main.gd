extends Node
## Root node: owns the current screen. CLI flags (after `--`) for testing:
##   --play STAGE        jump straight into a stage (sara | lucy | koga)
##   --demo STAGE        a bot plays the stage (implies --autoplay); quits after --seconds (default 90)
##   --autoplay          a bot drives the player
##   --seconds N         quit after N seconds of play and print a summary line
##   --kid ID            play as ulises | charlie | silvan
##   --coins N           start with N coins (test save only)
##   --screen NAME       open a menu screen directly
##   --fps               show the FPS counter
##   --shot FILE         save a screenshot to FILE after --shot-at seconds (default 6), then quit

var _fps_label: Label


func _ready() -> void:
	Game.main = self
	get_window().title = "Steal a Meat"
	get_window().min_size = Vector2i(960, 540)
	var args := OS.get_cmdline_user_args()
	var fps := CanvasLayer.new()
	fps.layer = 100
	add_child(fps)
	_fps_label = Label.new()
	_fps_label.position = Vector2(8, 4)
	_fps_label.add_theme_font_size_override("font_size", 14)
	_fps_label.visible = "--fps" in args
	fps.add_child(_fps_label)
	if "--kid" in args:
		Save.data["kid"] = _arg(args, "--kid", "ulises")
	if "--coins" in args:
		Save.data["coins"] = float(_arg(args, "--coins", "0"))
	if "--shot" in args:
		_shot(_arg(args, "--shot", "user://shot.png"), float(_arg(args, "--shot-at", "6")))
	if "--pad-test" in args:
		_pad_test()
		return
	if "--demo" in args:
		if Game.test_seconds <= 0.0:
			Game.test_seconds = 90.0
		Game.play(_arg(args, "--demo", "sara"))
	elif "--play" in args:
		Game.play(_arg(args, "--play", "sara"))
	elif "--screen" in args:
		Game.goto(_arg(args, "--screen", "title"))
	else:
		Game.goto("title")


func _arg(args: PackedStringArray, flag: String, def: String) -> String:
	var i := args.find(flag)
	if i >= 0 and i + 1 < args.size() and not args[i + 1].begins_with("--"):
		return args[i + 1]
	return def


func _shot(path: String, delay: float) -> void:
	await get_tree().create_timer(delay, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("SHOT saved %s" % path)
	get_tree().quit()


## Smoke test: drives the menus with simulated gamepad buttons (Cross = enter, Circle = back).
func _pad_test() -> void:
	Game.goto("title")
	var steps := [
		[JOY_BUTTON_A, "stage_select.gd"],   # PLAY! -> pick a stage
		[JOY_BUTTON_B, "title_screen.gd"],
		[JOY_BUTTON_DPAD_DOWN, "title_screen.gd"],
		[JOY_BUTTON_A, "kid_select.gd"],     # CHOOSE YOUR KID
		[JOY_BUTTON_B, "title_screen.gd"],
	]
	for st in steps:
		await get_tree().create_timer(0.6).timeout
		for pressed in [true, false]:
			var e := InputEventJoypadButton.new()
			e.device = 0
			e.button_index = st[0]
			e.pressed = pressed
			Input.parse_input_event(e)
			await get_tree().process_frame
		await get_tree().create_timer(0.4).timeout
		var cur: String = Game.current.get_script().resource_path.get_file()
		if cur != st[1]:
			print("PAD TEST FAILED: after button %d expected %s, got %s" % [st[0], st[1], cur])
			get_tree().quit(1)
			return
	print("PAD TEST OK")
	get_tree().quit()


func _process(_dt: float) -> void:
	if _fps_label.visible:
		_fps_label.text = "%d fps  draws %d" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_F11:
			Save.set_setting("fullscreen", not Save.setting("fullscreen", false))
		elif e.physical_keycode == KEY_F3:
			_fps_label.visible = not _fps_label.visible
