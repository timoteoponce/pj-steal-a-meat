class_name Hud
extends CanvasLayer
## In-game overlay: money, pen, abilities with cooldowns, the hold-to-steal prompt, the RUN HOME
## arrow, a red edge glow while chased, banners, coach tips, plus the shop and pause panels.

var stage: Stage
var actor: Actor  # the kid this HUD follows
var slot := 0
var split := 1  # how many players share the screen
var _area: Control  # this player's part of the screen
var _root: Control  # scaled down to fit the area in split-screen
var _coins: Label
var _income: Label
var _bank: Label
var _stage_pill: Label
var _pen: Label
var _prompt: PanelContainer
var _prompt_label: Label
var _prompt_bar: ProgressBar
var _banner: Label
var _banner_t := 0.0
var _banner_dur := 1.0
var _tip_box: PanelContainer
var _tip_label: Label
var _tip_t := 0.0
var _overlay: Overlay
var _abilities: Array = []  # [{action, label, panel, shade}]
var _run_home: Label
var _power: Label
var shop: PanelContainer
var pause_panel: PanelContainer
var _shop_buttons := {}
var _coin_scale := 1.0
var _t := 0.0
var danger := 0.0
var flash := 0.0


func setup(st: Stage, a: Actor, s := 0, n := 1) -> void:
	stage = st
	actor = a
	slot = s
	split = n


func cam() -> Camera3D:
	return stage.cams[slot] if slot < stage.cams.size() else null


func _ready() -> void:
	layer = 10
	_area = Control.new()
	_area.anchor_left = float(slot) / split
	_area.anchor_right = float(slot + 1) / split
	_area.anchor_bottom = 1.0
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_area)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UI.theme()
	_area.add_child(root)
	_root = root
	_fit_root()
	_area.resized.connect(_fit_root)
	_overlay = Overlay.new()
	_overlay.hud = self
	root.add_child(_overlay)
	# money (top-left)
	var money := PanelContainer.new()
	UI.pin(money, 0, 0, 16, 14, 300, 110)
	root.add_child(money)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 0)
	money.add_child(mv)
	_coins = UI.label("$0", 44, Color("#ffd23d"), 10)
	mv.add_child(_coins)
	_income = UI.label("", 20, Color("#7dff8a"))
	mv.add_child(_income)
	_bank = UI.label("", 17, Color("#cfe6ff"))
	mv.add_child(_bank)
	# stage pill (top-center)
	_stage_pill = UI.label("", 24, Color.WHITE, 8)
	_stage_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.pin(_stage_pill, 0.5, 0, -300, 12, 600, 40)
	root.add_child(_stage_pill)
	_run_home = UI.label("RUN HOME!", 44, Color("#ffd23d"), 12)
	_run_home.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.pin(_run_home, 0.5, 0, -300, 52, 600, 60)
	_run_home.visible = false
	root.add_child(_run_home)
	_power = UI.label("", 30, Color.WHITE, 10)
	_power.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.pin(_power, 0.5, 0, -300, 110, 600, 44)
	_power.visible = false
	root.add_child(_power)
	_pen = UI.label("", 20, Color.WHITE, 6)
	_pen.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.pin(_pen, 1, 0, -320, 16, 300, 60)
	root.add_child(_pen)
	# banner
	_banner = UI.label("", 34, Color.WHITE, 12)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.pin(_banner, 0.5, 0.36, -480, -40, 960, 120)  # below the tip box (top-right)
	_banner.visible = false
	root.add_child(_banner)
	# steal prompt (bottom-center)
	_prompt = PanelContainer.new()
	UI.pin(_prompt, 0.5, 1, -260, -190, 520, 90)
	root.add_child(_prompt)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	_prompt.add_child(pv)
	_prompt_label = UI.label("", 26, Color.WHITE)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(_prompt_label)
	_prompt_bar = ProgressBar.new()
	_prompt_bar.show_percentage = false
	_prompt_bar.custom_minimum_size = Vector2(0, 14)
	_prompt_bar.max_value = 1.0
	pv.add_child(_prompt_bar)
	_prompt.visible = false
	# abilities (bottom-left)
	var ab := HBoxContainer.new()
	UI.pin(ab, 0, 1, 16, -112, 520, 96)
	root.add_child(ab)
	var special_name := str(Catalog.kid(actor.kid_id)["special"])
	for a in [["bat", "BAT"], ["trap", "TRAP"], ["special", special_name], ["jump", "JUMP"]]:
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(118, 88)
		ab.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		p.add_child(v)
		var k := UI.label("", 26, Color("#ffd23d"), 6)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(k)
		var n := UI.label(a[1], 15, Color.WHITE)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
		var shade := ColorRect.new()
		shade.color = Color(0, 0, 0, 0.55)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		p.add_child(shade)
		_abilities.append({"action": a[0], "key": k, "name": n, "shade": shade, "panel": p})
	# coach tip (bottom-right)
	_tip_box = PanelContainer.new()
	UI.pin(_tip_box, 1, 0, -470, 96, 450, 130)
	root.add_child(_tip_box)
	_tip_label = UI.label("", 21, Color.WHITE)
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_box.add_child(_tip_label)
	_tip_box.visible = false
	_build_shop(root)
	_build_pause(root)
	if split > 1:
		var who := UI.label("P%d  %s" % [slot + 1, actor.display_name.substr(3).to_upper()], 26, Stage.PLAYER_COLORS[slot], 8)
		UI.pin(who, 0, 0, 20, 134, 400, 40)
		root.add_child(who)


