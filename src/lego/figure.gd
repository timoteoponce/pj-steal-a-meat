class_name Figure
extends Node3D
## A brick minifigure built from code: legs, hips, tapered torso, arms with C-hands, a round head
## with a stud and a drawn-on face, plus per-kid hair. Each limb is its own mesh on a pivot so it
## can swing. Feet are at y = 0; total height is about 1.8 * look.height.
##
## look: {skin, hair, shirt, pants, shoes, style ("curly"|"blond"|"baby"|"cap"), face
##        ("grin"|"angry"|"sniffly"|"smile"|"furious"), number, height, head_scale}

var look := {}
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var torso: Node3D
var head: Node3D
var carry_point: Node3D
var bat: Node3D
var _phase := 0.0
var _swing := 0.0  # bat swing timer (counts down)
var _special := 0.0
var _special_kind := ""
var _bob := 0.0
var _acc := 0.0

## Poses advance in steps, like the stop-motion look of the brick movies (Settings can turn it off).
const STOP_MOTION_STEP := 1.0 / 15.0
static var stop_motion := true

const LEG_H := 0.62
const HIP_H := 0.12
const TORSO_H := 0.62


static func look_for_kid(id: String) -> Dictionary:
	var k: Dictionary = Catalog.kid(id)
	var style: String = {"ulises": "curly", "charlie": "blond", "silvan": "baby"}.get(id, "cap")
	var face: String = {"ulises": "grin", "charlie": "sniffly", "silvan": "angry"}.get(id, "smile")
	return {
		"skin": k["skin"], "hair": k["hair"], "shirt": k["shirt"], "pants": k["pants"], "shoes": k["shoes"],
		"style": style, "face": face, "number": k["number"], "height": k["height"],
		"head_scale": 1.3 if id == "silvan" else 1.0, "kid": id,
	}


static func look_for_rival(i: int) -> Dictionary:
	var cols: Array = Catalog.RIVAL_COLORS
	var skins := [Color("#f2c9a0"), Color("#8d5a3b"), Color("#e0ac7e"), Color("#ffd23d"), Color("#c68b5e")]
	return {
		"skin": skins[i % skins.size()], "hair": [Color("#3a2416"), Color("#111111"), Color("#d9a441"), Color("#8b2d1a")][i % 4],
		"shirt": cols[i % cols.size()], "pants": Color("#2b2f3a"), "shoes": Color("#151515"),
		"style": "cap", "face": "smile", "number": "", "height": 1.0, "head_scale": 1.0,
		"cap": cols[(i + 2) % cols.size()],
	}


