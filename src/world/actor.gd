class_name Actor
extends CharacterBody3D
## A kid on the field: the player or a CPU rival. A controller (player input or a Brain) fills
## move_dir and the want_* flags every frame; this class does the movement, carrying, the bat,
## traps and the kid's special move.

const GRAVITY := 28.0
const BAT_RANGE := 2.4
const BAT_COMBO_MAX := 3
const BAT_COMBO_TIME := 4.0
const BAT_CD := 0.75

var stage: Stage
var kid_id := ""
var display_name := ""
var is_player := false
var slot := 0  # which person plays this kid (0 or 1); only for players
var input_locked := false  # a menu (the shop) is open for this player
var color := Color.WHITE
var figure: Figure
var pen: Pen
var brain: Brain

# controller inputs (reset by the controller each frame)
var move_dir := Vector3.ZERO
var want_jump := false
var want_bat := false
var want_trap := false
var want_special := false

var carrying: Meat = null
var stun := 0.0
var invuln := 0.0
var bat_cd := 0.0
var special_cd := 0.0
var speed_override := 0.0  # CPU kids run at the stage's rival speed
var rival_traps := 1
var steals := 0
## A Super power-up ("speed", "ghost", "giant", "magnet", "shield") and its seconds left.
var power := ""
var power_t := 0.0
## Bat hits in a row: each one makes the bat bigger and stronger (up to BAT_COMBO_MAX). It
## shrinks back if no hit lands for BAT_COMBO_TIME seconds.
var bat_combo := 0
var _combo_t := 0.0
var _hits := 0
var _shield: MeshInstance3D
var deposits := 0

var _was_floor := true
var _step_t := 0.0
var _ragdoll := 0.0
var _stars: Node3D
var _sneeze_t := 30.0
var _tag: Label3D
var _blink := 0.0


func setup(st: Stage, kid: String, look: Dictionary, nm: String, player: bool, col: Color) -> void:
	stage = st
	kid_id = kid
	display_name = nm
	is_player = player
	color = col
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.3
	var hgt: float = float(look.get("height", 1.0))
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.5 * hgt + 0.3
	shape.shape = cap
	shape.position.y = cap.height * 0.5
	add_child(shape)
	figure = Figure.new()
	figure.build(look)
	add_child(figure)
	_tag = Label3D.new()
	_tag.text = nm
	_tag.font = UI.font()
	_tag.font_size = 44
	_tag.pixel_size = 0.006
	_tag.outline_size = 14
	_tag.modulate = col
	_tag.outline_modulate = Color(0.05, 0.05, 0.08)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.position.y = figure.total_height() + 0.55
	_tag.visible = not player
	add_child(_tag)
	_sneeze_t = randf_range(18.0, 30.0)


func kid() -> Dictionary:
	return Catalog.kid(kid_id) if Catalog.KIDS.has(kid_id) else {"speed": 0.0, "jump": 1.0, "carry_slow": 0.15, "bat": 1.0, "special": "", "special_cd": 10.0}


func run_speed() -> float:
	var s := speed_override if speed_override > 0.0 else Catalog.BASE_SPEED + Catalog.SPEED_STEP * Save.level("speed", slot) + float(kid()["speed"])
	if power == "speed":
		s *= 1.55
	elif power == "giant":
		return s * 1.1  # giants carry anything without slowing down
	if carrying:
		var weight := clampf(carrying.size - 0.6, 0.2, 1.4)
		s *= 1.0 - float(kid()["carry_slow"]) * weight - 0.05 * weight
	return s


func jump_velocity() -> float:
	var lv := Save.level("jump", slot) if is_player else 0
	return Catalog.JUMP_VELOCITY * float(kid()["jump"]) * (1.0 + 0.12 * lv)


func traps() -> int:
	return int(Save.prof(slot)["traps"]) if is_player else rival_traps


