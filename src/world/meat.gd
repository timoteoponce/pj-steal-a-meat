class_name Meat
extends Node3D
## A piece of meat in the world: on its plate in the house ("spot"), lying on the ground after
## someone dropped it ("ground"), or held over a kid's head ("carried"). Rare ones shine a beam.

const GROUND_TIME := 12.0

var stage: Stage
var meat_id := "sausage"
var size := 1.0
var state := "spot"
var spot_index := -1
var home_pos := Vector3.ZERO
var from_pen: Pen = null  # set when it was stolen out of a pen
var holder: Actor = null
var _model: Node3D
var _beam: MeshInstance3D
var _label: Label3D
var _t := 0.0
var _ground_t := 0.0
var _vel := Vector3.ZERO


func setup(st: Stage, id: String, sz: float, pos: Vector3, spot := -1) -> void:
	stage = st
	meat_id = id
	size = sz
	spot_index = spot
	home_pos = pos
	position = pos
	_model = MeatModel.build(id, 0.9 + 0.35 * sz)
	add_child(_model)
	var rarity: int = int(Catalog.meat(id)["rarity"])
	var rc: Color = Catalog.RARITY_COLORS[rarity]
	if rarity >= 2:
		_beam = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.25 + rarity * 0.06
		cm.bottom_radius = 0.45 + rarity * 0.06
		cm.height = 10.0 + rarity * 4.0
		cm.cap_top = false
		cm.cap_bottom = false
		cm.radial_segments = 12
		_beam.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(rc.r, rc.g, rc.b, 0.22)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_beam.material_override = m
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam.position.y = cm.height * 0.5 - 0.3
		add_child(_beam)
	_label = Label3D.new()
	_label.font = UI.font()
	_label.text = "%s%s\n%s/s" % [Catalog.size_word(sz), Catalog.meat(id)["name"], Catalog.money(Catalog.income(id, sz))]
	_label.font_size = 40
	_label.pixel_size = 0.0055
	_label.outline_size = 12
	_label.modulate = rc
	_label.outline_modulate = Color(0.05, 0.06, 0.1)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 0.75 + 0.2 * sz
	_label.visible = false
	add_child(_label)


func rarity() -> int:
	return int(Catalog.meat(meat_id)["rarity"])


func value() -> float:
	return Catalog.income(meat_id, size)


func available() -> bool:
	return state == "spot" or state == "ground"


func describe() -> String:
	return "%s%s" % [Catalog.size_word(size), Catalog.meat(meat_id)["name"]]


func _process(dt: float) -> void:
	_t += dt
	match state:
		"spot":
			_model.rotation.y += dt * 1.2
			_model.position.y = 0.15 + sin(_t * 2.5) * 0.06
		"ground":
			_ground_t -= dt
			_vel.y -= 25.0 * dt
			var np := position + _vel * dt
			if np.y <= 0.25:
				np.y = 0.25
				_vel = Vector3.ZERO
			position = np
			_model.rotation.y += dt * 0.6
			# blink when about to return
			visible = _ground_t > 3.0 or fmod(_ground_t, 0.3) < 0.2
			if _ground_t <= 0.0:
				stage.meat_expired(self)
		"carried":
			_model.rotation.y = 0.0
			_model.position.y = sin(_t * 8.0) * 0.03
	if _beam:
		_beam.visible = state != "carried" or rarity() >= 4
	if _label:
		var near := state != "carried" and stage.player and stage.player.global_position.distance_to(global_position) < 7.0
		_label.visible = near or (state != "carried" and rarity() >= 3)


func attach_to(a: Actor) -> void:
	holder = a
	state = "carried"
	visible = true
	if get_parent():
		get_parent().remove_child(self)
	a.figure.carry_point.add_child(self)
	position = Vector3.ZERO
	rotation = Vector3.ZERO


func drop(pos: Vector3, push: Vector3) -> void:
	holder = null
	state = "ground"
	_ground_t = GROUND_TIME
	var parent := get_parent()
	if parent:
		parent.remove_child(self)
	stage.add_child(self)
	global_position = pos
	rotation = Vector3.ZERO
	_vel = push * 4.0 + Vector3.UP * 6.0
