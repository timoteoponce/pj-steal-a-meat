class_name Stage
extends Node3D
## One play session in a stage: builds the world, spawns the kids, animals and meat, reads the
## player's input, and runs the steal → carry home → cook → collect loop.

const NAV_X0 := -90.0
const NAV_X1 := 90.0
const NAV_Z0 := -110.0
const NAV_Z1 := 80.0
const PLAYER_PEN := Vector3(0, 0, 60)
const SHOP_POS := Vector3(16, 0, 50)
const STEAL_TIME := 0.45
const RAID_TIME := 1.0
const PLAYER_COLORS := [Color("#ff4a3d"), Color("#3d8bff")]

var stage_id := "sara"
var nav: NavGrid
var builder: Builder
var cam: FollowCam  # player 1's camera (cams[0])
var hud: Hud  # player 1's HUD (huds[0])
var player: Actor  # player 1 (players[0])
var players: Array = []  # 1 or 2 kids controlled by people (co-op shares the pen and money)
var cams: Array = []
var huds: Array = []
var player_pen: Pen  # player 1's pen (each player has their own: Actor.pen)
var actors: Array = []
var chasers: Array = []
var meats: Array = []
var pens: Array = []
var traps: Array = []
var owners: Array = []  # HouseOwner (also in chasers)
var powerups: Array = []
var feast: Feast = null
var fade_walls: Array = []

var _spot_meat: Array = []  # Meat or null per spot
var _spawn_t := 1.0
var _special_t := 50.0
var _steal_progress := {}  # actor -> [target, progress]
var _brains: Array = []
var _rng := RandomNumberGenerator.new()
var _full_msg_t := 0.0
var _test_t := 0.0
var _raid_warned := {}
var _light_count := 0
var _power_t := 18.0
var _feast_t := 55.0
var _stats := {"angry": 0, "punches": 0, "supers": 0, "feasts": 0, "big_bat": 0}  # for test summaries


func setup(_params: Dictionary) -> void:
	stage_id = Game.stage_id


func stage_def() -> Dictionary:
	return Catalog.stage(stage_id)


func _ready() -> void:
	_rng.randomize()
	var sd := stage_def()
	nav = NavGrid.new(NAV_X0, NAV_Z0, NAV_X1, NAV_Z1)
	_environment()
	builder = Builder.new(self)
	var grass: Color = {"sara": Color("#58b947"), "lucy": Color("#6cbf4a"), "koga": Color("#2f5a35")}.get(stage_id, Color("#58b947"))
	builder.ground(grass, NAV_X0, NAV_Z0, NAV_X1, NAV_Z1)
	builder.build_location(stage_id)
	builder.keep_clear(Rect2(-75, 40, 150, 34))  # the base row
	builder.shop_booth(SHOP_POS)
	builder.keep_clear(Rect2(SHOP_POS.x - 4, SHOP_POS.z - 4, 8, 8))
	if stage_id == "koga":
		builder.scatter(-108, 38, 70, "pine")
		builder.scatter(-108, 38, 25, "rock")
	else:
		builder.scatter(-108, 38, 55, "tree", Color("#3f9e3a") if stage_id == "sara" else Color("#d98a2b"))
		for i in 30:
			var p := Vector3(_rng.randf_range(-80, 80), 0, _rng.randf_range(-100, 38))
			if builder._clear(p, 1.0):
				builder.flowers(p, 4)
	for i in (6 if stage_id == "koga" else 14):
		builder.cloud(Vector3(_rng.randf_range(-120, 120), _rng.randf_range(28, 40), _rng.randf_range(-160, 60)), _rng.randf_range(1.0, 2.2), Color("#3a3f5c") if stage_id == "koga" else Color.WHITE)
	builder.commit()
	_spot_meat.resize(builder.spots.size())
	# pens: the player in the middle, rivals around
	var names := Catalog.RIVAL_NAMES.duplicate()
	names.shuffle()
	# each player has a pen (and money) of their own; P2's pen is to the right of P1's
	for slot in Game.players:
		var kid_id := Game.kid_of(slot)
		var nm: String = Catalog.kid(kid_id)["name"]
		var pen_name := "YOUR PEN"
		if Game.players > 1:
			nm = "P%d %s" % [slot + 1, nm]
			pen_name = "P%d PEN" % (slot + 1)
		var pen := _make_pen(PLAYER_PEN + Vector3(30.0 * slot, 0, 0), PLAYER_COLORS[slot], pen_name, true, slot)
		var p := _make_actor(kid_id, Figure.look_for_kid(kid_id), nm, true, PLAYER_COLORS[slot], pen)
		p.slot = slot
		p.show_tag(Game.players > 1)
		players.append(p)
	player = players[0]
	player_pen = player.pen
	var rival_x := [-30.0, 30.0, -60.0] if Game.players == 1 else [-30.0, -60.0, 60.0]
	for i in int(sd["rivals"]):
		var col: Color = Catalog.RIVAL_COLORS[i % Catalog.RIVAL_COLORS.size()]
		var pen := _make_pen(Vector3(rival_x[i], 0, 60), col, str(names[i]).to_upper(), false)
		var r := _make_actor("", Figure.look_for_rival(i), str(names[i]), false, col, pen)
		r.speed_override = float(sd["rival_speed"]) * _rng.randf_range(0.9, 1.0)
		r.brain = Brain.new(r, self)
		_brains.append(r.brain)
		# rivals start with something cooking, so there is always something to raid
		for k in _rng.randi_range(1, 2):
			var mid := Catalog.pick_meat(stage_id, _rng)
			pen.add(mid, Catalog.roll_size(_rng))
			pen.entries[-1]["cook"] = _rng.randf_range(25.0, 70.0)
	if Game.autopilot:
		for p in players:
			var pa: Actor = p
			pa.brain = Brain.new(pa, self, true)
			_brains.append(pa.brain)
	# animals
	var variant := 0
	for s in builder.chaser_spawns:
		var kind := str(sd["chaser"])
		if s.size() > 2:
			kind = str(s[2])
		var ch := Chaser.new()
		add_child(ch)
		ch.setup(self, kind, variant, s[0], builder.territory, sd, bool(s[1]))
		chasers.append(ch)
		variant += 1
	# the owner of the place, who gets angry a lot
	if not builder.owner_spawn.is_empty():
		var ow := HouseOwner.new()
		add_child(ow)
		ow.setup_owner(self, sd["owner"], builder.owner_spawn, builder.territory)
		chasers.append(ow)
		owners.append(ow)
	_power_t = _rng.randf_range(12.0, 22.0)
	_feast_t = _rng.randf_range(40.0, 65.0)
	if OS.has_environment("SAM_EVENTS"):  # testing: supers and a supper right away
		_power_t = 0.5
		_feast_t = 1.0
	_make_views()
	for i in mini(int(sd["spots"]), builder.spots.size()):
		_spawn_meat()
	Sfx.music(str(sd["music"]))
	_intro()


