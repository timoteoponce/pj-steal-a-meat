class_name Chaser
extends Node3D
## A cat or wolf guarding its territory (the house or the cage). It walks on the nav grid (no
## physics body): sleeps or wanders, spots kids it can see ("!"), chases them, pounces to make
## them drop their meat, and gives up once the kid gets far enough from its home.

enum { SLEEP, WANDER, ALERT, CHASE, RETURN, STUNNED, SCARED, COOLDOWN }

var stage: Stage
var kind := "cat"
var critter: Critter
var home := Vector3.ZERO
var territory := Rect2()
var leash := 10.0
var speed := 6.0
var sight := 7.0
var radius := 0.5
var is_boss := false
var state := WANDER
var wander_mul := 0.35  # wandering speed, as a share of the chase speed
var target: Actor
var _path := PackedVector3Array()
var _path_t := 0.0
var _goal := Vector3.ZERO
var _t := 0.0  # state timer
var _chase_t := 0.0
var _scare_from := Vector3.ZERO
var _vel := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _bang: Label3D
var _voice_t := 0.0


func setup(st: Stage, k: String, variant: int, pos: Vector3, terr: Rect2, def: Dictionary, sleeping: bool) -> void:
	stage = st
	kind = k
	home = pos
	territory = terr
	is_boss = k == "mittens" or k == "koga"
	speed = float(def["speed"]) * (1.18 if is_boss else _rngf(0.92, 1.05))
	sight = float(def["sight"]) * (1.3 if is_boss else 1.0)
	leash = float(def["leash"]) * (1.4 if is_boss else 1.0)
	radius = 0.9 if is_boss else (0.6 if k == "wolf" else 0.45)
	critter = Critter.new()
	critter.build(k, variant)
	add_child(critter)
	position = pos
	rotation.y = _rng.randf() * TAU
	state = SLEEP if sleeping else WANDER
	_t = _rng.randf_range(0.0, 2.0)
	_voice_t = _rng.randf_range(3.0, 12.0)
	_make_bang(2.0 if not is_boss else 1.6)
	if is_boss:
		var tag := Label3D.new()
		tag.text = "BIG MITTENS" if k == "mittens" else "KOGA"
		tag.font = UI.font()
		tag.font_size = 40
		tag.pixel_size = 0.006
		tag.outline_size = 12
		tag.modulate = Color("#ffcf3a")
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position.y = 1.35
		add_child(tag)


func _make_bang(y: float) -> void:
	_bang = Label3D.new()
	_bang.text = "!"
	_bang.font = UI.font()
	_bang.font_size = 160
	_bang.pixel_size = 0.008
	_bang.outline_size = 28
	_bang.modulate = Color("#ff3b30")
	_bang.outline_modulate = Color.WHITE
	_bang.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bang.no_depth_test = true
	_bang.position.y = y
	_bang.visible = false
	add_child(_bang)


## The model (overridden by HouseOwner, which is a minifig).
func _body() -> Node3D:
	return critter


func _animate(dt: float, spd: float, mode: String) -> void:
	critter.animate(dt, spd / 6.0, mode)


func _wander_goal() -> Vector3:
	return stage.nav.random_free(territory.grow(-1.0), _rng)


func _rngf(a: float, b: float) -> float:
	_rng.randomize()
	return _rng.randf_range(a, b)


func is_chasing(a: Actor) -> bool:
	return (state == CHASE or state == ALERT) and target == a