## In split-screen the HUD is laid out for a full screen and scaled down into its half.
func _fit_root() -> void:
	var sc := 1.0 if split == 1 else 0.62
	_root.scale = Vector2.ONE * sc
	_root.position = Vector2.ZERO
	_root.size = _area.size / sc


# ------------------------------------------------------------------ frame update

func _process(dt: float) -> void:
	_t += dt
	var p := actor
	_coin_scale = lerpf(_coin_scale, 1.0, dt * 8.0)
	_coins.text = Catalog.money(Save.coins(slot))
	_coins.pivot_offset = Vector2(0, _coins.size.y * 0.5)
	_coins.scale = Vector2.ONE * _coin_scale
	var ips := Save.income_per_sec(slot)
	_income.text = "+%s/s from %d buddies" % [Catalog.money(ips), _buddy_count()] if ips > 0.0 else "Steal meat to get buddies!"
	var bank := float(Save.prof(slot)["bank"])
	_bank.text = "Waiting at your pen: %s" % Catalog.money(bank) if bank >= 1.0 else ""
	var sd := stage.stage_def()
	_stage_pill.text = "%s  ·  %s" % [sd["name"].to_upper(), sd["level"]]
	_stage_pill.add_theme_color_override("font_color", sd["color"])
	_pen.text = "Pen %d/%d\nSpeed Lv %d" % [Save.prof(slot)["pen"].size(), Save.slots(slot), Save.level("speed", slot)]
	if p:
		_run_home.visible = p.carrying != null
		if _run_home.visible:
			_run_home.text = "RUN HOME!  %s" % p.carrying.describe()
			_run_home.modulate.a = 0.75 + 0.25 * sin(_t * 8.0)
		_power.visible = p.power != ""
		if _power.visible:
			var pd: Dictionary = Catalog.POWERS[p.power]
			_power.text = "%s  %ds" % [pd["name"], ceili(p.power_t)]
			_power.add_theme_color_override("font_color", pd["color"])
			_power.modulate.a = 1.0 if p.power_t > 2.0 else 0.4 + 0.6 * absf(sin(_t * 10.0))
		for a in _abilities:
			var act: String = a["action"]
			a["key"].text = Controls.hint(act, slot)
			if act == "bat":
				a["name"].text = ["BAT", "BIG BAT", "BIGGER BAT", "MEGA BAT"][p.bat_combo]
				a["name"].add_theme_color_override("font_color", Color("#ffd23d") if p.bat_combo > 0 else Color.WHITE)
			var cd := 0.0
			var full := 1.0
			match act:
				"bat":
					cd = p.bat_cd
					full = Actor.BAT_CD
				"special":
					cd = p.special_cd
					full = float(Catalog.kid(p.kid_id)["special_cd"])
				"trap":
					a["name"].text = "TRAP x%d" % p.traps()
					cd = 1.0 if p.traps() <= 0 else 0.0
			var shade: ColorRect = a["shade"]
			shade.visible = cd > 0.0
			if cd > 0.0 and act != "trap":
				shade.anchor_top = 1.0 - clampf(cd / full, 0.0, 1.0)
				shade.offset_top = 0
	if _banner_t > 0.0:
		_banner_t -= dt
		_banner.visible = true
		_banner.modulate.a = clampf(_banner_t * 3.0, 0.0, 1.0)
		_banner.scale = Vector2.ONE * (1.0 + maxf(0.0, _banner_t - (_banner_dur - 0.2)) * 1.5)
		_banner.pivot_offset = _banner.size * 0.5
	else:
		_banner.visible = false
	if _tip_t > 0.0:
		_tip_t -= dt
		_tip_box.visible = true
		_tip_box.modulate.a = clampf(_tip_t * 3.0, 0.0, 1.0)
	else:
		_tip_box.visible = false
	flash = maxf(flash - dt * 2.0, 0.0)
	_overlay.queue_redraw()