func _intro() -> void:
	var sd := stage_def()
	msg("%s\n%s" % [sd["name"].to_upper(), sd["blurb"]], sd["color"], 3.2)
	if Save.offline_earned >= 1.0:
		var amount := Save.offline_earned
		Save.offline_earned = 0.0
		get_tree().create_timer(3.4).timeout.connect(func():
			if is_instance_valid(self):
				msg("While you were away your buddies made %s!\nCollect it at your pen." % Catalog.money(amount), Color("#7dff8a"), 3.0))
	get_tree().create_timer(1.0).timeout.connect(func():
		if is_instance_valid(self):
			tip("start", "Run to the %s, walk up to a meat and HOLD [steal] to steal it!" % ("cage" if stage_id == "koga" else "house"), 1, 6.0))


func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	var light := DirectionalLight3D.new()
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 70.0
	match stage_id:
		"koga":
			sm.sky_top_color = Color("#0b1030")
			sm.sky_horizon_color = Color("#4a3a6a")
			sm.ground_horizon_color = Color("#2a2440")
			sm.ground_bottom_color = Color("#0d0d18")
			sm.sun_angle_max = 8.0
			light.light_color = Color("#a9c0ff")
			light.light_energy = 0.75
			light.rotation_degrees = Vector3(-50, -35, 0)
			env.ambient_light_energy = 0.55
			env.fog_enabled = true
			env.fog_light_color = Color("#2a2a4a")
			env.fog_density = 0.006
			_fireflies()
		"lucy":
			sm.sky_top_color = Color("#5a7fe0")
			sm.sky_horizon_color = Color("#ffcf9a")
			sm.ground_horizon_color = Color("#e0b080")
			light.light_color = Color("#ffd9a8")
			light.light_energy = 1.0
			light.rotation_degrees = Vector3(-32, -60, 0)
			env.ambient_light_energy = 0.8
			env.fog_enabled = true
			env.fog_light_color = Color("#ffd8b0")
			env.fog_density = 0.0012
		_:
			sm.sky_top_color = Color("#3d8bff")
			sm.sky_horizon_color = Color("#cfe9ff")
			sm.ground_horizon_color = Color("#bcdcff")
			light.light_color = Color("#fff4e0")
			light.light_energy = 1.0
			light.rotation_degrees = Vector3(-55, -40, 0)
			env.ambient_light_energy = 0.9
			env.fog_enabled = true
			env.fog_light_color = Color("#cfe9ff")
			env.fog_density = 0.0008
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	var night := stage_id == "koga"
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55 if night else 0.45
	env.ambient_light_sky_contribution = 0.6
	env.ambient_light_color = sm.sky_top_color.lerp(Color.WHITE, 0.5)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.25
	env.adjustment_contrast = 1.08
	env.glow_enabled = night
	env.glow_intensity = 0.8
	env.glow_hdr_threshold = 1.0
	env.fog_sky_affect = 0.0
	if not night:
		# haze only far away, so the bright day colors stay bright up close
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = 70.0
		env.fog_depth_end = 260.0
		env.fog_depth_curve = 1.5
	if OS.has_environment("SAM_NOFOG"):
		env.fog_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(light)