func _process(dt: float) -> void:
	_t -= dt
	_path_t -= dt
	var moving_speed := 0.0
	var mode := "walk"
	match state:
		SLEEP:
			mode = "sleep"
			for a in stage.actors:
				var o: Actor = a
				if o.global_position.distance_to(global_position) < (3.0 if o.carrying == null else 4.2):
					wake()
					break
		WANDER:
			if _t <= 0.0 or _path.is_empty():
				_t = _rng.randf_range(2.5, 6.0)
				_goal = _wander_goal()
				_path = stage.nav.path(global_position, _goal)
			moving_speed = _follow(dt, speed * wander_mul)
			_look_for_kids()
		ALERT:
			mode = "alert"
			if is_instance_valid(target):
				_face(target.global_position, dt * 10.0)
			if _t <= 0.0:
				state = CHASE
				_chase_t = 0.0
				_bang.visible = false
		CHASE:
			moving_speed = _do_chase(dt)
		RETURN:
			if _path.is_empty() or _path_t <= 0.0:
				_path_t = 1.0
				_path = stage.nav.path(global_position, home)
			moving_speed = _follow(dt, speed * 0.55)
			if global_position.distance_to(home) < 2.0 or _t <= 0.0:
				state = WANDER
				_t = 0.0
			elif _t < 6.0:
				_look_for_kids()
		STUNNED:
			mode = "stunned"
			_slide(dt)
			if _t <= 0.0:
				state = RETURN
				_t = 12.0
				_path = PackedVector3Array()
		SCARED:
			mode = "scared"
			var away := global_position - _scare_from
			away.y = 0
			if away.length() < 0.1:
				away = Vector3.FORWARD
			var p := global_position + away.normalized() * 3.0
			if stage.nav.is_free(p):
				moving_speed = _move_toward(p, dt, speed * 1.1)
			if _t <= 0.0:
				state = RETURN
				_t = 12.0
				_path = PackedVector3Array()
		COOLDOWN:
			mode = "alert"
			if _t <= 0.0:
				state = RETURN
				_t = 12.0
				_path = PackedVector3Array()
	_animate(dt, moving_speed, mode)
	_voice_t -= dt
	if _voice_t <= 0.0:
		_voice_t = _rng.randf_range(6.0, 16.0)
		_idle_voice()


func _idle_voice() -> void:
	if state == WANDER or state == SLEEP:
		var d := stage.dist_to_listener(global_position)
		if kind == "wolf" or kind == "koga":
			Sfx.play_at("growl" if state == WANDER else "purr", d, _rng.randf_range(0.8, 1.1), 18.0)
		else:
			Sfx.play_at("meow" if state == WANDER else "purr", d, _rng.randf_range(0.9, 1.4) * (0.7 if is_boss else 1.0), 18.0)


func _look_for_kids() -> void:
	var best: Actor = null
	var best_d := 1e9
	for a in stage.actors:
		var o: Actor = a
		if o.stun > 0.0 or o.invuln > 0.0 or o.power == "ghost":
			continue
		var d := o.global_position.distance_to(global_position)
		var s := sight * (1.4 if o.carrying else 1.0)
		if d > s or not _in_territory(o.global_position, 1.0):
			continue
		# a narrow cone ahead, or anything very close
		var to := (o.global_position - global_position).normalized()
		var fwd := Vector3(sin(rotation.y), 0, cos(rotation.y))
		if d > 3.5 and fwd.dot(to) < -0.2:
			continue
		if not stage.nav.line_clear(global_position, o.global_position):
			continue
		if o.is_player:
			d *= 0.8  # slight preference for the player: it is the player's game
		if d < best_d:
			best_d = d
			best = o
	if best:
		spot(best)


func _in_territory(p: Vector3, extra: float) -> bool:
	return territory.grow(extra).has_point(Vector2(p.x, p.z))