func build(l: Dictionary) -> void:
	look = l
	for c in get_children():
		c.queue_free()
	var hgt: float = float(l.get("height", 1.0))
	var leg_h := LEG_H * hgt
	var torso_h := TORSO_H * (0.85 + hgt * 0.15)
	var skin := LegoMesh.key(l["skin"])
	var shirt := LegoMesh.key(l["shirt"])
	var pants := LegoMesh.key(l["pants"])
	var shoes := LegoMesh.key(l["shoes"])
	var hip_y := leg_h + HIP_H
	# legs (pivot at hip): classic minifig legs, one block each with the foot moulded on,
	# a small dark gap between them and the hip piece with its axle stubs on top
	leg_l = _limb(Vector3(-0.145, leg_h, 0))
	leg_r = _limb(Vector3(0.145, leg_h, 0))
	for leg in [leg_l, leg_r]:
		var lm := LegoMesh.new()
		lm.box(pants, _at(0, -leg_h * 0.47, -0.01), Vector3(0.27, leg_h * 0.94, 0.28))
		lm.box(shoes, _at(0, -leg_h + 0.055, 0.03), Vector3(0.27, 0.11, 0.34))
		lm.cylinder(pants, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(0, -0.02, 0)), 0.06, 0.27, 10)
		leg.add_child(lm.to_instance())
	# hips + torso
	torso = Node3D.new()
	torso.position = Vector3(0, hip_y, 0)
	add_child(torso)
	var tm := LegoMesh.new()
	tm.box(pants, _at(0, -HIP_H * 0.5, 0), Vector3(0.58, HIP_H, 0.28))
	tm.box(LegoMesh.key(Color(l["pants"]).darkened(0.35)), _at(0, -HIP_H - 0.02, 0), Vector3(0.03, 0.05, 0.26))  # crotch seam
	tm.taper_box(shirt, _at(0, torso_h * 0.5, 0), 0.62, 0.44, torso_h, 0.3)
	tm.cylinder(shirt, _at(0, torso_h + 0.035, 0), 0.09, 0.07, 12)  # neck stud
	_torso_print(tm, l, torso_h)
	if l.get("style", "") == "baby":
		# diaper bulge
		tm.sphere(LegoMesh.key(Color("#f4f4f4")), Transform3D(Basis().scaled(Vector3(1.0, 0.6, 0.8)), Vector3(0, -0.02, 0)), 0.32, 5, 10)
	torso.add_child(tm.to_instance())
	if str(l.get("number", "")) != "":
		for side in [1, -1]:
			var lab := Label3D.new()
			lab.text = str(l["number"])
			lab.font = UI.font()
			lab.font_size = 64
			lab.pixel_size = 0.004
			lab.outline_size = 12
			lab.modulate = Color.WHITE
			lab.outline_modulate = Color(l["shirt"]).darkened(0.5)
			lab.position = Vector3(0, torso_h * 0.45, 0.156 * side)
			if side < 0:
				lab.rotation.y = PI
			lab.double_sided = false
			torso.add_child(lab)
	# arms (pivot at the shoulder ball): upper arm angled out, forearm bent forward, then the
	# wrist and the iconic C-shaped claw hand
	arm_l = _limb(Vector3(-0.27, hip_y + torso_h - 0.09, 0))
	arm_r = _limb(Vector3(0.27, hip_y + torso_h - 0.09, 0))
	var bare_arms: bool = l.get("style", "") == "blond"
	for arm in [arm_l, arm_r]:
		var side := -1.0 if arm == arm_l else 1.0
		var am := LegoMesh.new()
		var sleeve := skin if bare_arms else shirt
		am.sphere(shirt, _at(0, 0, 0), 0.09, 4, 10)
		am.cylinder(sleeve, Transform3D(Basis(Vector3(0, 0, 1), side * 0.16), Vector3(side * 0.035, -0.17, 0)), 0.08, 0.3, 10)
		am.cylinder(sleeve, Transform3D(Basis(Vector3.RIGHT, -0.55) * Basis(Vector3(0, 0, 1), side * 0.16), Vector3(side * 0.065, -0.37, 0.06)), 0.078, 0.2, 10)
		am.cylinder(skin, Transform3D(Basis(Vector3.RIGHT, -0.9), Vector3(side * 0.07, -0.47, 0.13)), 0.045, 0.08, 8)
		_claw(am, skin, Vector3(side * 0.07, -0.53, 0.18))
		arm.add_child(am.to_instance())
	# head: cylinder with rounded rims and the open stud on top
	var hs: float = float(l.get("head_scale", 1.0))
	head = Node3D.new()
	head.position = Vector3(0, hip_y + torso_h + 0.07, 0)
	head.scale = Vector3.ONE * hs
	add_child(head)
	var hm := LegoMesh.new()
	hm.cylinder(skin, _at(0, 0.22, 0), 0.21, 0.36, 20, false, false)
	hm.frustum(skin, _at(0, 0.42, 0), 0.21, 0.18, 0.04, 20)
	hm.frustum(skin, _at(0, 0.02, 0), 0.18, 0.21, 0.04, 20)
	hm.cylinder(skin, _at(0, 0.48, 0), 0.115, 0.08, 14)
	hm.cylinder(LegoMesh.key(Color(l["skin"]).darkened(0.25)), _at(0, 0.5, 0), 0.07, 0.05, 12)
	_face(hm, str(l.get("face", "smile")), l)
	_hair(hm, str(l.get("style", "cap")), l)
	head.add_child(hm.to_instance())
	# carry point above head; bat in the right hand (hidden until swung)
	carry_point = Node3D.new()
	carry_point.position = Vector3(0, hip_y + torso_h + 0.08 + 0.5 * hs + 0.45, 0)
	add_child(carry_point)
	bat = Node3D.new()
	bat.position = Vector3(0.06, -0.55, 0.05)
	var bm := LegoMesh.new()
	bm.frustum(LegoMesh.key(Color("#c98a4b")), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.45)), 0.05, 0.1, 0.9, 10)
	bm.cylinder(LegoMesh.key(Color("#222222")), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.02)), 0.055, 0.14, 8)
	bat.add_child(bm.to_instance())
	bat.visible = false
	arm_r.add_child(bat)