func _fireflies() -> void:
	var p := CPUParticles3D.new()
	p.amount = 80
	p.lifetime = 6.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(70, 2, 70)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.6
	p.gravity = Vector3.ZERO
	var m := SphereMesh.new()
	m.radius = 0.06
	m.height = 0.12
	m.radial_segments = 4
	m.rings = 2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#eaff7a")
	mat.emission_enabled = true
	mat.emission = Color("#eaff7a")
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = mat
	p.mesh = m
	p.position = Vector3(0, 2.0, -20)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


func add_light(p: Vector3, col: Color, rng := 10.0) -> void:
	if _light_count >= 6:
		return
	_light_count += 1
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.8
	l.omni_range = rng
	l.position = p
	add_child(l)


## One camera + HUD per player. Solo: the camera renders the main viewport. Co-op: two
## side-by-side SubViewports looking at the same world, each with its own HUD.
func _make_views() -> void:
	var overview := "--overview" in OS.get_cmdline_user_args()
	var n := players.size()
	var split: Control = null
	if n > 1:
		var layer := CanvasLayer.new()
		layer.layer = 0
		add_child(layer)
		split = HBoxContainer.new()
		split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		split.add_theme_constant_override("separation", 6)
		split.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(split)
		var bg := ColorRect.new()
		bg.color = Color(0.05, 0.06, 0.1)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(bg)
		layer.move_child(bg, 0)
	for i in n:
		var c := FollowCam.new()
		c.target = players[i]
		c.slot = i
		if overview:
			c.pitch = -1.0
			c.dist = 90.0
			c.far = 900.0
		if split:
			var svc := SubViewportContainer.new()
			svc.stretch = true
			svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
			svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			split.add_child(svc)
			var sv := SubViewport.new()
			sv.msaa_3d = Viewport.MSAA_2X
			sv.audio_listener_enable_3d = false
			sv.handle_input_locally = false
			svc.add_child(sv)
			sv.add_child(c)
		else:
			add_child(c)
		cams.append(c)
		var h := Hud.new()
		h.setup(self, players[i], i, n)
		add_child(h)
		h.process_mode = Node.PROCESS_MODE_ALWAYS
		huds.append(h)
	cam = cams[0]
	hud = huds[0]


## A banner for everyone.
func msg(text: String, col := Color.WHITE, dur := 2.0) -> void:
	for h in huds:
		h.message(text, col, dur)


## A coach tip for everyone, counted once (saved). Returns true when shown.
func tip(id: String, text: String, max_times := 1, dur := 5.0) -> bool:
	if huds.is_empty() or not huds[0].can_tip(id, max_times):
		return false
	Save.tip_shown(id)
	for h in huds:
		h.show_tip(text, dur)
	return true


## The HUD of a player (player 1's for anyone else).
func hud_of(a: Actor) -> Hud:
	if a != null and a.is_player and a.slot < huds.size():
		return huds[a.slot]
	return hud


func bump_coins() -> void:
	for h in huds:
		h.bump_coins()


func add_solid(center: Vector3, size: Vector3) -> void:
	builder.collider(Vector3(center.x, size.y * 0.5, center.z), size)
	nav.block(center.x - size.x * 0.5, center.z - size.z * 0.5, center.x + size.x * 0.5, center.z + size.z * 0.5, 0.3)


func _make_pen(pos: Vector3, col: Color, nm: String, is_player: bool, slot := 0) -> Pen:
	var pen := Pen.new()
	add_child(pen)
	pen.position = pos
	pen.setup(self, pos, col, nm, is_player, slot)
	builder.keep_clear(Rect2(pos.x - 9, pos.z - 10, 18, 18))
	pens.append(pen)
	return pen


func _make_actor(kid_id: String, look: Dictionary, nm: String, is_player: bool, col: Color, pen: Pen) -> Actor:
	var a := Actor.new()
	add_child(a)
	a.setup(self, kid_id, look, nm, is_player, col)
	a.pen = pen
	pen.owner_actor = a
	a.global_position = pen.gate_position() + Vector3(0, 0.2, 0)
	a.rotation.y = PI
	actors.append(a)
	return a


