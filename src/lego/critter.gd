class_name Critter
extends Node3D
## Brick-built cats and wolves: box body, head with pointy ears, snout, glowing eyes, four legs
## that trot and a swishing tail. The nose points to +Z.

const CAT_COATS := [
	{"body": Color("#f29a38"), "belly": Color("#ffe1b0"), "stripe": Color("#c26a1a"), "eyes": Color("#9cff5a")},  # orange tabby
	{"body": Color("#8e959c"), "belly": Color("#d9dde0"), "stripe": Color("#5d6369"), "eyes": Color("#ffd23d")},  # gray
	{"body": Color("#26262b"), "belly": Color("#3a3a40"), "stripe": Color("#26262b"), "eyes": Color("#ffe14a")},  # black
	{"body": Color("#f3f1ec"), "belly": Color("#ffffff"), "stripe": Color("#e0dcd2"), "eyes": Color("#5ad1ff")},  # white
	{"body": Color("#f3ece0"), "belly": Color("#ffffff"), "stripe": Color("#e0812f"), "eyes": Color("#9cff5a"), "patch": Color("#2a2a2a")},  # calico
	{"body": Color("#efe2c8"), "belly": Color("#fff6e6"), "stripe": Color("#4a3426"), "eyes": Color("#4aa8ff"), "points": true},  # siamese
]
const WOLF_COATS := [
	{"body": Color("#7d838a"), "belly": Color("#c9ccd0"), "stripe": Color("#4b5056"), "eyes": Color("#ffcf3a")},
	{"body": Color("#5a5650"), "belly": Color("#a59f94"), "stripe": Color("#36332f"), "eyes": Color("#ffb52e")},
	{"body": Color("#9c8c78"), "belly": Color("#d6cbb9"), "stripe": Color("#665a4a"), "eyes": Color("#ffd23d")},
	{"body": Color("#d8dde2"), "belly": Color("#ffffff"), "stripe": Color("#a9b0b8"), "eyes": Color("#6ad7ff")},
]

var kind := "cat"
var legs: Array[Node3D] = []
var tail: Node3D
var head: Node3D
var body: Node3D
var zzz: Label3D
var _phase := 0.0
var _t := 0.0
var _acc := 0.0