func _physics_process(dt: float) -> void:
	bat_cd = maxf(bat_cd - dt, 0.0)
	special_cd = maxf(special_cd - dt, 0.0)
	invuln = maxf(invuln - dt, 0.0)
	_tick_power(dt)
	if _combo_t > 0.0:
		_combo_t -= dt
		if _combo_t <= 0.0:
			_hits = 0
			if bat_combo > 0:
				bat_combo = 0
				_size_bat()
	var hv := Vector3(velocity.x, 0, velocity.z)
	if stun > 0.0:
		stun -= dt
		hv = hv.move_toward(Vector3.ZERO, dt * 14.0)
		velocity = Vector3(hv.x, velocity.y - GRAVITY * dt, hv.z)
		move_and_slide()
		_animate_ragdoll(dt)
		_clear_wants()
		return
	_animate_ragdoll(dt)
	var spd := run_speed()
	var want := move_dir.limit_length(1.0) * spd
	var accel := 60.0 if is_on_floor() else 22.0
	hv = hv.move_toward(want, accel * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		if want_jump:
			velocity.y = jump_velocity()
			if is_player:
				Sfx.play("jump", randf_range(0.95, 1.08))
			Fx.dust(stage, global_position, 4)
	else:
		velocity.y -= GRAVITY * dt
	move_and_slide()
	# face where we run
	if hv.length() > 0.5:
		var yaw := atan2(hv.x, hv.z)
		rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-dt * 14.0))
	var on_floor := is_on_floor()
	if on_floor and not _was_floor:
		Fx.dust(stage, global_position, 5)
		if is_player:
			Sfx.play("land", 1.0, -4.0)
	_was_floor = on_floor
	if on_floor and hv.length() > 2.0:
		_step_t -= dt * hv.length() / 4.0
		if _step_t <= 0.0:
			_step_t = 0.55
			if is_player:
				Sfx.play("step", randf_range(0.85, 1.15), -10.0)
			if hv.length() > spd * 0.8 and randf() < 0.5:
				Fx.dust(stage, global_position, 2, Color(0.92, 0.88, 0.8, 0.5), 0.6)
	figure.animate(dt, hv.length() / Catalog.BASE_SPEED, on_floor, carrying != null)
	if want_bat:
		swing_bat()
	if want_trap:
		drop_trap()
	if want_special:
		use_special()
	_allergies(dt)
	if global_position.y < -15.0:
		respawn()
	_clear_wants()


func _clear_wants() -> void:
	want_jump = false
	want_bat = false
	want_trap = false
	want_special = false


func _animate_ragdoll(dt: float) -> void:
	if stun > 0.0 and _ragdoll > 0.0:
		figure.rotation.x = lerpf(figure.rotation.x, -1.35, 1.0 - exp(-dt * 12.0))
		figure.position.y = lerpf(figure.position.y, 0.25, 1.0 - exp(-dt * 12.0))
	else:
		_ragdoll = 0.0
		figure.rotation.x = lerpf(figure.rotation.x, 0.0, 1.0 - exp(-dt * 10.0))
		figure.position.y = lerpf(figure.position.y, 0.0, 1.0 - exp(-dt * 10.0))
	# blink while invulnerable after a hit; flicker like a ghost while invisible
	if invuln > 0.0 and stun <= 0.0:
		_blink += dt
		figure.visible = fmod(_blink, 0.16) < 0.1
	elif power == "ghost":
		_blink += dt
		figure.visible = fmod(_blink, 0.5) < 0.3
	else:
		figure.visible = true


func forward() -> Vector3:
	return Vector3(sin(rotation.y), 0, cos(rotation.y))


# ------------------------------------------------------------------ hits

## Knocked down by an animal, a bat or a special. Drops whatever it carries.
func knock(from: Vector3, power := 1.0, stun_time := 1.1, by_animal := false) -> bool:
	if invuln > 0.0 or stun > 0.0:
		return false
	if self.power == "giant":
		Fx.ring(stage, global_position, Color(1, 0.8, 0.3, 0.7), 2.5, 0.3)
		return false  # too big to knock over
	if self.power == "shield":
		end_power()
		invuln = 1.0
		Sfx.play_at("snap", stage.dist_to_listener(global_position), 1.6)
		Fx.burst(stage, global_position + Vector3.UP * 1.2, [Color("#7fe8ff"), Color.WHITE], 14, 6.0)
		return false
	var away := global_position - from
	away.y = 0
	away = away.normalized() if away.length() > 0.01 else -forward()
	stage.drop_meat(self, away)
	stun = stun_time
	invuln = stun_time + 1.4
	_ragdoll = 1.0
	velocity = away * 9.0 * power + Vector3.UP * 6.0 * power
	if is_instance_valid(_stars):
		_stars.queue_free()
	_stars = Fx.stars(figure, figure.total_height() + 0.35, stun_time)
	Fx.dust(stage, global_position, 8)
	stage.on_actor_knocked(self, by_animal)
	return true


## Caught in a bear trap: frozen in place, no knock-back.
func snare(t: float) -> void:
	stun = maxf(stun, t)
	velocity = Vector3.ZERO
	_ragdoll = 0.0
	if is_instance_valid(_stars):
		_stars.queue_free()
	_stars = Fx.stars(figure, figure.total_height() + 0.35, t)


func respawn() -> void:
	stage.drop_meat(self, Vector3.ZERO)
	global_position = pen.gate_position() + Vector3(0, 1, -2)
	velocity = Vector3.ZERO