func shop_position() -> Vector3:
	return SHOP_POS + Vector3(0, 0, -1.5)


## Distance to the nearest player (sounds are louder near anyone playing).
func dist_to_listener(p: Vector3) -> float:
	var d := 1e9
	for x in players:
		d = minf(d, (x as Actor).global_position.distance_to(p))
	return 0.0 if players.is_empty() else d


func near_player(p: Vector3, r: float) -> bool:
	for x in players:
		if (x as Actor).global_position.distance_to(p) < r:
			return true
	return false


## Shakes every camera, or only the camera of one player.
func shake(amount: float, who: Actor = null) -> void:
	for i in cams.size():
		if who == null or (who.is_player and who.slot == i):
			cams[i].shake(amount)


# ------------------------------------------------------------------ main loop

func _physics_process(dt: float) -> void:
	_read_player_input()
	for b in _brains:
		b.update(dt)
	_player_interact(dt)
	_deposits()
	_spawning(dt)
	_full_msg_t = maxf(_full_msg_t - dt, 0.0)
	if Game.test_seconds > 0.0:
		_test_t += dt
		if _test_t >= Game.test_seconds:
			_finish_test()


func _process(dt: float) -> void:
	_danger(dt)
	_fade_walls(dt)


func _read_player_input() -> void:
	if Game.autopilot:
		return
	for i in players.size():
		var p: Actor = players[i]
		if p.input_locked:
			p.move_dir = Vector3.ZERO
			continue
		var v := Input.get_vector(Controls.act(i, "move_left"), Controls.act(i, "move_right"), Controls.act(i, "move_fwd"), Controls.act(i, "move_back"))
		p.move_dir = (cams[i] as FollowCam).move_basis_dir(v)
		p.want_jump = Input.is_action_just_pressed(Controls.act(i, "jump"))
		p.want_bat = Input.is_action_just_pressed(Controls.act(i, "bat"))
		p.want_trap = Input.is_action_just_pressed(Controls.act(i, "trap"))
		p.want_special = Input.is_action_just_pressed(Controls.act(i, "special"))


func _player_interact(dt: float) -> void:
	for x in players:
		_interact(x, dt)


func _interact(pl: Actor, dt: float) -> void:
	var h := hud_of(pl)
	var steal_act := Controls.act(pl.slot, "steal")
	if pl.carrying or pl.stun > 0.0 or pl.input_locked:
		h.prompt("", 0.0)
		_steal_progress.erase(pl)
		return
	var key := "[%s]" % Controls.hint("steal", pl.slot)
	# nearest meat in reach
	var meat := _meat_in_reach(pl)
	if meat:
		if not Game.autopilot:
			_steal_tick(pl, meat, null, dt, Input.is_action_pressed(steal_act))
		h.prompt("%s STEAL  %s  (%s/s)" % [key, meat.describe(), Catalog.money(meat.value())], _progress_of(pl, meat))
		return
	for pen in pens:
		var p: Pen = pen
		if p == pl.pen or not p.contains(pl.global_position):
			continue
		if p.locked_t > 0.0:
			h.prompt("This pen is LOCKED!", 0.0)
			return
		var i := p.stealable_at(pl.global_position)
		if i >= 0:
			if not Game.autopilot:
				_steal_tick(pl, null, p, dt, Input.is_action_pressed(steal_act))
			var e: Dictionary = p.entries[i]
			h.prompt("%s STEAL from %s  %s" % [key, p.owner_actor.display_name, Catalog.meat(e["meat"])["name"]], _progress_of(pl, p))
			return
	if pl.global_position.distance_to(SHOP_POS) < 3.6:
		h.prompt("%s OPEN SHOP" % key, 0.0)
		if Input.is_action_just_pressed(steal_act) and not Game.autopilot:
			h.open_shop()
		return
	h.prompt("", 0.0)
	_steal_progress.erase(pl)


func _meat_in_reach(a: Actor, reach := 2.4) -> Meat:
	if a.power == "magnet":
		reach = 4.0
	var best: Meat = null
	var bd := reach
	for m in meats:
		var meat: Meat = m
		if not meat.available():
			continue
		var d := Vector2(meat.global_position.x - a.global_position.x, meat.global_position.z - a.global_position.z).length()
		if d < bd and absf(meat.global_position.y - a.global_position.y) < 2.6:
			bd = d
			best = meat
	return best


func _progress_of(a: Actor, target: Object) -> float:
	var sp: Array = _steal_progress.get(a, [])
	if sp.is_empty() or sp[0] != target:
		return 0.0
	return float(sp[1])