## The minifig C-hand: an open ring (about 280 degrees) of small segments, facing forward.
func _claw(m: LegoMesh, k: String, c: Vector3) -> void:
	var n := 9
	for i in n:
		var a := deg_to_rad(-50.0 + 280.0 * i / (n - 1))
		var p := c + Vector3(cos(a) * 0.06, sin(a) * 0.06, 0)
		m.box(k, Transform3D(Basis(Vector3.BACK, a), p), Vector3(0.035, 0.05, 0.09))


## Printed details on the torso front, different per kid.
func _torso_print(m: LegoMesh, l: Dictionary, th: float) -> void:
	var z := 0.152
	match str(l.get("kid", "")):
		"ulises":
			# soccer jersey: white collar V and side stripes
			for sx in [-1.0, 1.0]:
				m.box(LegoMesh.key(Color.WHITE), Transform3D(Basis(Vector3.BACK, sx * 0.6), Vector3(sx * 0.05, th - 0.07, z)), Vector3(0.14, 0.03, 0.01))
				m.box(LegoMesh.key(Color.WHITE), Transform3D(Basis(Vector3.BACK, sx * -0.12), Vector3(sx * 0.27, th * 0.45, z - 0.01)), Vector3(0.03, th * 0.85, 0.02))
		"charlie":
			# basketball tank top: trim around the neck and arm holes
			var trim := LegoMesh.key(Color("#1a1a1a"))
			m.box(trim, Transform3D(Basis(), Vector3(0, th - 0.03, z)), Vector3(0.22, 0.03, 0.01))
			for sx in [-1.0, 1.0]:
				m.box(trim, Transform3D(Basis(Vector3.BACK, sx * 0.35), Vector3(sx * 0.18, th - 0.12, z)), Vector3(0.03, 0.2, 0.01))
		"silvan":
			# a little lightning bolt: he is all energy
			var y := LegoMesh.key(Color("#ffd23d"))
			m.box(y, Transform3D(Basis(Vector3.BACK, 0.5), Vector3(0.0, th * 0.62, z)), Vector3(0.05, 0.16, 0.01))
			m.box(y, Transform3D(Basis(Vector3.BACK, 0.5), Vector3(0.03, th * 0.42, z)), Vector3(0.05, 0.16, 0.01))
			m.box(y, Transform3D(Basis(), Vector3(0.015, th * 0.52, z)), Vector3(0.09, 0.03, 0.01))
		_:
			# rivals: a zip and pockets
			var ink := LegoMesh.key(Color(l["shirt"]).darkened(0.4))
			m.box(ink, Transform3D(Basis(), Vector3(0, th * 0.5, z)), Vector3(0.02, th * 0.9, 0.01))
			for sx in [-1.0, 1.0]:
				m.box(ink, Transform3D(Basis(), Vector3(sx * 0.14, th * 0.25, z)), Vector3(0.1, 0.02, 0.01))


