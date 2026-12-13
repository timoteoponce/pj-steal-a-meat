class_name Fx
extends RefCounted
## One-shot visual effects: brick bursts, dust puffs, coin fountains, stun stars, shockwave rings
## and floating text. All of them free themselves.

static var _brick_mesh: ArrayMesh
static var _puff_mesh: ArrayMesh
static var _coin_mesh: ArrayMesh
static var _ring_mat: StandardMaterial3D


static func _vc_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.3
	return m


## A real little brick piece as a particle mesh. Its color comes from the particle (vertex color).
static func piece(kind: String) -> ArrayMesh:
	return _piece(kind)


static func _piece(kind: String) -> ArrayMesh:
	var k := "fx_vc_" + kind
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.25
	m.metallic_specular = 0.8
	if kind == "coin":
		m.albedo_color = Color(1.0, 0.82, 0.25)
		m.metallic = 0.7
		m.emission_enabled = true
		m.emission = Color(0.5, 0.35, 0.0)
	LegoMesh.register(k, m)
	var lm := LegoMesh.new()
	match kind:
		"brick":  # 1x2 brick
			lm.box(k, Transform3D(), Vector3(0.16, 0.12, 0.32), true, 0.16)
		"plate":  # 1x1 round plate
			lm.cylinder(k, Transform3D(), 0.09, 0.05, 10)
			lm.cylinder(k, Transform3D(Basis(), Vector3(0, 0.04, 0)), 0.055, 0.035, 8)
		"coin":  # gold 1x1 round tile with a stud: a brick coin
			lm.cylinder(k, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), 0.15, 0.05, 14)
			lm.cylinder(k, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.04)), 0.08, 0.04, 10)
	return lm.commit()


static func _gradient(colors: Array) -> Gradient:
	var cols := colors.duplicate()
	if cols.size() < 2:
		cols.append(cols[0] if cols.size() > 0 else Color.WHITE)
	var offs := PackedFloat32Array()
	var pc := PackedColorArray()
	for i in cols.size():
		offs.append(float(i) / (cols.size() - 1))
		pc.append(cols[i])
	var g := Gradient.new()
	g.offsets = offs
	g.colors = pc
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	return g


static func _spawn(parent: Node, p: CPUParticles3D, pos: Vector3) -> void:
	if parent == null or not parent.is_inside_tree():
		p.free()
		return
	p.one_shot = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


## Little bricks flying out (pick-ups, hatching, breaking).
static func burst(parent: Node, pos: Vector3, colors: Array, amount := 16, speed := 7.0) -> void:
	if _brick_mesh == null:
		_brick_mesh = _piece("brick")
	var p := CPUParticles3D.new()
	p.mesh = _brick_mesh
	p.amount = amount
	p.explosiveness = 0.95
	p.lifetime = 1.0
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -25, 0)
	p.angular_velocity_min = -540
	p.angular_velocity_max = 540
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.color_initial_ramp = _gradient(colors)
	_spawn(parent, p, pos)
	Sfx.play("clack", randf_range(0.9, 1.2), -6.0)


## Soft dust puffs at the feet (running, landing, being knocked down).
static func dust(parent: Node, pos: Vector3, amount := 6, col := Color(0.92, 0.88, 0.8, 0.8), size := 1.0) -> void:
	if _puff_mesh == null:
		_puff_mesh = _piece("plate")
	var p := CPUParticles3D.new()
	p.mesh = _puff_mesh
	p.amount = amount
	p.explosiveness = 0.9
	p.lifetime = 0.6
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -6.0, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.angular_velocity_min = -360
	p.angular_velocity_max = 360
	p.scale_amount_min = 0.8 * size
	p.scale_amount_max = 1.4 * size
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(0.6, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var solid := Color(col.r, col.g, col.b, 1.0)
	p.color_initial_ramp = _gradient([solid, solid.darkened(0.08), solid.lightened(0.1)])
	_spawn(parent, p, pos)


## Coins popping out of the collect pad / a hatched buddy.
static func coins(parent: Node, pos: Vector3, amount := 12) -> void:
	if _coin_mesh == null:
		_coin_mesh = _piece("coin")
	var p := CPUParticles3D.new()
	p.mesh = _coin_mesh
	p.amount = amount
	p.explosiveness = 0.8
	p.lifetime = 1.1
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3(0, -22, 0)
	p.angular_velocity_min = -720
	p.angular_velocity_max = 720
	_spawn(parent, p, pos)


## Expanding flat ring (tantrum, shove, sneeze, pounce landing).
static func ring(parent: Node, pos: Vector3, col: Color, radius := 5.0, dur := 0.45) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 6
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos + Vector3(0, 0.15, 0)
	mi.scale = Vector3(0.3, 1.0, 0.3)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(mi.queue_free)


## Rising, fading 3D text ("+$12", "CAUGHT!", "!").
static func float_text(parent: Node, pos: Vector3, text: String, col := Color.WHITE, size := 96, dur := 1.2, rise := 1.6) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var l := Label3D.new()
	l.text = text
	l.font = UI.font()
	l.font_size = size
	l.pixel_size = 0.006
	l.outline_size = 22
	l.modulate = col
	l.outline_modulate = Color(0.08, 0.1, 0.14)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 10
	l.outline_render_priority = 9
	parent.add_child(l)
	l.global_position = pos
	l.scale = Vector3.ONE * 0.3
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "global_position", pos + Vector3(0, rise, 0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.25)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.25)
	tw.tween_callback(l.queue_free)


## Spinning stars over a stunned head. Returns the node so the caller can free it early.
static func stars(parent: Node3D, height: float, dur: float) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0, height, 0)
	parent.add_child(root)
	for i in 4:
		var l := Label3D.new()
		l.text = "★"
		l.font_size = 64
		l.pixel_size = 0.005
		l.modulate = Color("#ffe14a")
		l.outline_size = 10
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		var a := TAU * i / 4.0
		l.position = Vector3(cos(a) * 0.45, 0, sin(a) * 0.45)
		root.add_child(l)
	var tw := root.create_tween()
	tw.tween_property(root, "rotation:y", TAU * dur * 1.5, dur)
	tw.tween_callback(root.queue_free)
	return root