## Advances a hold-to-steal. Returns true when the steal completes.
func _steal_tick(a: Actor, meat: Meat, pen: Pen, dt: float, holding: bool) -> bool:
	var target: Object = meat if meat else pen
	var sp: Array = _steal_progress.get(a, [])
	if sp.is_empty() or sp[0] != target:
		sp = [target, 0.0]
	if not holding:
		sp[1] = maxf(float(sp[1]) - dt * 3.0, 0.0)
		_steal_progress[a] = sp
		return false
	var hold := STEAL_TIME if meat else RAID_TIME
	if a.power == "magnet":
		hold *= 0.2
	if meat and meat.rarity() >= 3:
		hold += 0.25
	var before := float(sp[1])
	sp[1] = before + dt / hold
	if a.is_player and int(before * 5.0) != int(float(sp[1]) * 5.0):
		Sfx.play("tick", 1.0 + float(sp[1]) * 0.6)
	_steal_progress[a] = sp
	if float(sp[1]) >= 1.0:
		_steal_progress.erase(a)
		if meat:
			_take_meat(a, meat)
		else:
			_raid(a, pen)
		return true
	return false


## Called by brains standing next to their target.
func bot_steal(a: Actor, dt: float, meat: Meat, pen: Pen) -> void:
	if a.carrying:
		return
	if meat and Vector2(meat.global_position.x - a.global_position.x, meat.global_position.z - a.global_position.z).length() > (4.0 if a.power == "magnet" else 2.4):
		return
	if pen and pen.stealable_at(a.global_position) < 0:
		return
	_steal_tick(a, meat, pen, dt, true)


func _take_meat(a: Actor, meat: Meat) -> void:
	if meat.spot_index >= 0 and meat.spot_index < _spot_meat.size() and _spot_meat[meat.spot_index] == meat:
		_spot_meat[meat.spot_index] = null
	meat.attach_to(a)
	a.carrying = meat
	a.steals += 1
	Fx.burst(self, a.global_position + Vector3.UP * 2.0, [Catalog.rarity_color(meat.meat_id), Color.WHITE], 12, 5.0)
	Sfx.play_at("grab", dist_to_listener(a.global_position))
	# grabbing makes a little noise: animals close by notice
	for c in chasers:
		var ch: Chaser = c
		if ch.global_position.distance_to(a.global_position) < 5.0:
			ch.hear(a.global_position)
	# the owner hears it from farther away and usually blows up
	for o in owners:
		var ow: HouseOwner = o
		if ow.global_position.distance_to(a.global_position) < 16.0 and builder.territory.has_point(Vector2(a.global_position.x, a.global_position.z)) and _rng.randf() < 0.75:
			ow.get_angry(a)
	if a.is_player:
		Save.prof(a.slot)["steals"] = int(Save.prof(a.slot)["steals"]) + 1
		tip("run", "You got it! Now RUN back to your pen. Animals give up when you get far from their home.", 1, 5.0)
		if meat.rarity() >= 3:
			hud_of(a).message("YOU GOT THE %s!" % meat.describe().to_upper(), Catalog.rarity_color(meat.meat_id), 2.0)
	elif near_player(a.global_position, 25.0):
		Fx.float_text(self, a.global_position + Vector3.UP * 3.0, "GOT IT!", a.color, 70, 1.0, 0.8)


func _raid(a: Actor, pen: Pen) -> void:
	var i := pen.stealable_at(a.global_position)
	if i < 0:
		return
	var e := pen.take(i)
	var m := Meat.new()
	add_child(m)
	m.setup(self, e["meat"], float(e["size"]), a.global_position)
	m.from_pen = pen
	meats.append(m)
	m.attach_to(a)
	a.carrying = m
	Sfx.play_at("grab", dist_to_listener(a.global_position))
	if pen.is_player:
		pen.alarm_t = 8.0
		Sfx.play("alarm")
		hud_of(pen.owner_actor).message("%s STOLE YOUR %s!\nGet it back with your bat!" % [a.display_name.to_upper(), Catalog.meat(e["meat"])["name"].to_upper()], Color("#ff5a4a"), 2.6)
	if pen.is_player and not a.is_player:
		tip("lock", "Tip: step on the RED BUTTON next to your pen to LOCK it before you leave.", 2)
	if a.is_player:
		hud_of(a).message("You raided %s's pen!" % pen.owner_actor.display_name, Color("#ffd23d"), 1.6)


func drop_meat(a: Actor, push: Vector3) -> void:
	if a.carrying == null:
		return
	var m := a.carrying
	a.carrying = null
	m.drop(a.global_position + Vector3.UP * 1.6, push)
	Sfx.play_at("drop", dist_to_listener(a.global_position))