func _buddy_count() -> int:
	var n := 0
	for e in Save.prof(slot)["pen"]:
		if float(e["cook"]) <= 0.0:
			n += 1
	return n


func bump_coins() -> void:
	_coin_scale = 1.35


func message(text: String, col := Color.WHITE, dur := 2.0) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", col)
	_banner_t = dur
	_banner_dur = dur


## Whether a coach tip may show now (Stage.tip shows it on every HUD and counts it once).
func can_tip(id: String, max_times := 1) -> bool:
	return Save.setting("tips", true) and Save.tip_count(id) < max_times and _tip_t <= 1.0


func show_tip(text: String, dur := 5.0) -> void:
	for a in ["steal", "bat", "trap", "special", "jump"]:
		text = text.replace("[%s]" % a, "[%s]" % Controls.hint(a, slot))
	_tip_label.text = text
	_tip_t = dur


func prompt(text: String, progress: float) -> void:
	if text == "":
		_prompt.visible = false
		return
	_prompt.visible = true
	_prompt_label.text = text
	_prompt_bar.value = progress
	_prompt_bar.visible = progress > 0.0


func caught_flash() -> void:
	flash = 1.0


# ------------------------------------------------------------------ shop

func _build_shop(root: Control) -> void:
	shop = PanelContainer.new()
	UI.pin(shop, 0.5, 0.5, -330, -280, 660, 560)
	shop.visible = false
	root.add_child(shop)
	var v := VBoxContainer.new()
	shop.add_child(v)
	v.add_child(UI.title("SHOP", 52))
	var sub := UI.label("Spend your money to get faster and stronger!", 20, Color("#cfe6ff"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	for id in ["speed", "jump", "slots", "traps"]:
		var b := UI.button("", func(): _buy(id), 600)
		b.custom_minimum_size.y = 70
		b.add_theme_font_size_override("font_size", 22)
		v.add_child(b)
		_shop_buttons[id] = b
	var close := UI.button("CLOSE", close_shop, 600)
	v.add_child(close)
	_shop_buttons["close"] = close


func _refresh_shop() -> void:
	for id in ["speed", "jump", "slots", "traps"]:
		var u: Dictionary = Catalog.UPGRADES[id]
		var b: Button = _shop_buttons[id]
		var lvl := Save.level(id, slot) if id != "traps" else 0
		if id != "traps" and lvl >= int(u["max"]):
			b.text = "%s  —  MAXED!" % u["name"]
			continue
		var cost := Catalog.upgrade_cost(id, lvl)
		var have := "" if id == "traps" else "  (Lv %d → %d)" % [lvl, lvl + 1]
		if id == "traps":
			have = "  (you have %d)" % int(Save.prof(slot)["traps"])
		b.text = "%s%s   %s" % [u["name"], have, Catalog.money(cost)]
		b.modulate = Color.WHITE if Save.coins(slot) >= cost else Color(1, 1, 1, 0.55)


func _buy(id: String) -> void:
	if Save.buy_upgrade(id, slot):
		Sfx.play("buy")
		bump_coins()
		if id == "slots":
			actor.pen.call("_refresh_slots")
	else:
		Sfx.play("denied")
	_refresh_shop()


func open_shop() -> void:
	if shop.visible:
		return
	shop.visible = true
	_refresh_shop()
	_shop_buttons["speed"].grab_focus()
	actor.input_locked = true


func close_shop() -> void:
	shop.visible = false
	actor.input_locked = false


# ------------------------------------------------------------------ pause

func _build_pause(root: Control) -> void:
	pause_panel = PanelContainer.new()
	UI.pin(pause_panel, 0.5, 0.5, -230, -220, 460, 440)
	pause_panel.visible = false
	pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(pause_panel)
	var v := VBoxContainer.new()
	pause_panel.add_child(v)
	v.add_child(UI.title("PAUSED", 52))
	var resume := UI.button("RESUME", toggle_pause, 400)
	v.add_child(resume)
	v.add_child(UI.button("CHANGE STAGE", func():
		Save.save_game()
		Game.goto("stages"), 400))
	v.add_child(UI.button("CHOOSE KIDS" if Game.players > 1 else "CHOOSE KID", func():
		Save.save_game()
		Game.goto("players" if Game.players > 1 else "kids"), 400))
	v.add_child(UI.button("MAIN MENU", func():
		Save.save_game()
		Game.goto("title"), 400))
	pause_panel.set_meta("first", resume)


## Pauses everyone; the menu opens on the side of whoever paused.
func toggle_pause() -> void:
	var p := not get_tree().paused
	get_tree().paused = p
	for h in stage.huds:
		(h as Hud).pause_panel.visible = false
	pause_panel.visible = p
	if p:
		Sfx.play("select")
		pause_panel.get_meta("first").grab_focus()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed(Controls.act(slot, "pause")):
		get_viewport().set_input_as_handled()
		if shop.visible:
			close_shop()
		else:
			toggle_pause()
	elif e.is_action_pressed("ui_cancel") and (shop.visible or pause_panel.visible):
		get_viewport().set_input_as_handled()
		Sfx.play("back")
		if shop.visible:
			close_shop()
		else:
			toggle_pause()


## Draws the off-screen arrow home, the chase glow and the caught flash.
class Overlay:
	extends Control
	var hud: Hud

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := get_rect()
		# red edges while an animal chases you
		if hud.danger > 0.01:
			var a := hud.danger * (0.35 + 0.15 * sin(hud._t * 10.0))
			for i in 10:
				var w := 6.0 + i * 6.0
				var c := Color(1, 0.1, 0.1, a * (1.0 - i / 10.0) * 0.25)
				draw_rect(Rect2(0, 0, r.size.x, w), c)
				draw_rect(Rect2(0, r.size.y - w, r.size.x, w), c)
				draw_rect(Rect2(0, 0, w, r.size.y), c)
				draw_rect(Rect2(r.size.x - w, 0, w, r.size.y), c)
		if hud.flash > 0.0:
			draw_rect(r, Color(1, 1, 1, hud.flash * 0.35))
		var st := hud.stage
		if hud.actor == null or hud.cam() == null:
			return
		# arrow to the pen while carrying meat, or to a thief in the pen
		if hud.actor.carrying:
			_arrow(hud.actor.pen.center() + Vector3.UP * 2.0, Color("#ffd23d"), "HOME")
		elif hud.actor.pen.alarm_t > 0.0:
			_arrow(hud.actor.pen.center() + Vector3.UP * 2.0, Color("#ff4a4a"), "THIEF!")
		elif st.feast != null and is_instance_valid(st.feast):
			_arrow(st.feast.global_position + Vector3.UP * 1.5, Color("#ff9a3d"), "SUPPER!")

	func _arrow(world: Vector3, col: Color, text: String) -> void:
		var cam: Camera3D = hud.cam()
		var r := get_rect()
		var c := r.size * 0.5
		var behind := cam.is_position_behind(world)
		# camera pixels -> this overlay's (unscaled) space
		var vs := cam.get_viewport().get_visible_rect().size
		var sp := cam.unproject_position(world) * (r.size / vs)
		if behind:
			sp = c - (sp - c) * 1000.0
		var inside := Rect2(Vector2(80, 130), r.size - Vector2(160, 290))
		if inside.has_point(sp) and not behind:
			# on screen: bouncing marker above the pen
			var y := sp.y - 30.0 - absf(sin(hud._t * 5.0)) * 14.0
			draw_colored_polygon(PackedVector2Array([Vector2(sp.x - 18, y - 26), Vector2(sp.x + 18, y - 26), Vector2(sp.x, y)]), col)
			draw_string(UI.font(), Vector2(sp.x - 40, y - 34), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 22, col)
			return
		var dir := (sp - c).normalized()
		var t := 1e9
		if absf(dir.x) > 0.001:
			t = minf(t, (inside.size.x * 0.5) / absf(dir.x))
		if absf(dir.y) > 0.001:
			t = minf(t, (inside.size.y * 0.5) / absf(dir.y))
		var p := c + dir * t
		var ang := dir.angle()
		var pts := PackedVector2Array([Vector2(44, 0), Vector2(-26, -32), Vector2(-12, 0), Vector2(-26, 32)])
		var tp := PackedVector2Array()
		var s := 1.0 + 0.15 * sin(hud._t * 8.0)
		for q in pts:
			tp.append(p + (q * s).rotated(ang))
		draw_colored_polygon(tp, col)
		draw_polyline(tp + PackedVector2Array([tp[0]]), Color(0, 0, 0, 0.6), 3.0)
		draw_string_outline(UI.font(), p - dir * 70.0 + Vector2(-60, 10), text, HORIZONTAL_ALIGNMENT_CENTER, 120, 28, 8, Color(0.05, 0.06, 0.1))
		draw_string(UI.font(), p - dir * 70.0 + Vector2(-60, 10), text, HORIZONTAL_ALIGNMENT_CENTER, 120, 28, col)