func total_height() -> float:
	return carry_point.position.y - 0.45


func _limb(p: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = p
	add_child(n)
	return n


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, z))


func _face(hm: LegoMesh, face: String, l: Dictionary) -> void:
	var ink := LegoMesh.key(Color("#1b1b1b"))
	var white := LegoMesh.key(Color.WHITE)
	var z := 0.215
	# printed oval eyes with a white glint (the classic movie minifig look)
	for sx in [-1.0, 1.0]:
		hm.sphere(ink, Transform3D(Basis().scaled(Vector3(0.8, 1.2, 0.3)), Vector3(sx * 0.075, 0.25, z - 0.008)), 0.036, 4, 10)
		hm.sphere(white, Transform3D(Basis().scaled(Vector3(1, 1, 0.4)), Vector3(sx * 0.075 + 0.01, 0.265, z + 0.002)), 0.011, 3, 6)
	match face:
		"angry":
			for sx in [-1.0, 1.0]:
				hm.box(ink, Transform3D(Basis(Vector3(0, 0, 1), sx * 0.45), Vector3(sx * 0.08, 0.31, z)), Vector3(0.1, 0.025, 0.02))
			hm.box(ink, _at(0, 0.12, z), Vector3(0.12, 0.025, 0.02))
			hm.box(ink, Transform3D(Basis(Vector3(0, 0, 1), 0.5), Vector3(-0.07, 0.135, z)), Vector3(0.04, 0.02, 0.02))
			hm.box(ink, Transform3D(Basis(Vector3(0, 0, 1), -0.5), Vector3(0.07, 0.135, z)), Vector3(0.04, 0.02, 0.02))
			# pacifier
			hm.cylinder(LegoMesh.key(Color("#5ab4ff")), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.1, z + 0.02)), 0.06, 0.02, 10)
			hm.sphere(LegoMesh.key(Color("#ffffff")), _at(0, 0.1, z + 0.045), 0.025, 4, 8)
		"furious":
			# a house owner losing it: steep brows, shouting mouth with teeth and tongue
			for sx in [-1.0, 1.0]:
				hm.box(ink, Transform3D(Basis(Vector3(0, 0, 1), sx * 0.55), Vector3(sx * 0.08, 0.325, z)), Vector3(0.12, 0.03, 0.02))
			hm.sphere(ink, Transform3D(Basis().scaled(Vector3(1.3, 0.9, 0.3)), Vector3(0, 0.115, z - 0.005)), 0.05, 4, 10)
			hm.box(white, _at(0, 0.145, z + 0.006), Vector3(0.09, 0.018, 0.01))
			hm.sphere(LegoMesh.key(Color("#e0504a")), Transform3D(Basis().scaled(Vector3(1.2, 0.6, 0.3)), Vector3(0, 0.095, z + 0.004)), 0.03, 3, 8)
		"sniffly":
			hm.sphere(LegoMesh.key(Color("#e0504a")), _at(0, 0.18, z + 0.01), 0.04, 4, 8)  # red allergy nose
			hm.box(ink, _at(0, 0.11, z), Vector3(0.12, 0.022, 0.02))
			for sx in [-1.0, 1.0]:
				hm.box(ink, Transform3D(Basis(Vector3(0, 0, 1), sx * -0.15), Vector3(sx * 0.075, 0.3, z)), Vector3(0.08, 0.02, 0.02))
		"grin":
			hm.box(ink, _at(0, 0.12, z), Vector3(0.16, 0.05, 0.02))
			hm.box(white, _at(0, 0.13, z + 0.008), Vector3(0.13, 0.02, 0.012))
			for sx in [-1.0, 1.0]:
				hm.box(ink, Transform3D(Basis(Vector3(0, 0, 1), sx * 0.1), Vector3(sx * 0.075, 0.31, z)), Vector3(0.08, 0.022, 0.02))
		_:
			_smile(hm, ink, z, 0.13, 0.07)
			for sx in [-1.0, 1.0]:
				hm.box(ink, Transform3D(Basis(Vector3(0, 0, 1), sx * 0.12), Vector3(sx * 0.075, 0.31, z)), Vector3(0.07, 0.018, 0.02))