## A dropped meat was left on the ground too long: it goes back where it came from.
func meat_expired(m: Meat) -> void:
	if is_instance_valid(m.from_pen) and m.from_pen.free_slots() > 0:
		m.from_pen.add(m.meat_id, m.size)
		_remove_meat(m)
		return
	if m.spot_index >= 0 and m.from_pen == null and _spot_meat[m.spot_index] == null:
		_spot_meat[m.spot_index] = m
		m.state = "spot"
		m.visible = true
		m.global_position = builder.spots[m.spot_index]
		Fx.dust(self, m.global_position, 4)
		return
	_remove_meat(m)


func _remove_meat(m: Meat) -> void:
	meats.erase(m)
	for i in _spot_meat.size():
		if _spot_meat[i] == m:
			_spot_meat[i] = null
	m.queue_free()


func _deposits() -> void:
	for x in actors:
		var a: Actor = x
		if a.carrying == null or not a.pen.contains(a.global_position):
			continue
		var m := a.carrying
		if not a.is_player and a.pen.free_slots() <= 0:
			a.pen.take(0)  # CPU pens just make room
		if a.pen.add(m.meat_id, m.size):
			a.carrying = null
			a.deposits += 1
			_remove_meat(m)
			if a.is_player:
				Sfx.play("deposit")
				msg("%s is cooking!" % m.describe(), Catalog.rarity_color(m.meat_id), 1.6)
				tip("cook", "Meat on the grill turns into a MEAT BUDDY that makes money every second!", 1)
				if Save.coins(a.slot) >= 40.0:
					tip("shop", "You have money! Visit the SHOP stand to run FASTER.", 1)
		elif a.is_player and _full_msg_t <= 0.0:
			_full_msg_t = 3.0
			Sfx.play("denied")
			hud_of(a).message("PEN FULL! Buy more space in the SHOP,\nor bring a better meat to swap the weakest buddy.", Color("#ff7a59"), 2.4)


func _spawning(dt: float) -> void:
	var sd := stage_def()
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = _rng.randf_range(2.5, 5.0)
		var active := 0
		for m in _spot_meat:
			if m != null:
				active += 1
		if active < int(sd["spots"]):
			_spawn_meat()
	_special_t -= dt
	if _special_t <= 0.0:
		_special_t = _rng.randf_range(70.0, 100.0)
		_spawn_special()
	_power_t -= dt
	if _power_t <= 0.0:
		_power_t = _rng.randf_range(16.0, 28.0)
		if powerups.size() < 3:
			_spawn_power()
	if feast == null:
		_feast_t -= dt
		if _feast_t <= 0.0:
			_feast_t = _rng.randf_range(80.0, 120.0)
			_spawn_feast()


func _spawn_meat(force_id := "", spot := -1) -> void:
	if spot < 0:
		var free := []
		for i in _spot_meat.size():
			if _spot_meat[i] == null:
				free.append(i)
		if free.is_empty():
			return
		spot = free[_rng.randi() % free.size()]
	elif _spot_meat[spot] != null:
		var old: Meat = _spot_meat[spot]
		_remove_meat(old)
	var id := force_id if force_id != "" else Catalog.pick_meat(stage_id, _rng)
	var m := Meat.new()
	add_child(m)
	m.setup(self, id, Catalog.roll_size(_rng), builder.spots[spot], spot)
	_spot_meat[spot] = m
	meats.append(m)
	Fx.dust(self, m.global_position, 4, Color(1, 1, 1, 0.7), 0.6)


func _spawn_special() -> void:
	var sd := stage_def()
	var pool: Array = sd["special"]
	var id: String = pool[_rng.randi() % pool.size()]
	if stage_id == "koga" and _rng.randf() < 0.05:
		id = "rainbow"
	var spot := builder.spots.find(builder.special_spot)
	if spot < 0:
		spot = 0
	_spawn_meat(id, spot)
	Sfx.play("legendary")
	msg("A %s %s APPEARED!" % [Catalog.RARITY_NAMES[int(Catalog.meat(id)["rarity"])].to_upper(), Catalog.meat(id)["name"].to_upper()], Catalog.rarity_color(id), 3.0)


# ------------------------------------------------------------------ supers (power-ups)

func _spawn_power() -> void:
	var kinds := Catalog.POWERS.keys()
	var kind: String = kinds[_rng.randi() % kinds.size()]
	# half of them in the yard between the pens and the house, half inside the house
	var area := builder.territory.grow(-2.0) if _rng.randf() < 0.5 else Rect2(-50, -2 if stage_id == "sara" else -14, 100, 34)
	var p := nav.random_free(area, _rng)
	var pu := PowerUp.new()
	add_child(pu)
	pu.setup(self, kind, Vector3(p.x, 0, p.z))
	powerups.append(pu)
	_stats["supers"] += 1
	Sfx.play("unlock", 1.3, -6.0)
	tip("supers", "A SUPER appeared! Touch the glowing brick to get its power.", 2, 4.0)


