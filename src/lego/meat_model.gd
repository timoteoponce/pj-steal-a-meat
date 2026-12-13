class_name MeatModel
extends RefCounted
## Chunky cartoon meats built from code. The model sits centered on the origin, about 0.6 m
## across at size 1. buddy() adds googly eyes and little feet: a cooked Meat Buddy.

static func build(id: String, size := 1.0) -> Node3D:
	var root := Node3D.new()
	var lm := LegoMesh.new()
	var m: Dictionary = Catalog.meat(id)
	var col: Color = m["color"]
	var meat := LegoMesh.key(col)
	var dark := LegoMesh.key(col.darkened(0.35))
	var fat := LegoMesh.key(Color("#fbe3d3"))
	var bone := LegoMesh.key(Color("#f5efdf"))
	var grill := LegoMesh.key(Color("#3a1d12"))
	match id:
		"sausage":
			lm.cylinder(meat, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3.ZERO), 0.13, 0.5, 12, false, false)
			for sx in [-1.0, 1.0]:
				lm.sphere(meat, _at(sx * 0.25, 0, 0), 0.13, 4, 12)
			for i in 3:
				lm.box(grill, _at(-0.15 + i * 0.15, 0.125, 0), Vector3(0.03, 0.02, 0.2))
		"drumstick", "turkey_leg":
			lm.sphere(meat, Transform3D(Basis().scaled(Vector3(1.0, 0.85, 1.35)), Vector3(0, 0, 0.08)), 0.2, 5, 12)
			lm.cylinder(bone, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -0.26)), 0.045, 0.24, 8)
			for sx in [-1.0, 1.0]:
				lm.sphere(bone, _at(sx * 0.04, 0, -0.39), 0.055, 4, 8)
		"meatball":
			lm.sphere(meat, Transform3D(), 0.24, 6, 14)
			var rng := RandomNumberGenerator.new()
			rng.seed = 3
			for i in 7:
				var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(0, 1), rng.randf_range(-1, 1)).normalized()
				lm.sphere(dark, _at(d.x * 0.22, d.y * 0.22, d.z * 0.22), 0.04, 3, 6)
			lm.sphere(LegoMesh.key(Color("#3fae3f")), _at(0.05, 0.24, 0.0), 0.05, 3, 6)  # parsley
		"steak", "tbone", "golden":
			var mk := "gold" if id == "golden" else meat
			lm.sphere(mk, Transform3D(Basis().scaled(Vector3(1.25, 0.28, 0.95)), Vector3.ZERO), 0.27, 5, 14)
			lm.sphere(fat if id != "golden" else LegoMesh.glow(Color("#fff2a8")), Transform3D(Basis().scaled(Vector3(0.35, 0.25, 0.9)), Vector3(0.24, -0.005, 0)), 0.25, 4, 10)
			for i in 3:
				lm.box(grill if id != "golden" else LegoMesh.key(Color("#c48a12")), Transform3D(Basis(Vector3.UP, 0.6), Vector3(-0.12 + i * 0.12, 0.075, 0)), Vector3(0.03, 0.02, 0.3))
			if id != "steak":
				lm.box(bone if id != "golden" else LegoMesh.glow(Color("#ffffff")), _at(0.02, 0.08, 0), Vector3(0.05, 0.03, 0.34))
				lm.box(bone if id != "golden" else LegoMesh.glow(Color("#ffffff")), _at(0.02, 0.08, 0.0), Vector3(0.22, 0.03, 0.05))
		"ham", "megaham":
			var hk := meat if id == "ham" else LegoMesh.glow(Color("#ff8fa8"))
			lm.sphere(hk, Transform3D(Basis().scaled(Vector3(1.0, 1.05, 1.0)), Vector3(0, -0.04, 0)), 0.26, 6, 14)
			lm.frustum(LegoMesh.key(col.darkened(0.15)), _at(0, 0.17, 0), 0.17, 0.09, 0.14, 12)
			lm.cylinder(bone, _at(0, 0.3, 0), 0.04, 0.16, 8)
			for sx in [-1.0, 1.0]:
				lm.sphere(bone, _at(sx * 0.035, 0.39, 0), 0.05, 4, 8)
			for i in 4:
				var a := TAU * i / 4.0
				lm.box(LegoMesh.key(Color("#ffd5df")), Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * 0.2, 0.02, sin(a) * 0.2)), Vector3(0.12, 0.025, 0.025))
			if id == "megaham":
				for i in 5:
					var a := TAU * i / 5.0
					lm.sphere(LegoMesh.glow(Color("#ffffff")), _at(cos(a) * 0.3, 0.15 + (i % 2) * 0.15, sin(a) * 0.3), 0.03, 3, 6)
		"ribs":
			lm.box(meat, _at(0, 0, 0), Vector3(0.6, 0.12, 0.32), false)
			lm.box(dark, _at(0, 0.065, 0), Vector3(0.6, 0.02, 0.28))
			for i in 5:
				lm.cylinder(bone, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.24 + i * 0.12, 0.0, 0.0)), 0.03, 0.46, 8)
		"turkey":
			lm.sphere(meat, Transform3D(Basis().scaled(Vector3(1.2, 0.85, 1.0)), Vector3.ZERO), 0.3, 6, 14)
			lm.sphere(LegoMesh.key(col.lightened(0.2)), Transform3D(Basis().scaled(Vector3(1.0, 0.4, 0.8)), Vector3(0, 0.2, 0)), 0.2, 4, 10)
			for sx in [-1.0, 1.0]:
				lm.sphere(meat, Transform3D(Basis().scaled(Vector3(0.7, 0.7, 1.1)), Vector3(sx * 0.27, 0.05, 0.14)), 0.12, 4, 10)
				lm.cylinder(bone, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(sx * 0.27, 0.07, 0.32)), 0.03, 0.14, 6)
				lm.sphere(bone, _at(sx * 0.27, 0.07, 0.4), 0.04, 3, 6)
		"rainbow":
			lm.cylinder(LegoMesh.key(Color("#c9a06a")), Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3.ZERO), 0.02, 0.9, 6)
			var cols := [Color("#ff3b3b"), Color("#ff9f1c"), Color("#ffe14a"), Color("#4be06a"), Color("#3fa0ff"), Color("#b05cff")]
			for i in cols.size():
				lm.box(LegoMesh.glow(cols[i]), Transform3D(Basis(Vector3.RIGHT, i * 0.4), Vector3(-0.32 + i * 0.13, 0, 0)), Vector3(0.11, 0.17, 0.17))
		_:
			lm.sphere(meat, Transform3D(), 0.25, 5, 12)
	root.add_child(lm.to_instance())
	root.scale = Vector3.ONE * size
	return root


## A cooked meat with googly eyes, a smile and stubby feet. Feet at y=0.
static func buddy(id: String, size := 1.0) -> Node3D:
	var root := Node3D.new()
	var body := build(id, 1.0)
	body.name = "Body"
	body.position = Vector3(0, 0.32, 0)
	root.add_child(body)
	var lm := LegoMesh.new()
	var white := LegoMesh.key(Color.WHITE)
	var ink := LegoMesh.key(Color("#151515"))
	for sx in [-1.0, 1.0]:
		lm.sphere(white, _at(sx * 0.09, 0.44, 0.2), 0.07, 4, 10)
		lm.sphere(ink, _at(sx * 0.09 + 0.01, 0.45, 0.26), 0.032, 3, 8)
		lm.cylinder(ink, _at(sx * 0.1, 0.08, 0.0), 0.035, 0.16, 6)
		lm.box(ink, _at(sx * 0.1, 0.02, 0.04), Vector3(0.09, 0.04, 0.13))
	lm.box(ink, _at(0, 0.33, 0.25), Vector3(0.1, 0.02, 0.02))
	var face := lm.to_instance()
	face.name = "Face"
	root.add_child(face)
	root.scale = Vector3.ONE * size
	return root


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, z))