## kind: "cat" | "wolf" | "mittens" (boss cat) | "koga" (alpha wolf). variant picks the coat.
func build(k: String, variant: int) -> void:
	kind = k
	var wolfish := k == "wolf" or k == "koga"
	var coat: Dictionary
	match k:
		"mittens":
			coat = {"body": Color("#f7f7f7"), "belly": Color("#ffffff"), "stripe": Color("#c9ced4"), "eyes": Color("#ff5a7a"), "mittens": Color("#6b7280")}
		"koga":
			coat = {"body": Color("#1f2024"), "belly": Color("#3b3d44"), "stripe": Color("#6a707a"), "eyes": Color("#ff2a2a")}
		"wolf":
			coat = WOLF_COATS[variant % WOLF_COATS.size()]
		_:
			coat = CAT_COATS[variant % CAT_COATS.size()]
	var c_body := LegoMesh.key(coat["body"])
	var c_belly := LegoMesh.key(coat["belly"])
	var c_stripe := LegoMesh.key(coat["stripe"])
	var c_eye := LegoMesh.glow(coat["eyes"])
	var ink := LegoMesh.key(Color("#151515"))
	var pink := LegoMesh.key(Color("#ff8fa3"))
	var L := 1.15 if wolfish else 0.8  # body length
	var W := 0.5 if wolfish else 0.42
	var H := 0.42 if wolfish else 0.34
	var leg_h := 0.5 if wolfish else 0.3
	body = Node3D.new()
	body.position = Vector3(0, leg_h + H * 0.5, 0)
	add_child(body)
	var bm := LegoMesh.new()
	bm.box(c_body, Transform3D(), Vector3(W, H, L), true, 0.2)
	bm.box(c_belly, Transform3D(Basis(), Vector3(0, -H * 0.3, 0)), Vector3(W * 0.9, H * 0.45, L * 0.85))
	for i in 3:
		bm.box(c_stripe, Transform3D(Basis(), Vector3(0, H * 0.5 + 0.005, -L * 0.25 + i * L * 0.22)), Vector3(W * 0.7, 0.02, 0.08))
	if coat.has("patch"):
		bm.box(LegoMesh.key(coat["patch"]), Transform3D(Basis(), Vector3(W * 0.2, H * 0.3, L * 0.15)), Vector3(W * 0.66, H * 0.5, L * 0.3))
	if wolfish:
		# shaggy mane
		bm.box(c_stripe if k == "koga" else c_belly, Transform3D(Basis(), Vector3(0, H * 0.1, L * 0.4)), Vector3(W * 1.15, H * 1.15, L * 0.3))
	if k == "koga":
		for i in 6:
			var a := -PI * 0.5 + PI * i / 5.0
			bm.frustum("chrome", Transform3D(Basis(Vector3(0, 0, 1), -sin(a) * 1.2), Vector3(sin(a) * W * 0.62, H * 0.3 + cos(a) * 0.12, L * 0.55)), 0.04, 0.0, 0.12, 5)
		bm.box(LegoMesh.key(Color("#8b1a1a")), Transform3D(Basis(), Vector3(0, H * 0.2, L * 0.55)), Vector3(W * 1.2, 0.1, 0.12))
	body.add_child(bm.to_instance())
	# head
	head = Node3D.new()
	head.position = Vector3(0, H * 0.45 + (0.1 if wolfish else 0.12), L * 0.5 + 0.08)
	body.add_child(head)
	var hm := LegoMesh.new()
	var hw := 0.42 if wolfish else 0.38
	hm.box(c_body, Transform3D(Basis(), Vector3(0, 0, 0.05)), Vector3(hw, hw * 0.82, hw * 0.8), true, 0.2)
	if wolfish:
		hm.box(c_body, Transform3D(Basis(), Vector3(0, -0.07, 0.36)), Vector3(0.22, 0.18, 0.32))
		hm.box(c_belly, Transform3D(Basis(), Vector3(0, -0.13, 0.38)), Vector3(0.2, 0.08, 0.3))
		hm.box(ink, Transform3D(Basis(), Vector3(0, -0.01, 0.53)), Vector3(0.09, 0.07, 0.04))
	else:
		hm.box(c_belly, Transform3D(Basis(), Vector3(0, -0.08, 0.24)), Vector3(0.2, 0.12, 0.1))
		hm.box(pink, Transform3D(Basis(), Vector3(0, -0.03, 0.3)), Vector3(0.06, 0.04, 0.03))
		for sx in [-1.0, 1.0]:
			for wy in [0.0, 0.035]:
				hm.box(LegoMesh.key(Color("#fafafa")), Transform3D(Basis(Vector3(0, 0, 1), sx * (0.1 + wy * 3.0)), Vector3(sx * 0.2, -0.07 + wy, 0.26)), Vector3(0.18, 0.008, 0.008))
	for sx in [-1.0, 1.0]:
		hm.box(c_eye, Transform3D(Basis(), Vector3(sx * hw * 0.24, 0.06, hw * 0.41 + 0.05)), Vector3(0.08, 0.07 if not wolfish else 0.05, 0.02))
		hm.box(ink, Transform3D(Basis(), Vector3(sx * hw * 0.24, 0.06, hw * 0.41 + 0.062)), Vector3(0.025, 0.06 if not wolfish else 0.045, 0.01))
		var ear_xf := Transform3D(Basis(Vector3(0, 0, 1), sx * -0.2), Vector3(sx * hw * 0.3, hw * 0.48 + 0.06, 0.0))
		hm.frustum(c_body, ear_xf, 0.09 if not wolfish else 0.1, 0.0, 0.2 if not wolfish else 0.26, 4)
		if coat.has("points"):
			hm.frustum(c_stripe, ear_xf.translated_local(Vector3(0, 0.03, 0)), 0.07, 0.0, 0.16, 4)
	if coat.has("points"):
		hm.box(c_stripe, Transform3D(Basis(), Vector3(0, -0.04, 0.21)), Vector3(0.24, 0.18, 0.06))
	head.add_child(hm.to_instance())
	# legs
	var lx := W * 0.32
	var lz := L * 0.36
	for p in [Vector3(-lx, 0, lz), Vector3(lx, 0, lz), Vector3(-lx, 0, -lz), Vector3(lx, 0, -lz)]:
		var leg := Node3D.new()
		leg.position = Vector3(p.x, leg_h, p.z)
		add_child(leg)
		var lm := LegoMesh.new()
		lm.box(c_body, Transform3D(Basis(), Vector3(0, -leg_h * 0.5, 0)), Vector3(0.13, leg_h, 0.14))
		var paw := c_belly
		if coat.has("mittens"):
			paw = LegoMesh.key(coat["mittens"])
		lm.box(paw, Transform3D(Basis(), Vector3(0, -leg_h + 0.04, 0.02)), Vector3(0.15, 0.08, 0.18))
		leg.add_child(lm.to_instance())
		legs.append(leg)
	# tail
	tail = Node3D.new()
	tail.position = Vector3(0, H * 0.3, -L * 0.5)
	body.add_child(tail)
	var tm := LegoMesh.new()
	if wolfish:
		tm.frustum(c_body, Transform3D(Basis(Vector3.RIGHT, -2.2), Vector3(0, -0.12, -0.25)), 0.12, 0.06, 0.55, 8)
		tm.frustum(c_belly, Transform3D(Basis(Vector3.RIGHT, -2.2), Vector3(0, -0.3, -0.45)), 0.06, 0.0, 0.14, 8)
	else:
		tm.cylinder(c_body, Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, 0.18, -0.12)), 0.05, 0.42, 8)
		tm.cylinder(c_stripe, Transform3D(Basis(Vector3.RIGHT, -0.15), Vector3(0, 0.42, -0.22)), 0.055, 0.14, 8)
	tail.add_child(tm.to_instance())
	zzz = Label3D.new()
	zzz.text = "z Z"
	zzz.font_size = 72
	zzz.pixel_size = 0.006
	zzz.outline_size = 14
	zzz.modulate = Color("#cfe6ff")
	zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	zzz.position = Vector3(0, 1.1 + leg_h, 0.4)
	zzz.no_depth_test = false
	zzz.visible = false
	add_child(zzz)
	if k == "mittens":
		scale = Vector3.ONE * 1.9
	elif k == "koga":
		scale = Vector3.ONE * 1.45