func power_taken(pu: PowerUp, a: Actor) -> void:
	var def: Dictionary = Catalog.POWERS[pu.kind]
	a.give_power(pu.kind, float(def["seconds"]))
	Sfx.play_at("power", dist_to_listener(a.global_position))
	Fx.burst(self, a.global_position + Vector3.UP * 1.2, [def["color"], Color.WHITE], 18, 7.0)
	Fx.ring(self, a.global_position, def["color"], 3.5)
	if a.is_player:
		hud_of(a).message("%s!\n%s" % [def["name"], Catalog.POWER_DESC[pu.kind]], def["color"], 2.2)
	else:
		Fx.float_text(self, a.global_position + Vector3.UP * 3.0, str(def["name"]), def["color"], 70, 1.0, 0.8)
	powerups.erase(pu)
	pu.queue_free()


func power_gone(pu: PowerUp) -> void:
	Fx.dust(self, pu.global_position + Vector3.UP * 0.8, 5)
	powerups.erase(pu)
	pu.queue_free()


# ------------------------------------------------------------------ supper feasts

func _spawn_feast() -> void:
	var terr := builder.territory.grow(-3.0)
	var pos := Vector3.INF
	for i in 40:
		var p := nav.random_free(terr, _rng)
		var ok := true
		for dx in [-2.5, 0.0, 2.5]:
			for dz in [-2.0, 0.0, 2.0]:
				if not nav.is_free(p + Vector3(dx, 0, dz)):
					ok = false
		if ok:
			pos = Vector3(p.x, 0, p.z)
			break
	if pos == Vector3.INF:
		return
	feast = Feast.new()
	_stats["feasts"] += 1
	add_child(feast)
	feast.setup(self, pos)
	var sd := stage_def()
	var n := _rng.randi_range(5, 7)
	for i in n:
		# feast meat is better than usual: the best of two rolls, sometimes a special
		var a := Catalog.pick_meat(stage_id, _rng)
		var b := Catalog.pick_meat(stage_id, _rng)
		var id: String = a if Catalog.income(a, 1.0) >= Catalog.income(b, 1.0) else b
		if i == 0 and _rng.randf() < 0.4:
			var pool: Array = sd["special"]
			id = pool[_rng.randi() % pool.size()]
		var m := Meat.new()
		add_child(m)
		m.setup(self, id, Catalog.roll_size(_rng), feast.meat_spot(i, n))
		meats.append(m)
		feast.meats.append(m)
	Fx.burst(self, pos + Vector3.UP, [Color("#ff9a3d"), Color.WHITE, Color("#e5484d")], 24, 6.0)
	Sfx.play("legendary", 0.8)
	var who := str(sd["owner"]["name"]) if sd.has("owner") else "Someone"
	msg("SUPPER TIME!\n%s laid out a feast. Grab it fast!" % who, Color("#ff9a3d"), 3.0)
	for o in owners:
		(o as HouseOwner).get_angry(null)  # and guards it, furious
	if OS.has_environment("SAM_EVENTS") and not Game.autopilot:  # testing: look at it up close
		player.global_position = nav.nearest_free(pos + Vector3(0, 0, 4.5)) + Vector3.UP * 0.3
		player.rotation.y = PI
		var pu := PowerUp.new()
		add_child(pu)
		pu.setup(self, "giant", nav.nearest_free(pos + Vector3(3.5, 0, 3.0)))
		powerups.append(pu)


func feast_over(f: Feast) -> void:
	for x in f.meats:
		if is_instance_valid(x):
			var m: Meat = x
			if m.state == "spot":
				Fx.dust(self, m.global_position, 4)
				_remove_meat(m)
	if feast == f:
		feast = null
	f.queue_free()


# ------------------------------------------------------------------ owners

func on_owner_angry(ow: HouseOwner) -> void:
	_stats["angry"] += 1
	for x in players:
		var p: Actor = x
		if p.global_position.distance_to(ow.global_position) < 30.0:
			hud_of(p).message("%s IS ANGRY!" % ow.owner_name.to_upper(), Color("#ff5a4a"), 1.6)
	tip("owner", "%s gets ANGRY! She chases intruders and PUNCHES them. Bonk her with your BAT [bat] or run outside!" % ow.owner_name if ow.owner_name != "Keeper Gus" else "Keeper Gus gets ANGRY! He chases intruders and PUNCHES them. Bonk him with your BAT [bat] or run!", 2, 5.0)