# ------------------------------------------------------------------ actions

## Only yourself: in 2-player games the players are rivals too (own pen, own money), so their
## bats, shoves and traps hit each other.
func teammate(o: Actor) -> bool:
	return o == self


func show_tag(on: bool) -> void:
	_tag.visible = on


func swing_bat() -> void:
	if bat_cd > 0.0:
		return
	bat_cd = BAT_CD
	figure.swing_bat()
	Sfx.play_at("whoosh", stage.dist_to_listener(global_position), randf_range(0.9, 1.1))
	var power: float = float(kid()["bat"]) * (1.0 + 0.5 * bat_combo) * (2.0 if self.power == "giant" else 1.0)
	var reach := BAT_RANGE + 0.6 * bat_combo + (1.0 if self.power == "giant" else 0.0)
	var hit := false
	var me := global_position
	var fwd := forward()
	for c in stage.chasers:
		var ch: Chaser = c
		if _in_front(ch.global_position, reach + ch.radius, fwd):
			ch.stun_hit(me, 1.6 + 0.8 * power, power)
			hit = true
	for a in stage.actors:
		var o: Actor = a
		if not teammate(o) and _in_front(o.global_position, reach, fwd):
			if o.knock(me, 0.8 + 0.3 * power, 1.0 + 0.3 * power):
				hit = true
				if o.is_player:
					stage.hud_of(o).message("BONK! %s hit you!" % display_name, Color("#ff7a59"), 1.6)
	if hit:
		Sfx.play_at("bonk", stage.dist_to_listener(me), randf_range(0.9, 1.1))
		Fx.burst(stage, me + fwd * 1.4 + Vector3.UP, [Color("#ffe14a"), Color.WHITE], 8, 5.0)
		if is_player:
			stage.shake(0.25 + 0.1 * bat_combo, self)
		_combo_hit()


## A hit landed: the bat grows (more reach, more power) until it stops hitting for a while.
func _combo_hit() -> void:
	_combo_t = BAT_COMBO_TIME
	_hits += 1
	var lvl := clampi(_hits - 1, 0, BAT_COMBO_MAX)  # the 2nd hit in a row starts growing it
	if lvl == bat_combo:
		return
	bat_combo = lvl
	_size_bat()
	stage.note_combo(lvl)
	var words := ["", "BIG BAT!", "BIGGER BAT!", "MEGA BAT!!"]
	Fx.float_text(stage, global_position + Vector3.UP * (figure.total_height() + 1.0), words[bat_combo], Color("#ffd23d"), 80 + bat_combo * 15, 0.9, 0.9)
	Fx.burst(stage, figure.bat.global_position, [Color("#ffd23d"), Color("#c8843a")], 6 + bat_combo * 3, 4.0)
	Sfx.play_at("hup", stage.dist_to_listener(global_position), 1.0 + bat_combo * 0.15)