## A printed curved smile: small segments along an arc.
func _smile(hm: LegoMesh, ink: String, z: float, y: float, w: float) -> void:
	var n := 7
	for i in n:
		var t := float(i) / (n - 1) * 2.0 - 1.0
		var a := t * 1.0
		hm.box(ink, Transform3D(Basis(Vector3(0, 0, 1), a * 0.6), Vector3(t * w, y - cos(a) * 0.03 + 0.03, z)), Vector3(w / (n - 2) * 1.6, 0.02, 0.02))


func _hair(hm: LegoMesh, style: String, l: Dictionary) -> void:
	var hair := LegoMesh.key(l["hair"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	match style:
		"curly":
			# big, wild curly hair: a cloud of blobs over the top, sides and back
			hm.sphere(hair, Transform3D(Basis().scaled(Vector3(1.15, 0.75, 1.15)), Vector3(0, 0.42, -0.02)), 0.26, 5, 12)
			for i in 34:
				var a := rng.randf() * TAU
				var up := rng.randf_range(0.0, 1.0)
				if sin(a) > 0.55 and up < 0.6:
					continue  # keep the face clear
				var rr := 0.25 + rng.randf() * 0.06
				var p := Vector3(cos(a) * rr * (1.0 - up * 0.5), 0.28 + up * 0.28, sin(a) * rr * (1.0 - up * 0.5))
				p.z = -absf(p.z) if sin(a) > 0.2 and up < 0.6 else p.z
				hm.sphere(hair, _at(p.x, p.y, p.z), rng.randf_range(0.07, 0.11), 4, 8)
		"blond":
			hm.sphere(hair, Transform3D(Basis().scaled(Vector3(1.05, 0.5, 1.05)), Vector3(0, 0.42, -0.01)), 0.24, 5, 12)
			for i in 9:
				var a := TAU * i / 9.0
				hm.frustum(hair, Transform3D(Basis(Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5)), 0.5), Vector3(cos(a) * 0.12, 0.5, sin(a) * 0.12)), 0.06, 0.0, 0.14, 5)
			hm.cylinder(LegoMesh.key(Color("#e53935")), _at(0, 0.36, 0), 0.228, 0.06, 16, false, false)  # headband
		"baby":
			hm.sphere(hair, _at(0, 0.44, 0.04), 0.06, 4, 8)
			hm.frustum(hair, Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0, 0.5, 0.08)), 0.04, 0.0, 0.12, 6)
			hm.cylinder(LegoMesh.key(l["skin"]), _at(0, 0.44, 0), 0.07, 0.06, 10)
		_:
			var cap := LegoMesh.key(l.get("cap", l["hair"]))
			hm.sphere(cap, Transform3D(Basis().scaled(Vector3(1.0, 0.6, 1.0)), Vector3(0, 0.4, 0)), 0.235, 5, 12)
			hm.box(cap, _at(0, 0.39, 0.25), Vector3(0.36, 0.03, 0.2))
			hm.box(hair, _at(0, 0.3, -0.19), Vector3(0.36, 0.14, 0.06))