func note_combo(lvl: int) -> void:
	_stats["big_bat"] = maxi(_stats["big_bat"], lvl)


func on_owner_punch(ow: HouseOwner, a: Actor) -> void:
	_stats["punches"] += 1
	if a.is_player:
		hud_of(a).message("POW! %s punched you!" % ow.owner_name, Color("#ff5a4a"), 1.6)
	shake(0.7, a)


func place_trap(a: Actor, p: Vector3) -> void:
	var t := Trap.new()
	add_child(t)
	t.setup(self, a, p)
	if a.is_player:
		tip("trap", "Trap set! Animals that step on it get stuck.", 1)


# ------------------------------------------------------------------ events from actors/animals

func on_actor_knocked(a: Actor, by_animal: bool) -> void:
	if not a.is_player:
		return
	hud_of(a).caught_flash()
	shake(0.55, a)
	Sfx.play("caught")
	if by_animal:
		var who := "the wolves" if stage_def()["chaser"] == "wolf" else "the cats"
		hud_of(a).message("CAUGHT!", Color("#ff5a4a"), 1.2)
		tip("caught", "%s got you! Swing your BAT [bat] at them, or drop a TRAP [trap] behind you." % who.capitalize(), 2)


func on_spotted(_ch: Chaser, a: Actor) -> void:
	if a.is_player:
		tip("spotted", "You've been SPOTTED! Run! Or use your special [special].", 2, 4.0)


## Anyone walking into a player's pen sets off that player's alarm (once per visit).
func _check_raiders() -> void:
	for y in players:
		var owner_pl: Actor = y
		var pen := owner_pl.pen
		for x in actors:
			var a: Actor = x
			var key := [a, pen]
			if a == owner_pl or a.carrying:
				_raid_warned.erase(key)
				continue
			var near := a.global_position.distance_to(pen.center()) < 9.0
			if near and not _raid_warned.has(key) and pen.has_stealable():
				_raid_warned[key] = true
				pen.alarm_t = 6.0
				Sfx.play("alarm", 1.0, -4.0)
				hud_of(owner_pl).message("%s is in YOUR PEN!" % a.display_name.to_upper(), Color("#ff5a4a"), 2.0)
			elif not near:
				_raid_warned.erase(key)


func _danger(dt: float) -> void:
	var any := 0.0
	for i in players.size():
		var p: Actor = players[i]
		var d := 0.0
		for c in chasers:
			var ch: Chaser = c
			if ch.is_chasing(p):
				d = maxf(d, clampf(1.2 - ch.global_position.distance_to(p.global_position) / 16.0, 0.3, 1.0))
		var h: Hud = huds[i]
		h.danger = lerpf(h.danger, d, 1.0 - exp(-dt * 6.0))
		any = maxf(any, d)
	Sfx.set_chase(1.0 if any > 0.0 else 0.0)
	_check_raiders()


## Walls between the camera and the player turn see-through.
func _fade_walls(dt: float) -> void:
	if cams.is_empty():
		return
	var segs := []
	for i in cams.size():
		segs.append([(cams[i] as FollowCam).global_position, (players[i] as Actor).global_position + Vector3.UP * 1.0])
	for w in fade_walls:
		var box: AABB = w["aabb"]
		var hit := false
		for sg in segs:
			if box.intersects_segment(sg[0], sg[1]) != null:
				hit = true
				break
		var target := 0.25 if hit else 1.0
		var cur: float = w["a"]
		if absf(cur - target) < 0.01:
			continue
		cur = move_toward(cur, target, dt * 4.0)
		w["a"] = cur
		for m in w["mats"]:
			var mat: StandardMaterial3D = m
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if cur < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.albedo_color.a = cur


## Autopilot shopping (tests): buys speed while it can.
func auto_shop(a: Actor) -> void:
	while Save.level("speed", a.slot) < 12 and Save.buy_upgrade("speed", a.slot):
		Sfx.play("buy")


func _finish_test() -> void:
	var steals := 0
	var dep := 0
	var kids := []
	for x in players:
		var p: Actor = x
		steals += p.steals
		dep += p.deposits
		kids.append(p.kid_id)
	print("EVENTS %s" % JSON.stringify(_stats))
	print("STAGE OK stage=%s players=%d kid=%s steals=%d deposits=%d coins=%d speed=%d pen=%d rivals_deposits=%d" % [
		stage_id, players.size(), ",".join(kids), steals, dep, int(Save.coins(0) + (Save.coins(1) if players.size() > 1 else 0.0)), Save.level("speed"), Save.data["pen"].size(),
		actors.reduce(func(acc, x): return acc + (0 if x.is_player else x.deposits), 0)])
	get_tree().quit()
