class_name Showcase
extends SubViewportContainer
## A small 3D stage in a menu: shows brick figures (and optionally meats and a cat) on a
## turntable with their idle bounce. Used by the title and the kid select screens.

var spin_speed := 0.4
var cam_dist := 5.2
var cam_height := 1.4
var bg_top := Color("#3b8fe8")
var bg_bottom := Color("#bfe3ff")
var _vp: SubViewport
var _pivot: Node3D
var _figures: Array[Figure] = []
var _t := 0.0
var _pop := 0.0
var _cam: Camera3D


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.audio_listener_enable_3d = false
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = bg_top
	sm.sky_horizon_color = bg_bottom
	sm.ground_horizon_color = bg_bottom
	sm.ground_bottom_color = Color("#2f8f3a")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.ambient_light_sky_contribution = 0.6
	env.ambient_light_color = bg_top.lerp(Color.WHITE, 0.5)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.2
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 30, 0)
	light.shadow_enabled = true
	light.light_energy = 1.0
	_vp.add_child(light)
	var base := LegoMesh.new()
	base.cylinder(LegoMesh.key(Color("#58b947")), Transform3D(Basis(), Vector3(0, -0.15, 0)), 2.6, 0.3, 32)
	base.studs_on(LegoMesh.key(Color("#58b947")), Transform3D(Basis(), Vector3(0, 0.0, 0)), 3.0, 3.0, 0.5)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_pivot.add_child(base.to_instance())
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_vp.add_child(_cam)
	_place_cam()


func _place_cam() -> void:
	_cam.position = Vector3(0, cam_height + 0.6, cam_dist)
	_cam.look_at(Vector3(0, cam_height * 0.6, 0), Vector3.UP)


## Replaces what stands on the turntable. looks: array of Figure looks, placed side by side.
func show_figures(looks: Array, pop := true) -> void:
	for f in _figures:
		f.queue_free()
	_figures.clear()
	var n := looks.size()
	for i in n:
		var f := Figure.new()
		f.build(looks[i])
		f.position = Vector3((i - (n - 1) * 0.5) * 1.3, 0, 0)
		_pivot.add_child(f)
		_figures.append(f)
	if pop:
		_pop = 1.0


func add_prop(node: Node3D, pos: Vector3) -> void:
	_pivot.add_child(node)
	node.position = pos


func _process(dt: float) -> void:
	if _pivot == null:
		return
	_t += dt
	_pivot.rotation.y = sin(_t * spin_speed) * 0.6 if spin_speed < 1.0 else _t * (spin_speed - 1.0)
	_pop = maxf(_pop - dt * 3.0, 0.0)
	_pivot.scale = Vector3.ONE * (1.0 + 0.12 * sin(_pop * PI))
	for i in _figures.size():
		var f := _figures[i]
		f.animate(dt, 0.0, true, false)
		f.position.y = absf(sin(_t * 3.0 + i)) * 0.06
		f.arm_r.rotation.x = -0.4 + sin(_t * 2.0 + i) * 0.4