func spot(a: Actor, call_pack := true) -> void:
	if state == CHASE or state == STUNNED or state == SCARED:
		return
	target = a
	state = ALERT
	_t = 0.45 if not is_boss else 0.3
	_bang.visible = true
	_bang.scale = Vector3.ONE * 0.2
	var tw := _bang.create_tween()
	tw.tween_property(_bang, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if a.is_player:
		Sfx.play("spotted", 1.0, -2.0)
	_spot_sound(a, call_pack)
	stage.on_spotted(self, a)


func _spot_sound(a: Actor, call_pack: bool) -> void:
	var d := stage.dist_to_listener(global_position)
	if kind == "wolf" or kind == "koga":
		Sfx.play_at("howl" if call_pack else "bark", d, _rng.randf_range(0.9, 1.1) * (0.8 if is_boss else 1.0), 40.0)
		if call_pack:
			# the pack answers the howl
			for c in stage.chasers:
				var o: Chaser = c
				if o != self and o.global_position.distance_to(global_position) < 16.0 and o.state != SLEEP:
					o.spot(a, false)
	else:
		Sfx.play_at("meow_angry" if _rng.randf() < 0.6 else "hiss", d, _rng.randf_range(0.9, 1.2) * (0.7 if is_boss else 1.0), 30.0)


func _do_chase(dt: float) -> float:
	_chase_t += dt
	if not is_instance_valid(target) or target.stun > 0.0 or target.invuln > 0.0 or target.power == "ghost":
		_give_up()
		return 0.0
	var tp := target.global_position
	# gives up when the kid is far enough from home, or after a long chase
	if not _in_territory(tp, leash) or _chase_t > 14.0 + (6.0 if is_boss else 0.0):
		_give_up()
		return 0.0
	var d := Vector2(tp.x - global_position.x, tp.z - global_position.z).length()
	if d < radius + 0.55 and absf(tp.y - global_position.y) < 1.4:
		_pounce()
		return 0.0
	var spd := speed * (1.0 if target.carrying else 0.92)
	if stage.nav.line_clear(global_position, tp):
		_path = PackedVector3Array()
		return _move_toward(tp, dt, spd)
	if _path.is_empty() or _path_t <= 0.0:
		_path_t = 0.35
		_path = stage.nav.path(global_position, tp)
	return _follow(dt, spd)


func _pounce() -> void:
	var a := target
	if a.knock(global_position, 1.1 if not is_boss else 1.5, 1.2, true):
		var d := stage.dist_to_listener(global_position)
		if kind == "wolf" or kind == "koga":
			Sfx.play_at("bark", d, 0.9)
		else:
			Sfx.play_at("meow_angry", d, 1.2)
		Fx.ring(stage, global_position, Color(1, 0.6, 0.3, 0.7), 2.5, 0.3)
	state = COOLDOWN
	_t = 1.6
	target = null
	_bang.visible = false


func _give_up() -> void:
	state = RETURN
	_t = 14.0
	target = null
	_path = PackedVector3Array()
	_bang.visible = false


## Walks along the current path. Returns the speed actually moved.
func _follow(dt: float, spd: float) -> float:
	if _path.is_empty():
		return 0.0
	var next: Vector3 = _path[0]
	if Vector2(next.x - global_position.x, next.z - global_position.z).length() < 0.4:
		_path.remove_at(0)
		if _path.is_empty():
			return 0.0
		next = _path[0]
	return _move_toward(next, dt, spd)


func _move_toward(p: Vector3, dt: float, spd: float) -> float:
	var d := Vector3(p.x - global_position.x, 0, p.z - global_position.z)
	if d.length() < 0.05:
		return 0.0
	var step := d.normalized() * minf(spd * dt, d.length())
	# keep a little distance from the other animals so they don't stack up
	for c in stage.chasers:
		var o: Chaser = c
		if o != self:
			var away := global_position - o.global_position
			away.y = 0
			var l := away.length()
			if l < radius + o.radius and l > 0.01:
				step += away / l * dt * 2.0
	var np := global_position + step
	if stage.nav.is_free(np) or not stage.nav.is_free(global_position):
		global_position = Vector3(np.x, 0, np.z)
	_face(p, dt * 12.0)
	return spd


func _face(p: Vector3, rate: float) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), clampf(rate, 0.0, 1.0))


func _slide(dt: float) -> void:
	_vel = _vel.move_toward(Vector3.ZERO, dt * 16.0)
	var np := global_position + _vel * dt
	if stage.nav.is_free(np):
		global_position = np


# ------------------------------------------------------------------ reactions

## Bonked by a bat, shoved or sneezed on.
func stun_hit(from: Vector3, t: float, push := 1.0) -> void:
	if state == SLEEP:
		_animate(0.0, 0.0, "walk")
	var away := global_position - from
	away.y = 0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	_vel = away * 9.0 * push / (2.0 if is_boss else 1.0)
	state = STUNNED
	_t = t * (0.6 if is_boss else 1.0)
	target = null
	_bang.visible = false
	Fx.stars(_body(), 1.2, _t)
	var d := stage.dist_to_listener(global_position)
	Sfx.play_at("yelp" if kind == "wolf" or kind == "koga" else "hiss", d, _rng.randf_range(1.0, 1.3))


func snare(t: float) -> void:
	state = STUNNED
	_vel = Vector3.ZERO
	_t = t
	target = null
	_bang.visible = false
	Fx.stars(_body(), 1.2, t)


## Runs away from a point (Silvan's tantrum).
func scare(from: Vector3, t: float) -> void:
	state = SCARED
	_scare_from = from
	_t = t * (0.6 if is_boss else 1.0)
	target = null
	_bang.visible = false
	Fx.float_text(stage, global_position + Vector3.UP * 1.5, "!?", Color("#9ad1ff"), 80, 0.8, 0.8)


## Heard a noise (a sneeze): sleepers wake, wanderers turn to look.
func hear(p: Vector3) -> void:
	if state == SLEEP:
		wake()
	if state == WANDER:
		_face(p, 1.0)
		_look_for_kids()


func wake() -> void:
	if state != SLEEP:
		return
	state = WANDER
	_t = 0.0
	Fx.float_text(stage, global_position + Vector3.UP * 1.3, "?", Color.WHITE, 90, 0.7, 0.6)
	_look_for_kids()