func _size_bat() -> void:
	var tw := figure.bat.create_tween()
	tw.tween_property(figure.bat, "scale", Vector3.ONE * (1.0 + 0.45 * bat_combo), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ supers (power-ups)

func give_power(kind: String, seconds: float) -> void:
	end_power()
	power = kind
	power_t = seconds
	match kind:
		"giant":
			figure.create_tween().tween_property(figure, "scale", Vector3.ONE * 1.6, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		"shield":
			_shield = MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 1.1
			sm.height = 2.2 + figure.total_height() * 0.6
			_shield.mesh = sm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.45, 0.9, 1.0, 0.25)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.emission_enabled = true
			mat.emission = Color(0.3, 0.8, 1.0)
			mat.emission_energy_multiplier = 0.6
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_shield.material_override = mat
			_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_shield.position.y = figure.total_height() * 0.5
			add_child(_shield)


func end_power() -> void:
	if power == "giant":
		figure.create_tween().tween_property(figure, "scale", Vector3.ONE, 0.3)
	if is_instance_valid(_shield):
		_shield.queue_free()
	_shield = null
	power = ""
	power_t = 0.0


func _tick_power(dt: float) -> void:
	if power == "":
		return
	power_t -= dt
	if power == "speed" and velocity.length() > 4.0 and randf() < 0.35:
		Fx.dust(stage, global_position, 1, Color(1.0, 0.85, 0.3, 0.7), 0.5)
	if power_t <= 0.0:
		end_power()
		Sfx.play_at("whoosh", stage.dist_to_listener(global_position), 0.7)


func _in_front(p: Vector3, reach: float, fwd: Vector3) -> bool:
	var d := p - global_position
	d.y = 0
	if d.length() > reach or absf(p.y - global_position.y) > 2.0:
		return false
	return d.length() < 0.9 or fwd.dot(d.normalized()) > 0.25


func drop_trap() -> void:
	if traps() <= 0:
		if is_player:
			Sfx.play("denied")
			stage.hud_of(self).message("No bear traps left! Buy more in the SHOP", Color("#ff7a59"), 1.8)
		return
	if is_player:
		Save.prof(slot)["traps"] = int(Save.prof(slot)["traps"]) - 1
	else:
		rival_traps -= 1
	stage.place_trap(self, global_position - forward() * 1.2)


func use_special() -> void:
	if special_cd > 0.0 or not Catalog.KIDS.has(kid_id):
		if is_player and special_cd > 0.0:
			Sfx.play("denied", 1.0, -8.0)
		return
	special_cd = float(kid()["special_cd"])
	var me := global_position
	match kid_id:
		"ulises":
			figure.pose_special("shove")
			Sfx.play_at("shove", stage.dist_to_listener(me))
			Fx.ring(stage, me, Color(0.4, 1.0, 0.5, 0.8), 5.0)
			Fx.dust(stage, me, 14, Color(0.9, 0.9, 0.85, 0.8), 1.6)
			for c in stage.chasers:
				var ch: Chaser = c
				if ch.global_position.distance_to(me) < 5.0 + ch.radius:
					ch.stun_hit(me, 2.8, 2.2)
			for a in stage.actors:
				var o: Actor = a
				if not teammate(o) and o.global_position.distance_to(me) < 4.5:
					o.knock(me, 1.6, 1.4)
			stage.shake(0.4)
		"charlie":
			sneeze(true)
		"silvan":
			figure.pose_special("tantrum")
			Sfx.play_at("tantrum", stage.dist_to_listener(me))
			Fx.ring(stage, me, Color(1.0, 0.3, 0.2, 0.85), 9.0, 0.6)
			Fx.float_text(stage, me + Vector3.UP * 2.2, "WAAAH!", Color("#ff5a4a"), 110)
			for c in stage.chasers:
				var ch: Chaser = c
				if ch.global_position.distance_to(me) < 9.0 + ch.radius:
					ch.scare(me, 4.5)
			for a in stage.actors:
				var o: Actor = a
				if not teammate(o) and o.global_position.distance_to(me) < 4.0:
					o.knock(me, 1.0, 1.0)
			stage.shake(0.35)


## Charlie's sneeze. power=true is the ACHOO! special (a forward blast); false is an allergy
## sneeze: no blast, a short stop, and it wakes up every cat nearby.
func sneeze(power: bool) -> void:
	var me := global_position
	figure.pose_special("sneeze")
	Sfx.play_at("sneeze", stage.dist_to_listener(me), randf_range(0.95, 1.05))
	Fx.float_text(stage, me + Vector3.UP * 2.6, "ACHOO!" if power else "achoo!", Color("#bfe9ff"), 120 if power else 80)
	var fwd := forward()
	Fx.dust(stage, me + fwd * 1.5 + Vector3.UP * 1.6, 12 if power else 5, Color(0.85, 1.0, 0.95, 0.7), 1.4 if power else 0.8)
	if power:
		for c in stage.chasers:
			var ch: Chaser = c
			var d := ch.global_position - me
			d.y = 0
			if d.length() < 8.0 + ch.radius and (d.length() < 1.5 or fwd.dot(d.normalized()) > 0.35):
				ch.stun_hit(me, 3.0, 2.6)
		for a in stage.actors:
			var o: Actor = a
			var d := o.global_position - me
			if not teammate(o) and d.length() < 6.0 and fwd.dot(d.normalized()) > 0.35:
				o.knock(me, 1.4, 1.2)
		Fx.ring(stage, me + fwd * 2.0, Color(0.7, 1.0, 0.9, 0.7), 4.0)
	else:
		stun = maxf(stun, 0.45)
		for c in stage.chasers:
			var ch: Chaser = c
			if ch.global_position.distance_to(me) < 11.0:
				ch.hear(me)


func _allergies(dt: float) -> void:
	if kid_id != "charlie" or stage.stage_def()["chaser"] != "cat":
		return
	var near_cat := false
	for c in stage.chasers:
		var ch: Chaser = c
		if ch.global_position.distance_to(global_position) < 12.0:
			near_cat = true
			break
	if not near_cat:
		return
	_sneeze_t -= dt
	if _sneeze_t <= 0.0:
		_sneeze_t = randf_range(20.0, 34.0)
		sneeze(false)
		if is_player:
			stage.tip("allergy", "Charlie is allergic to cats! His sneezes WAKE THEM UP.", 2)
