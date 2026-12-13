class_name Brain
extends RefCounted
## CPU controller for a kid: picks a meat (in the house, or in someone's pen), walks there on the
## nav grid, steals it, runs home, and swings the bat at animals or carriers that get close.
## The same brain plays the player in --autoplay/--demo runs (it also collects money and shops).

var actor: Actor
var stage: Stage
var autopilot := false
var state := "pick"
var target_meat: Meat
var target_pen: Pen
var _path := PackedVector3Array()
var _path_t := 0.0
var _goal := Vector3.ZERO
var _think := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _fight: Actor
var _fight_t := 0.0
var _rest_t := 0.0
var _rng := RandomNumberGenerator.new()


func _init(a: Actor, st: Stage, auto := false) -> void:
	actor = a
	stage = st
	autopilot = auto
	_rng.randomize()
	_rest_t = _rng.randf_range(0.5, 3.0) if not auto else 0.2


func update(dt: float) -> void:
	_think -= dt
	_path_t -= dt
	actor.move_dir = Vector3.ZERO
	if actor.stun > 0.0:
		_path = PackedVector3Array()
		return
	if _rest_t > 0.0:
		_rest_t -= dt
		return
	_defend()
	if actor.carrying:
		state = "home"
		target_meat = null
		target_pen = null
	match state:
		"pick":
			_pick()
		"meat":
			if not is_instance_valid(target_meat) or not target_meat.available():
				state = "pick"
				return
			_goto(target_meat.global_position, dt)
			if _flat_dist(target_meat.global_position) < 1.6:
				actor.move_dir = Vector3.ZERO
				stage.bot_steal(actor, dt, target_meat, null)
		"raid":
			if not is_instance_valid(target_pen) or not target_pen.has_stealable():
				state = "pick"
				return
			var i := target_pen.stealable_at(actor.global_position, 50.0)
			if i < 0:
				state = "pick"
				return
			var p := target_pen.slot_world(i) + Vector3(0, 0, -1.2)
			_goto(p, dt)
			if _flat_dist(p) < 1.4:
				actor.move_dir = Vector3.ZERO
				stage.bot_steal(actor, dt, null, target_pen)
		"home":
			if not actor.carrying:
				state = "pick"
				_rest_t = _rng.randf_range(0.5, 2.5) if not autopilot else 0.1
				return
			_goto(actor.pen.center(), dt)
		"collect":
			_goto(actor.pen.collect_pad_position(), dt)
			if float(Save.prof(actor.slot)["bank"]) < 1.0:
				state = "shop" if autopilot else "pick"
		"shop":
			_goto(stage.shop_position(), dt)
			if _flat_dist(stage.shop_position()) < 2.5:
				stage.auto_shop(actor)
				state = "pick"
		"fight":
			_fight_t -= dt
			if not is_instance_valid(_fight) or _fight_t <= 0.0 or _fight.carrying == null:
				state = "pick"
				return
			_goto(_fight.global_position, dt)
			if _flat_dist(_fight.global_position) < 2.0:
				actor.want_bat = true
	_unstick(dt)


func _pick() -> void:
	if _think > 0.0:
		return
	_think = 0.4
	_path = PackedVector3Array()
	if autopilot and float(Save.prof(actor.slot)["bank"]) >= 30.0:
		state = "collect"
		return
	var sl := actor.slot
	if autopilot and Save.coins(sl) >= Catalog.upgrade_cost("speed", Save.level("speed", sl)) and Save.level("speed", sl) < 12:
		state = "shop"
		return
	# sometimes raid another pen (CPU kids only; the autopilot steals from the house)
	if not autopilot and _rng.randf() < 0.25:
		var pens: Array = stage.pens.filter(func(p): return p != actor.pen and p.has_stealable())
		if not pens.is_empty():
			target_pen = pens[_rng.randi() % pens.size()]
			state = "raid"
			return
	var best: Meat = null
	var best_score := -1e9
	for m in stage.meats:
		var meat: Meat = m
		if not meat.available():
			continue
		var d := _flat_dist(meat.global_position)
		var score := meat.value() * 2.0 - d
		if not autopilot:
			score += _rng.randf_range(-15.0, 15.0)
		if score > best_score:
			best_score = score
			best = meat
	if best:
		target_meat = best
		state = "meat"


## Bat animals that are about to catch us, and (CPU kids) go after the player when they carry meat.
func _defend() -> void:
	if actor.bat_cd <= 0.0:
		for c in stage.chasers:
			var ch: Chaser = c
			if ch.is_chasing(actor) and _flat_dist(ch.global_position) < 2.6 + ch.radius:
				var d := ch.global_position - actor.global_position
				actor.rotation.y = atan2(d.x, d.z)
				actor.want_bat = true
				if actor.carrying and actor.traps() > 0 and _rng.randf() < 0.3:
					actor.want_trap = true
				return
	if autopilot or state == "fight" or actor.carrying:
		return
	for a in stage.actors:
		var o: Actor = a
		if not actor.teammate(o) and o.carrying and _flat_dist(o.global_position) < 7.0 and _rng.randf() < 0.01:
			_fight = o
			_fight_t = 4.0
			state = "fight"
			return


func _goto(p: Vector3, _dt: float) -> void:
	if _path.is_empty() or _path_t <= 0.0 or p.distance_to(_goal) > 2.0:
		_path_t = 0.6
		_goal = p
		_path = stage.nav.path(actor.global_position, p)
		if _path.is_empty():
			_path.append(Vector3(p.x, 0, p.z))
	while _path.size() > 1 and _flat_dist(_path[0]) < 0.8:
		_path.remove_at(0)
	var next: Vector3 = _path[0]
	var d := Vector3(next.x - actor.global_position.x, 0, next.z - actor.global_position.z)
	actor.move_dir = d.normalized() if d.length() > 0.2 else Vector3.ZERO


func _unstick(dt: float) -> void:
	if actor.move_dir.length() < 0.1:
		_stuck_t = 0.0
		_last_pos = actor.global_position
		return
	_stuck_t += dt
	if _stuck_t > 0.8:
		if actor.global_position.distance_to(_last_pos) < 0.6:
			actor.want_jump = true
			_path = PackedVector3Array()
		_stuck_t = 0.0
		_last_pos = actor.global_position


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - actor.global_position.x, p.z - actor.global_position.z).length()
