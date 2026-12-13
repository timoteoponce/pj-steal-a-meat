class_name PowerUp
extends Node3D
## A Super: a glowing 2x2 brick that pops up somewhere at random, spins, and gives its power
## (see Catalog.POWERS) to the first kid who touches it, players and CPU kids alike.

const LIFETIME := 30.0
const REACH := 1.5

var stage: Stage
var kind := "speed"
var _model: MeshInstance3D
var _t := 0.0
var _life := LIFETIME


func setup(st: Stage, k: String, pos: Vector3) -> void:
	stage = st
	kind = k
	position = pos
	var def: Dictionary = Catalog.POWERS[k]
	var col: Color = def["color"]
	var lm := LegoMesh.new()
	lm.box(LegoMesh.key(col), Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(0.8, 0.48, 0.8), true)
	lm.box(LegoMesh.glow(col.lightened(0.3)), Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(0.6, 0.5, 0.6))
	lm.box(LegoMesh.key(Color.WHITE), Transform3D(Basis(), Vector3(0, -0.3, 0)), Vector3(0.84, 0.1, 0.84))
	_model = MeshInstance3D.new()
	_model.mesh = lm.commit()
	_model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.scale = Vector3.ONE * 1.8
	add_child(_model)
	var icon := Label3D.new()
	icon.text = str(def["icon"])
	icon.font = UI.font()
	icon.font_size = 72
	icon.pixel_size = 0.006
	icon.outline_size = 14
	icon.modulate = Color.WHITE
	icon.outline_modulate = col.darkened(0.5)
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.no_depth_test = true
	icon.position.y = 0.05
	_model.add_child(icon)
	var name_l := Label3D.new()
	name_l.text = str(def["name"])
	name_l.font = UI.font()
	name_l.font_size = 40
	name_l.pixel_size = 0.006
	name_l.outline_size = 12
	name_l.modulate = col
	name_l.outline_modulate = Color(0.05, 0.06, 0.1)
	name_l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_l.position.y = 1.5
	add_child(name_l)
	Fx.ring(stage, pos, col, 3.0, 0.5)
	Fx.burst(stage, pos + Vector3.UP, [col, Color.WHITE], 10, 4.0)


func _process(dt: float) -> void:
	_t += dt
	_life -= dt
	_model.rotation.y += dt * 2.2
	_model.position.y = 0.9 + sin(_t * 3.0) * 0.18
	visible = _life > 4.0 or fmod(_life, 0.3) < 0.2
	if _life <= 0.0:
		stage.power_gone(self)
		return
	for a in stage.actors:
		var o: Actor = a
		if o.stun > 0.0:
			continue
		var d := Vector2(o.global_position.x - global_position.x, o.global_position.z - global_position.z).length()
		if d < REACH and absf(o.global_position.y - global_position.y) < 2.0:
			stage.power_taken(self, o)
			return