## mode: "walk" | "sleep" | "alert" | "stunned" | "scared" | "pounce"
func animate(dt: float, speed: float, mode: String) -> void:
	if Figure.stop_motion:
		_acc += dt
		if _acc < Figure.STOP_MOTION_STEP:
			return
		dt = _acc
		_acc = 0.0
	_t += dt
	var sleeping := mode == "sleep"
	zzz.visible = sleeping
	if sleeping:
		zzz.position.y = 1.2 + sin(_t * 1.5) * 0.1
		zzz.modulate.a = 0.6 + sin(_t * 2.0) * 0.3
		body.rotation.z = lerpf(body.rotation.z, 1.25, dt * 3.0)
		body.position.y = lerpf(body.position.y, 0.3, dt * 3.0)
		for leg in legs:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, dt * 4.0)
			leg.visible = false
		tail.rotation.y = sin(_t * 0.8) * 0.3
		return
	for leg in legs:
		leg.visible = true
	body.rotation.z = lerpf(body.rotation.z, 0.0, dt * 8.0)
	var base_y: float = legs[0].position.y + (0.21 if kind == "wolf" or kind == "koga" else 0.17)
	_phase += dt * (5.0 + speed * 12.0)
	var amp := clampf(speed, 0.0, 1.3) * 0.8
	for i in legs.size():
		var off := 0.0 if i == 0 or i == 3 else PI
		legs[i].rotation.x = sin(_phase + off) * amp
	var gallop := absf(sin(_phase)) * 0.08 * amp
	body.position.y = base_y + gallop
	body.rotation.x = sin(_phase * 2.0) * 0.06 * amp
	match mode:
		"stunned":
			body.rotation.z = sin(_t * 18.0) * 0.15
			head.rotation.y = sin(_t * 6.0) * 0.5
		"alert":
			head.rotation.x = lerpf(head.rotation.x, -0.25, dt * 8.0)
			tail.rotation.x = lerpf(tail.rotation.x, -0.6, dt * 8.0)
		"scared":
			body.position.y = base_y - 0.08
			tail.rotation.x = lerpf(tail.rotation.x, 0.9, dt * 8.0)
		_:
			head.rotation.x = lerpf(head.rotation.x, 0.0, dt * 6.0)
			head.rotation.y = lerpf(head.rotation.y, sin(_t * 0.7) * 0.25 * (1.0 - amp), dt * 3.0)
			tail.rotation.x = lerpf(tail.rotation.x, 0.0, dt * 6.0)
	tail.rotation.y = sin(_t * (3.0 + speed * 6.0)) * 0.45
