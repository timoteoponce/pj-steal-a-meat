class_name Trap
extends Node3D
## A bear trap on the floor. The first animal or other kid that steps on it is stuck for a while.

const SNARE_TIME := 4.0
const LIFETIME := 40.0

var stage: Stage
var owner_actor: Actor
var _t := 0.0
var _arm_t := 0.4
var _jaws: Array[Node3D] = []
var _sprung := false


func setup(st: Stage, who: Actor, pos: Vector3) -> void:
	stage = st
	owner_actor = who
	position = Vector3(pos.x, 0.02, pos.z)
	var lm := LegoMesh.new()
	lm.cylinder("chrome", Transform3D(Basis(), Vector3(0, 0.04, 0)), 0.55, 0.06, 16)
	lm.cylinder(LegoMesh.key(Color("#c0392b")), Transform3D(Basis(), Vector3(0, 0.09, 0)), 0.18, 0.06, 10)
	add_child(lm.to_instance())
	for side in [-1.0, 1.0]:
		var jaw := Node3D.new()
		jaw.position = Vector3(0, 0.06, side * 0.5)
		add_child(jaw)
		var jm := LegoMesh.new()
		jm.box("chrome", Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(1.0, 0.05, 0.08))
		for k in 5:
			jm.frustum("chrome", Transform3D(Basis(), Vector3(-0.4 + k * 0.2, 0.07, 0)), 0.04, 0.0, 0.12, 4)
		jaw.add_child(jm.to_instance())
		jaw.rotation.x = side * 1.3
		_jaws.append(jaw)
	Sfx.play_at("trap_set", stage.dist_to_listener(pos))


func _process(dt: float) -> void:
	_t += dt
	if _sprung:
		return
	_arm_t -= dt
	if _t > LIFETIME:
		queue_free()
		return
	if _arm_t > 0.0:
		return
	for c in stage.chasers:
		var ch: Chaser = c
		if ch.global_position.distance_to(global_position) < 0.7 + ch.radius * 0.5:
			ch.snare(SNARE_TIME * (0.6 if ch.is_boss else 1.0))
			_spring()
			return
	for a in stage.actors:
		var o: Actor = a
		if not (owner_actor != null and owner_actor.teammate(o)) and o.stun <= 0.0 and o.global_position.distance_to(global_position) < 0.8:
			stage.drop_meat(o, Vector3.ZERO)
			o.snare(SNARE_TIME * 0.7)
			if o.is_player:
				stage.hud_of(o).message("SNAP! You stepped in a trap!", Color("#ff7a59"), 1.6)
			_spring()
			return


func _spring() -> void:
	_sprung = true
	Sfx.play_at("snap", stage.dist_to_listener(global_position))
	Fx.burst(stage, global_position + Vector3.UP * 0.3, [Color("#c9ced6"), Color("#ffe14a")], 8, 4.0)
	for j in _jaws:
		var tw := j.create_tween()
		tw.tween_property(j, "rotation:x", 0.0, 0.06)
	var tw2 := create_tween()
	tw2.tween_interval(SNARE_TIME)
	tw2.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.3)
	tw2.tween_callback(queue_free)