## Pose for this frame. speed: 0..1+ (fraction of run speed). carrying: arms up holding meat.
func animate(dt: float, speed: float, on_floor: bool, carrying: bool) -> void:
	if stop_motion:
		_acc += dt
		if _acc < STOP_MOTION_STEP:
			return
		dt = _acc
		_acc = 0.0
	_phase += dt * (6.0 + speed * 8.0) * (1.0 if speed > 0.05 else 0.0)
	var amp := clampf(speed, 0.0, 1.2) * 0.9
	if not on_floor:
		leg_l.rotation.x = lerp_angle(leg_l.rotation.x, -0.7, dt * 12.0)
		leg_r.rotation.x = lerp_angle(leg_r.rotation.x, 0.4, dt * 12.0)
	else:
		leg_l.rotation.x = sin(_phase) * amp
		leg_r.rotation.x = -sin(_phase) * amp
	_bob = absf(sin(_phase)) * 0.06 * amp
	torso.position.y = LEG_H * float(look.get("height", 1.0)) + HIP_H + _bob
	head.rotation.x = 0.0
	if _swing > 0.0:
		_swing -= dt
		var t := 1.0 - _swing / 0.35
		arm_r.rotation.x = lerpf(-2.6, 0.6, ease(t, 0.4))
		arm_r.rotation.z = 0.3
		bat.visible = true
		torso.rotation.y = lerpf(0.5, -0.6, t)
	else:
		bat.visible = false
		torso.rotation.y = lerpf(torso.rotation.y, 0.0, dt * 10.0)
		arm_r.rotation.z = lerpf(arm_r.rotation.z, 0.0, dt * 10.0)
		if carrying:
			arm_r.rotation.x = lerp_angle(arm_r.rotation.x, -PI + 0.15, dt * 14.0)
		else:
			arm_r.rotation.x = sin(_phase) * amp * 0.9 if on_floor else lerp_angle(arm_r.rotation.x, -2.4, dt * 10.0)
	if carrying:
		arm_l.rotation.x = lerp_angle(arm_l.rotation.x, -PI + 0.15, dt * 14.0)
	elif on_floor:
		arm_l.rotation.x = -sin(_phase) * amp * 0.9
	else:
		arm_l.rotation.x = lerp_angle(arm_l.rotation.x, -2.4, dt * 10.0)
	if _special > 0.0:
		_special -= dt
		match _special_kind:
			"sneeze":
				var s := 1.0 - _special / 0.6
				head.rotation.x = -0.5 + s * 1.1 if s < 0.6 else 0.4 * (1.0 - s)
			"tantrum":
				arm_l.rotation.x = -2.8 + sin(_special * 40.0) * 0.6
				arm_r.rotation.x = -2.8 - sin(_special * 40.0) * 0.6
				leg_l.rotation.x = sin(_special * 30.0) * 0.5
				leg_r.rotation.x = -sin(_special * 30.0) * 0.5
			"shove":
				arm_l.rotation.x = -1.5
				arm_r.rotation.x = -1.5
			"punch":
				# wind up, then a straight jab with the right arm
				var s := 1.0 - _special / 0.45
				arm_r.rotation.x = lerpf(-0.6, -1.65, clampf(s * 2.5, 0.0, 1.0))
				torso.rotation.y = lerpf(0.5, -0.4, clampf(s * 2.5, 0.0, 1.0))
			"shout":
				arm_l.rotation.x = -2.7 + sin(_special * 30.0) * 0.3
				arm_r.rotation.x = -2.7 - sin(_special * 30.0) * 0.3
	var hand_y := torso.position.y + TORSO_H * (0.85 + float(look.get("height", 1.0)) * 0.15)
	carry_point.position.y = hand_y + 0.08 + 0.5 * float(look.get("head_scale", 1.0)) + 0.45


func swing_bat() -> void:
	_swing = 0.35


func pose_special(kind: String) -> void:
	_special_kind = kind
	_special = {"tantrum": 1.0, "punch": 0.45, "shout": 1.0}.get(kind, 0.6)


## Sitting on a sofa (the house owners at rest).
func pose_sit() -> void:
	leg_l.rotation.x = -1.4
	leg_r.rotation.x = -1.4
	arm_l.rotation.x = -0.4
	arm_r.rotation.x = -0.4
