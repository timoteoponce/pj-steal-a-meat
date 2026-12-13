class_name Builder
extends RefCounted
## Builds a stage out of bricks: the shared base area (pens are separate nodes) and the stage's
## location: House of Sara, House of Lucy or the Cage of Koga. Static pieces are merged into one
## mesh; walls are separate meshes so they can fade when they hide the player. Everything solid
## also gets a collider and blocks the nav grid.
##
## Output for the stage: spots (meat plates), special_spot, chaser spawns, territory, decor lights.

var stage: Stage
var nav: NavGrid
var lm := LegoMesh.new()
var body: StaticBody3D
var spots: Array[Vector3] = []
var special_spot := Vector3.ZERO
var chaser_spawns: Array = []  # [[Vector3, sleeping]]
var territory := Rect2()
var front_z := 0.0
var _rng := RandomNumberGenerator.new()
var _wall_n := 0
var _keep_clear: Array[Rect2] = []  # no trees/decor here


func _init(st: Stage) -> void:
	stage = st
	nav = st.nav
	_rng.seed = 1234
	body = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	st.add_child(body)


# ------------------------------------------------------------------ primitives

func collider(center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = center
	body.add_child(cs)


## Solid brick: mesh + collider + nav block. center is the box center.
func solid(center: Vector3, size: Vector3, k: String, studs := false, pad := 0.45) -> void:
	lm.box(k, Transform3D(Basis(), center), size, studs, 0.5)
	collider(center, size)
	nav.block(center.x - size.x * 0.5, center.z - size.z * 0.5, center.x + size.x * 0.5, center.z + size.z * 0.5, pad)


## Solid that stands on the floor (center x/z, height h).
func block(x: float, z: float, sx: float, sz: float, h: float, col: Color, studs := true) -> void:
	solid(Vector3(x, h * 0.5, z), Vector3(sx, h, sz), LegoMesh.key(col), studs)


func deco(center: Vector3, size: Vector3, col: Color, studs := false) -> void:
	lm.box(LegoMesh.key(col), Transform3D(Basis(), center), size, studs, 0.5)


## A wall from (x0,z0) to (x1,z1) (axis aligned). Its own mesh + material so it can fade.
func wall(x0: float, z0: float, x1: float, z1: float, h: float, col: Color, trim := Color.TRANSPARENT, t := 0.4) -> void:
	var along_x := absf(x1 - x0) > absf(z1 - z0)
	var len := absf(x1 - x0) if along_x else absf(z1 - z0)
	if len < 0.05:
		return
	var center := Vector3((x0 + x1) * 0.5, h * 0.5, (z0 + z1) * 0.5)
	var size := Vector3(len + t if along_x else t, h, t if along_x else len + t)
	if h < 1.0:
		# low walls never hide the player: merge them into the static mesh (fewer draw calls)
		solid(center, size, LegoMesh.key(col), true)
		return
	_wall_n += 1
	var key := "wall%d_%d" % [stage.get_instance_id(), _wall_n]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.5
	m.metallic_specular = 0.4
	LegoMesh.register(key, m)
	var wm := LegoMesh.new()
	wm.box(key, Transform3D(Basis(), center), size, true, 0.5)
	if trim.a > 0.0:
		var tk := key + "t"
		var tm := StandardMaterial3D.new()
		tm.albedo_color = trim
		tm.roughness = 0.5
		LegoMesh.register(tk, tm)
		wm.box(tk, Transform3D(Basis(), Vector3(center.x, 0.25, center.z)), size + Vector3(0.06, -h + 0.5, 0.06))
		stage.fade_walls.append({"mats": [m, tm], "aabb": AABB(center - size * 0.5, size), "a": 1.0})
	else:
		stage.fade_walls.append({"mats": [m], "aabb": AABB(center - size * 0.5, size), "a": 1.0})
	var mi := wm.to_instance()
	stage.add_child(mi)
	collider(center, size)
	nav.block(center.x - size.x * 0.5, center.z - size.z * 0.5, center.x + size.x * 0.5, center.z + size.z * 0.5)


## Wall with door gaps: gaps are [from, to] along the wall's axis.
func wall_gaps(x0: float, z0: float, x1: float, z1: float, gaps: Array, h: float, col: Color, trim := Color.TRANSPARENT) -> void:
	var along_x := absf(x1 - x0) > absf(z1 - z0)
	var a := minf(x0, x1) if along_x else minf(z0, z1)
	var b := maxf(x0, x1) if along_x else maxf(z0, z1)
	var cur := a
	var sorted := gaps.duplicate()
	sorted.sort_custom(func(p, q): return p[0] < q[0])
	for g in sorted:
		if g[0] > cur:
			if along_x:
				wall(cur, z0, g[0], z0, h, col, trim)
			else:
				wall(x0, cur, x0, g[0], h, col, trim)
		cur = maxf(cur, g[1])
	if cur < b:
		if along_x:
			wall(cur, z0, b, z0, h, col, trim)
		else:
			wall(x0, cur, x0, b, h, col, trim)


func floor_plate(x0: float, z0: float, x1: float, z1: float, col: Color, y := 0.03) -> void:
	lm.box(LegoMesh.key(col), Transform3D(Basis(), Vector3((x0 + x1) * 0.5, y, (z0 + z1) * 0.5)), Vector3(absf(x1 - x0), 0.06, absf(z1 - z0)))


func tree(p: Vector3, s := 1.0, leaves := Color("#3f9e3a"), solid_trunk := true) -> void:
	var trunk := LegoMesh.key(Color("#7a4b2a"))
	if solid_trunk:
		solid(p + Vector3(0, 1.2 * s, 0), Vector3(0.7 * s, 2.4 * s, 0.7 * s), trunk, false, 0.3)
	else:
		lm.box(trunk, Transform3D(Basis(), p + Vector3(0, 1.2 * s, 0)), Vector3(0.7 * s, 2.4 * s, 0.7 * s))
	var lk := LegoMesh.key(leaves)
	var lk2 := LegoMesh.key(leaves.lightened(0.15))
	lm.box(lk, Transform3D(Basis(), p + Vector3(0, 3.0 * s, 0)), Vector3(3.2, 1.2, 3.2) * s, true, 0.5 * s)
	lm.box(lk2, Transform3D(Basis(), p + Vector3(0, 4.0 * s, 0)), Vector3(2.2, 1.0, 2.2) * s, true, 0.5 * s)
	lm.box(lk, Transform3D(Basis(), p + Vector3(0, 4.8 * s, 0)), Vector3(1.2, 0.7, 1.2) * s, true, 0.5 * s)


func pine(p: Vector3, s := 1.0, col := Color("#1f5a3a")) -> void:
	solid(p + Vector3(0, 0.8 * s, 0), Vector3(0.6 * s, 1.6 * s, 0.6 * s), LegoMesh.key(Color("#5a3a22")), false, 0.3)
	for i in 4:
		var w := (3.0 - i * 0.65) * s
		lm.box(LegoMesh.key(col.lightened(i * 0.05)), Transform3D(Basis(), p + Vector3(0, (1.8 + i * 1.0) * s, 0)), Vector3(w, 0.9 * s, w), true, 0.5 * s)


func flowers(p: Vector3, n := 5) -> void:
	var cols := [Color("#ff5a7a"), Color("#ffd23d"), Color("#ffffff"), Color("#b05cff"), Color("#ff9f1c")]
	for i in n:
		var q := p + Vector3(_rng.randf_range(-1.2, 1.2), 0, _rng.randf_range(-1.2, 1.2))
		lm.cylinder(LegoMesh.key(Color("#2e8b3a")), Transform3D(Basis(), q + Vector3(0, 0.2, 0)), 0.03, 0.4, 5)
		lm.cylinder(LegoMesh.key(cols[_rng.randi() % cols.size()]), Transform3D(Basis(), q + Vector3(0, 0.42, 0)), 0.12, 0.08, 6)


func rock(p: Vector3, s := 1.0, col := Color("#8a8f98")) -> void:
	solid(p + Vector3(0, 0.45 * s, 0), Vector3(1.6, 0.9, 1.3) * s, LegoMesh.key(col), true, 0.35)
	lm.box(LegoMesh.key(col.lightened(0.1)), Transform3D(Basis(), p + Vector3(0.1 * s, 1.05 * s, 0)), Vector3(1.0, 0.3, 0.9) * s, true, 0.5)


func cloud(p: Vector3, s := 1.0, col := Color(1, 1, 1)) -> void:
	var w := LegoMesh.key(col)
	lm.box(w, Transform3D(Basis(), p), Vector3(6, 1.4, 3) * s, true)
	lm.box(w, Transform3D(Basis(), p + Vector3(1.2, 1.0, 0) * s), Vector3(3, 1.2, 2.4) * s, true)
	lm.box(w, Transform3D(Basis(), p + Vector3(-1.8, 0.6, 0.3) * s), Vector3(2.4, 1.0, 2.0) * s, true)


func _clear(p: Vector3, r := 2.0) -> bool:
	for k in _keep_clear:
		if k.grow(r).has_point(Vector2(p.x, p.z)):
			return false
	return true


func commit() -> void:
	var mi := lm.to_instance()
	stage.add_child(mi)


# ------------------------------------------------------------------ ground + base

func ground(col: Color, x0: float, z0: float, x1: float, z1: float) -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(x1 - x0, z1 - z0)
	g.mesh = pm
	g.material_override = Tex.mat(Tex.baseplate(col), false, Vector3(pm.size.x, pm.size.y, 1))
	g.position = Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5)
	stage.add_child(g)
	collider(Vector3((x0 + x1) * 0.5, -0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, 1.0, z1 - z0))
	# invisible boundary walls
	var h := 6.0
	collider(Vector3(x0 - 0.5, h * 0.5, (z0 + z1) * 0.5), Vector3(1, h, z1 - z0))
	collider(Vector3(x1 + 0.5, h * 0.5, (z0 + z1) * 0.5), Vector3(1, h, z1 - z0))
	collider(Vector3((x0 + x1) * 0.5, h * 0.5, z0 - 0.5), Vector3(x1 - x0, h, 1))
	collider(Vector3((x0 + x1) * 0.5, h * 0.5, z1 + 0.5), Vector3(x1 - x0, h, 1))
	# low brick border so the edge reads as an edge
	var bk := LegoMesh.key(col.darkened(0.25))
	lm.box(bk, Transform3D(Basis(), Vector3(x0 + 0.5, 0.4, (z0 + z1) * 0.5)), Vector3(1, 0.8, z1 - z0), true)
	lm.box(bk, Transform3D(Basis(), Vector3(x1 - 0.5, 0.4, (z0 + z1) * 0.5)), Vector3(1, 0.8, z1 - z0), true)
	lm.box(bk, Transform3D(Basis(), Vector3((x0 + x1) * 0.5, 0.4, z0 + 0.5)), Vector3(x1 - x0, 0.8, 1), true)
	lm.box(bk, Transform3D(Basis(), Vector3((x0 + x1) * 0.5, 0.4, z1 - 0.5)), Vector3(x1 - x0, 0.8, 1), true)
	nav.block(x0, z0, x0 + 1, z1)
	nav.block(x1 - 1, z0, x1, z1)
	nav.block(x0, z0, x1, z0 + 1)
	nav.block(x0, z1 - 1, x1, z1)


## The shop booth next to the player's pen.
func shop_booth(p: Vector3) -> void:
	block(p.x, p.z + 0.6, 4.0, 1.2, 1.1, Color("#c98a4b"))
	for sx in [-1.8, 1.8]:
		lm.box(LegoMesh.key(Color("#f4f4f4")), Transform3D(Basis(), p + Vector3(sx, 1.6, 0.6)), Vector3(0.2, 3.2, 0.2))
	for i in 6:
		var c := Color("#e53935") if i % 2 == 0 else Color("#f4f4f4")
		lm.box(LegoMesh.key(c), Transform3D(Basis(Vector3.RIGHT, -0.35), p + Vector3(-1.9 + 0.76 * i + 0.38, 3.2, 0.2)), Vector3(0.76, 0.12, 2.2))
	lm.box(LegoMesh.key(Color("#ffd23d")), Transform3D(Basis(), p + Vector3(0, 1.2, 0.6)), Vector3(0.5, 0.15, 0.5))  # coin pile
	lm.box(LegoMesh.key(Color("#f4f4f4")), Transform3D(Basis(), p + Vector3(0, 0.9, 1.25)), Vector3(4.0, 0.3, 0.1))
	var l := Label3D.new()
	l.text = "SHOP"
	l.font = UI.font()
	l.font_size = 110
	l.pixel_size = 0.008
	l.outline_size = 24
	l.modulate = Color("#ffd23d")
	l.outline_modulate = Color("#7a2a10")
	l.position = p + Vector3(0, 4.4, 0.4)
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	stage.add_child(l)


## Stepping-stone path from (x, z_from) to (x, z_to).
func path_stones(x: float, z_from: float, z_to: float, col: Color) -> void:
	var z := z_from
	var i := 0
	while z > z_to:
		var off := sin(i * 0.7) * 0.6
		lm.box(LegoMesh.key(col if i % 3 else col.lightened(0.08)), Transform3D(Basis(), Vector3(x + off, 0.04, z)), Vector3(2.6, 0.08, 1.4), true, 0.5)
		z -= 2.0
		i += 1


# ------------------------------------------------------------------ locations

func build_location(id: String) -> void:
	match id:
		"lucy":
			_lucy()
		"koga":
			_koga()
		_:
			_sara()


## Scatter outdoor decor between the base and the location.
func scatter(z0: float, z1: float, n: int, kind := "tree", leaves := Color("#3f9e3a")) -> void:
	for i in n:
		var p := Vector3(_rng.randf_range(-82, 82), 0, _rng.randf_range(z0, z1))
		if not _clear(p, 2.5) or absf(p.x) < 6.0:
			continue
		match kind:
			"pine":
				pine(p, _rng.randf_range(0.9, 1.4))
			"rock":
				rock(p, _rng.randf_range(0.8, 1.6))
			_:
				tree(p, _rng.randf_range(0.85, 1.25), leaves)
		_keep_clear.append(Rect2(p.x - 1, p.z - 1, 2, 2))


func keep_clear(r: Rect2) -> void:
	_keep_clear.append(r)


func _house_floor(x0: float, z0: float, x1: float, z1: float, a: Color, b: Color) -> void:
	# checker tiles
	var t := 4.0
	var x := x0
	var ix := 0
	while x < x1 - 0.01:
		var z := z0
		var iz := 0
		while z < z1 - 0.01:
			var w := minf(t, x1 - x)
			var d := minf(t, z1 - z)
			lm.box(LegoMesh.key(a if (ix + iz) % 2 == 0 else b), Transform3D(Basis(), Vector3(x + w * 0.5, 0.03, z + d * 0.5)), Vector3(w, 0.06, d))
			z += t
			iz += 1
		x += t
		ix += 1


func _sofa(x: float, z: float, col: Color, facing_z := 1.0) -> void:
	block(x, z, 5.0, 1.8, 0.8, col, false)
	deco(Vector3(x, 1.25, z - facing_z * 0.75), Vector3(5.0, 1.0, 0.4), col.darkened(0.1), true)
	for sx in [-2.3, 2.3]:
		deco(Vector3(x + sx, 1.0, z), Vector3(0.45, 0.5, 1.8), col.darkened(0.15), true)


func _table(x: float, z: float, sx: float, sz: float, h: float, col: Color) -> void:
	solid(Vector3(x, h - 0.08, z), Vector3(sx, 0.16, sz), LegoMesh.key(col), true)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			lm.box(LegoMesh.key(col.darkened(0.25)), Transform3D(Basis(), Vector3(x + cx * (sx * 0.5 - 0.2), (h - 0.16) * 0.5, z + cz * (sz * 0.5 - 0.2))), Vector3(0.2, h - 0.16, 0.2))
	nav.block(x - sx * 0.5, z - sz * 0.5, x + sx * 0.5, z + sz * 0.5)


func _plate(p: Vector3) -> void:
	lm.cylinder(LegoMesh.key(Color("#ffffff")), Transform3D(Basis(), p + Vector3(0, 0.02, 0)), 0.5, 0.04, 14)
	lm.cylinder(LegoMesh.key(Color("#e8eef2")), Transform3D(Basis(), p + Vector3(0, 0.045, 0)), 0.36, 0.02, 14)
	spots.append(p + Vector3(0, 0.05, 0))


func _cat_tree(x: float, z: float, col: Color) -> void:
	block(x, z, 1.6, 1.6, 0.4, col)
	lm.cylinder(LegoMesh.key(Color("#d8c39a")), Transform3D(Basis(), Vector3(x, 1.5, z)), 0.25, 2.4, 10)
	deco(Vector3(x, 1.6, z), Vector3(1.4, 0.2, 1.4), col, true)
	deco(Vector3(x, 2.8, z), Vector3(1.2, 0.2, 1.2), col, true)


func _owner_figure(p: Vector3, look: Dictionary, yaw: float) -> void:
	var f := Figure.new()
	f.build(look)
	stage.add_child(f)
	f.position = p
	f.rotation.y = yaw
	f.leg_l.rotation.x = -1.4
	f.leg_r.rotation.x = -1.4
	stage.owners.append(f)


## House of Sara: a cozy cream house with a living room, kitchen and bedroom. NOOB.
func _sara() -> void:
	var x0 := -20.0
	var x1 := 20.0
	var z0 := -41.0
	var z1 := -5.0
	front_z = z1
	territory = Rect2(x0 - 1, z0 - 1, x1 - x0 + 2, z1 - z0 + 2)
	keep_clear(territory.grow(4))
	var wc := Color("#ffc98a")
	var trim := Color("#e5587a")
	var h := 2.6
	_house_floor(x0, -21, x1, z1, Color("#d7a86e"), Color("#c99a62"))  # living room wood
	_house_floor(x0, z0, 0, -21, Color("#f2f2f2"), Color("#9fc7e8"))  # kitchen tiles
	_house_floor(0, z0, x1, -21, Color("#f3c6d3"), Color("#ebb7c6"))  # bedroom carpet
	wall_gaps(x0, z1, x1, z1, [[-2.5, 2.5]], h, wc, trim)
	wall_gaps(x0, z0, x1, z0, [[8.0, 12.0]], h, wc, trim)
	wall(x0, z0, x0, z1, h, wc, trim)
	wall(x1, z0, x1, z1, h, wc, trim)
	wall_gaps(x0, -21, x1, -21, [[-3.5, 3.5]], h, wc, trim)
	wall_gaps(0, z0, 0, -21, [[-33.0, -28.0]], h, wc, trim)
	# living room
	_sofa(-12, -7.6, Color("#5b8def"))
	_owner_figure(Vector3(-10.5, 0.55, -7.4), {"skin": Color("#f1c7a5"), "hair": Color("#6b3a1e"), "shirt": Color("#ff6fb5"), "pants": Color("#5b3fa0"), "shoes": Color("#ffffff"), "style": "cap", "cap": Color("#6b3a1e"), "face": "smile", "number": "", "height": 1.0, "head_scale": 1.0}, PI)
	_name_tag(Vector3(-10.5, 3.2, -7.4), "Sara")
	_table(-12, -13.5, 3.0, 1.6, 0.55, Color("#8a5a3a"))
	_plate(Vector3(-12, 0.55, -13.2))
	block(-12, -19.6, 4.0, 0.8, 1.0, Color("#3b3f46"), false)
	deco(Vector3(-12, 1.75, -19.7), Vector3(3.4, 1.5, 0.2), Color("#1a1d22"))
	deco(Vector3(-12, 1.75, -19.58), Vector3(3.0, 1.2, 0.05), Color("#3fa0ff"))
	_cat_tree(14, -9, Color("#b07a52"))
	_cat_tree(-17.5, -17, Color("#b07a52"))
	lm.cylinder(LegoMesh.key(Color("#7fd1b9")), Transform3D(Basis(), Vector3(6, 0.04, -13)), 3.0, 0.04, 20)  # rug
	block(15, -17, 2.2, 2.2, 0.9, Color("#e8a23a"), false)  # armchair
	_plate(Vector3(5.5, 0.06, -18.5))
	# kitchen
	block(-10, -39.8, 18.0, 1.6, 1.0, Color("#f4f4f4"))
	deco(Vector3(-10, 1.03, -39.8), Vector3(18.0, 0.06, 1.6), Color("#3b4a5a"))
	_plate(Vector3(-15, 1.06, -39.3))
	_plate(Vector3(-5, 1.06, -39.3))
	block(-18.9, -25.5, 1.8, 1.8, 2.6, Color("#e8eef2"), false)  # fridge
	deco(Vector3(-18.0, 1.7, -25.0), Vector3(0.08, 0.8, 0.12), Color("#9aa3ad"))
	_table(-10, -30, 4.0, 2.2, 0.85, Color("#c98a4b"))
	_plate(Vector3(-10, 0.85, -29.3))
	for cx in [-11.5, -8.5]:
		for cz in [-31.7, -28.3]:
			deco(Vector3(cx, 0.25, cz), Vector3(0.8, 0.5, 0.8), Color("#a06a3a"), true)
	# bedroom
	block(15.5, -35.5, 4.0, 5.6, 0.7, Color("#ffffff"), false)
	deco(Vector3(15.5, 0.8, -34.5), Vector3(4.0, 0.2, 3.4), Color("#ff9fb8"), true)
	deco(Vector3(15.5, 0.9, -37.5), Vector3(3.0, 0.3, 1.0), Color("#ffffff"), true)
	_plate(Vector3(13.2, 0.72, -33.5))
	block(18.9, -25, 1.8, 3.0, 2.4, Color("#a0704a"), false)
	_plate(Vector3(5.5, 0.06, -38.0))  # cat bowl corner
	for p in [Vector3(5, 0, -24), Vector3(9, 0, -24)]:
		lm.cylinder(LegoMesh.key(Color("#9c6bff")), Transform3D(Basis(), p + Vector3(0, 0.15, 0)), 0.8, 0.3, 14)
	special_spot = Vector3(-15, 1.06, -39.3)
	chaser_spawns = [
		[Vector3(-8, 0, -11), true], [Vector3(9, 0, -14), false], [Vector3(-10, 0, -35), false],
		[Vector3(-4, 0, -25), true], [Vector3(12, 0, -29), false], [Vector3(6, 0, -36), true],
	]
	_outside_yard(x0, x1, z1, Color("#c9b48a"))


## House of Lucy: a bigger purple house, more rooms, narrow doors, more and faster cats. MEDIUM.
func _lucy() -> void:
	var x0 := -26.0
	var x1 := 26.0
	var z0 := -70.0
	var z1 := -20.0
	front_z = z1
	territory = Rect2(x0 - 1, z0 - 1, x1 - x0 + 2, z1 - z0 + 2)
	keep_clear(territory.grow(4))
	var wc := Color("#a98ae0")
	var trim := Color("#4a2f8f")
	var h := 2.8
	_house_floor(x0, -38, x1, z1, Color("#7fd1c4"), Color("#6cc2b5"))
	_house_floor(x0, -54, x1, -38, Color("#e8d6b0"), Color("#dcc89f"))
	_house_floor(x0, z0, 0, -54, Color("#f4f4f4"), Color("#f2a8b8"))
	_house_floor(0, z0, x1, -54, Color("#c4b0e8"), Color("#b6a0dc"))
	wall_gaps(x0, z1, x1, z1, [[-2.0, 2.0]], h, wc, trim)
	wall_gaps(x0, z0, x1, z0, [[-16.0, -12.0]], h, wc, trim)
	wall_gaps(x0, z0, x0, z1, [[-48.0, -44.0]], h, wc, trim)
	wall(x1, z0, x1, z1, h, wc, trim)
	wall_gaps(x0, -38, x1, -38, [[-14.0, -10.0], [-3.0, 3.0], [10.0, 14.0]], h, wc, trim)
	wall_gaps(x0, -54, x1, -54, [[-16.0, -12.0], [-2.0, 2.0], [12.0, 16.0]], h, wc, trim)
	wall_gaps(-9, -54, -9, -38, [[-48.0, -44.0]], h, wc, trim)
	wall_gaps(9, -54, 9, -38, [[-48.0, -44.0]], h, wc, trim)
	wall_gaps(0, z0, 0, -54, [[-64.0, -60.0]], h, wc, trim)
	# front living room
	_sofa(-14, -22.6, Color("#ff7aa8"))
	_owner_figure(Vector3(-12.5, 0.55, -22.4), {"skin": Color("#e8b58e"), "hair": Color("#1a1210"), "shirt": Color("#7a5cc2"), "pants": Color("#2b2f3a"), "shoes": Color("#ff6fb5"), "style": "cap", "cap": Color("#1a1210"), "face": "smile", "number": "", "height": 1.0, "head_scale": 1.0}, PI)
	_name_tag(Vector3(-12.5, 3.2, -22.4), "Lucy")
	_table(-14, -28.5, 3.0, 1.6, 0.55, Color("#5a3f8a"))
	_plate(Vector3(-14, 0.55, -28.2))
	block(18, -24, 5.0, 2.0, 1.4, Color("#1a1d22"), false)  # piano
	deco(Vector3(18, 1.45, -23.2), Vector3(4.6, 0.06, 0.4), Color("#ffffff"))
	block(18, -34, 4.0, 1.4, 1.2, Color("#3fa0ff"), false)  # aquarium
	_cat_tree(4, -24, Color("#8a6ac9"))
	_cat_tree(-23.5, -35.5, Color("#8a6ac9"))
	_plate(Vector3(6.5, 0.06, -35.5))
	# middle row: study, hall, playroom
	block(-22.5, -46, 1.6, 6.0, 2.4, Color("#8a5a3a"), false)  # bookshelf
	_table(-15, -42, 2.4, 1.4, 0.8, Color("#c98a4b"))
	_plate(Vector3(-15, 0.8, -41.6))
	_table(0, -46, 4.0, 2.0, 0.85, Color("#c98a4b"))
	_plate(Vector3(-1.2, 0.85, -45.3))
	_plate(Vector3(1.2, 0.85, -46.6))
	block(16, -50, 2.0, 2.0, 0.6, Color("#ffd23d"))  # toy box
	block(22, -42, 2.0, 2.0, 1.0, Color("#ff5a5a"))
	_plate(Vector3(18.5, 0.06, -44.5))
	# back: kitchen (Big Mittens guards the fridge) and bedroom
	block(-13, -68.8, 24.0, 1.6, 1.0, Color("#f4f4f4"))
	deco(Vector3(-13, 1.03, -68.8), Vector3(24.0, 0.06, 1.6), Color("#7a5cc2"))
	block(-24.9, -57, 1.8, 1.8, 2.8, Color("#e8eef2"), false)  # fridge
	_plate(Vector3(-20, 1.06, -68.3))
	_plate(Vector3(-6, 1.06, -68.3))
	_table(-12, -60, 3.2, 2.0, 0.85, Color("#ffffff"))
	_plate(Vector3(-12, 0.85, -59.3))
	block(14, -66, 5.0, 6.0, 0.7, Color("#ffffff"), false)
	deco(Vector3(14, 0.8, -65), Vector3(5.0, 0.2, 4.0), Color("#7a5cc2"), true)
	_plate(Vector3(11.0, 0.72, -64.0))
	block(24.9, -58, 1.8, 3.0, 2.4, Color("#5a3f8a"), false)
	_plate(Vector3(4.5, 0.06, -57.5))
	special_spot = Vector3(-20, 1.06, -68.3)
	chaser_spawns = [
		[Vector3(-6, 0, -26), false], [Vector3(10, 0, -30), false], [Vector3(-18, 0, -46), false],
		[Vector3(3, 0, -42), false], [Vector3(18, 0, -46), true], [Vector3(-6, 0, -62), false],
		[Vector3(8, 0, -60), false], [Vector3(20, 0, -62), false], [Vector3(-2, 0, -50), false],
		[Vector3(-19, 0, -63), false, "mittens"],
	]
	_outside_yard(x0, x1, z1, Color("#b8a6d9"))


## Cage of Koga: a huge fenced wolf yard in a dark forest, dens, rocks, torches. HIGH MEDIUM.
func _koga() -> void:
	var x0 := -30.0
	var x1 := 30.0
	var z0 := -95.0
	var z1 := -35.0
	front_z = z1
	territory = Rect2(x0 - 1, z0 - 1, x1 - x0 + 2, z1 - z0 + 2)
	keep_clear(territory.grow(4))
	floor_plate(x0, z0, x1, z1, Color("#6b5640"), 0.02)
	for i in 40:
		var p := Vector3(_rng.randf_range(x0 + 1, x1 - 1), 0.05, _rng.randf_range(z0 + 1, z1 - 1))
		lm.box(LegoMesh.key(Color("#5a4632") if i % 2 else Color("#7a6248")), Transform3D(Basis(Vector3.UP, _rng.randf() * PI), p), Vector3(_rng.randf_range(1.0, 3.0), 0.06, _rng.randf_range(1.0, 3.0)))
	var bars := Color("#5c6470")
	var h := 3.4
	_fence(x0, z1, x1, z1, [[-3.0, 3.0]], h, bars)
	_fence(x0, z0, x1, z0, [], h, bars)
	_fence(x0, z0, x0, z1, [[-62.0, -58.0]], h, bars)
	_fence(x1, z0, x1, z1, [[-75.0, -71.0]], h, bars)
	# dens (wooden huts)
	for d in [Vector3(-20, 0, -50), Vector3(20, 0, -52), Vector3(-21, 0, -82), Vector3(21, 0, -84)]:
		block(d.x, d.z - 1.0, 6.0, 4.0, 2.6, Color("#7a4b2a"), false)
		deco(Vector3(d.x, 2.9, d.z - 1.0), Vector3(6.6, 0.4, 4.6), Color("#5a3a22"), true)
		deco(Vector3(d.x, 1.0, d.z + 1.02), Vector3(2.0, 2.0, 0.05), Color("#120c08"))
	# Koga's rock
	solid(Vector3(0, 0.6, -84), Vector3(9.0, 1.2, 6.0), LegoMesh.key(Color("#7d838a")), true)
	solid(Vector3(0, 1.5, -85.5), Vector3(5.0, 0.6, 3.0), LegoMesh.key(Color("#8e959c")), true)
	for r in [Vector3(-10, 0, -66), Vector3(11, 0, -64), Vector3(-6, 0, -44), Vector3(8, 0, -78), Vector3(-12, 0, -90)]:
		rock(r, 1.4, Color("#7d838a"))
	for l in [Vector3(4, 0, -56), Vector3(-14, 0, -74)]:
		solid(l + Vector3(0, 0.4, 0), Vector3(4.0, 0.8, 0.9), LegoMesh.key(Color("#6b4426")), false, 0.35)
	for t in [Vector3(-26, 0, -40), Vector3(26, 0, -92), Vector3(-26, 0, -92), Vector3(15, 0, -40)]:
		pine(t, 1.2, Color("#1f4a35"))
	# bones
	for i in 10:
		var p := Vector3(_rng.randf_range(x0 + 2, x1 - 2), 0.08, _rng.randf_range(z0 + 2, z1 - 2))
		var b := Basis(Vector3.UP, _rng.randf() * PI)
		lm.box(LegoMesh.key(Color("#f5efdf")), Transform3D(b, p), Vector3(0.7, 0.1, 0.12))
		lm.box(LegoMesh.key(Color("#f5efdf")), Transform3D(b, p + b.x * 0.35), Vector3(0.16, 0.12, 0.26))
		lm.box(LegoMesh.key(Color("#f5efdf")), Transform3D(b, p - b.x * 0.35), Vector3(0.16, 0.12, 0.26))
	# meat on stumps
	for p in [Vector3(-12, 0, -42), Vector3(12, 0, -46), Vector3(-18, 0, -60), Vector3(17, 0, -68), Vector3(-4, 0, -64),
			Vector3(5, 0, -72), Vector3(-15, 0, -86), Vector3(14, 0, -88), Vector3(-5, 0, -80), Vector3(5, 0, -80)]:
		solid(p + Vector3(0, 0.4, 0), Vector3(1.0, 0.8, 1.0), LegoMesh.key(Color("#8a5a32")), false, 0.3)
		deco(p + Vector3(0, 0.82, 0), Vector3(1.04, 0.04, 1.04), Color("#d9b98a"))
		spots.append(p + Vector3(0, 0.85, 0))
	special_spot = Vector3(0, 1.85, -84)
	spots.append(special_spot)
	chaser_spawns = [
		[Vector3(-10, 0, -50), false], [Vector3(10, 0, -55), false], [Vector3(-16, 0, -70), false],
		[Vector3(16, 0, -75), false], [Vector3(0, 0, -62), false], [Vector3(-8, 0, -88), false],
		[Vector3(9, 0, -90), false], [Vector3(0, 0, -78), false, "koga"],
	]
	# torches at the gates
	for t in [Vector3(-4, 0, -34), Vector3(4, 0, -34), Vector3(-31, 0, -56), Vector3(31, 0, -70)]:
		lm.cylinder(LegoMesh.key(Color("#5a3a22")), Transform3D(Basis(), t + Vector3(0, 1.2, 0)), 0.12, 2.4, 6)
		lm.box(LegoMesh.glow(Color("#ff9a2e")), Transform3D(Basis(), t + Vector3(0, 2.6, 0)), Vector3(0.35, 0.5, 0.35))
		stage.add_light(t + Vector3(0, 3.0, 0), Color("#ff9a3a"), 10.0)
	_outside_yard(x0, x1, z1, Color("#5a4632"))


func _fence(x0: float, z0: float, x1: float, z1: float, gaps: Array, h: float, col: Color) -> void:
	wall_gaps(x0, z0, x1, z1, gaps, 0.6, col.darkened(0.2))
	# bars + top rail (visual), the collision is the wall above extended
	var along_x := absf(x1 - x0) > absf(z1 - z0)
	var a := minf(x0, x1) if along_x else minf(z0, z1)
	var b := maxf(x0, x1) if along_x else maxf(z0, z1)
	var v := a
	while v <= b:
		var inside_gap := false
		for g in gaps:
			if v > g[0] - 0.01 and v < g[1] + 0.01:
				inside_gap = true
		if not inside_gap:
			var p := Vector3(v, h * 0.5, z0) if along_x else Vector3(x0, h * 0.5, v)
			lm.cylinder(LegoMesh.key(col), Transform3D(Basis(), p), 0.07, h, 6)
		v += 0.6
	var cur := a
	var sorted := gaps.duplicate()
	sorted.append([b, b])
	for g in sorted:
		if g[0] > cur:
			var mid := (cur + float(g[0])) * 0.5
			var len := float(g[0]) - cur
			var c := Vector3(mid, h, z0) if along_x else Vector3(x0, h, mid)
			lm.box(LegoMesh.key(col.darkened(0.1)), Transform3D(Basis(), c), Vector3(len, 0.2, 0.2) if along_x else Vector3(0.2, 0.2, len))
			# tall invisible collider so nobody climbs over
			collider(c - Vector3(0, h * 0.5, 0), Vector3(len, h, 0.3) if along_x else Vector3(0.3, h, len))
		cur = maxf(cur, float(g[1]))


func _name_tag(p: Vector3, text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = UI.font()
	l.font_size = 56
	l.pixel_size = 0.006
	l.outline_size = 14
	l.modulate = Color("#ffe1f0")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = p
	stage.add_child(l)


## Mailbox, flowers and a sign at the front of the location, plus the welcome arch.
func _outside_yard(x0: float, x1: float, z1: float, path_col: Color) -> void:
	path_stones(0, 48.0, z1 + 1.0, path_col)
	keep_clear(Rect2(-4, z1, 8, 50 - z1))
	for sx in [-1.0, 1.0]:
		lm.box(LegoMesh.key(Color("#f4f4f4")), Transform3D(Basis(), Vector3(sx * 4.0, 1.6, z1 + 6)), Vector3(0.4, 3.2, 0.4), true, 0.4)
		flowers(Vector3(sx * 7.0, 0, z1 + 2.5), 7)
	var sd := stage.stage_def()
	lm.box(LegoMesh.key(sd["color"]), Transform3D(Basis(), Vector3(0, 3.4, z1 + 6)), Vector3(8.8, 0.8, 0.3), true, 0.4)
	var l := Label3D.new()
	l.text = "%s\n%s" % [sd["name"].to_upper(), sd["level"]]
	l.font = UI.font()
	l.font_size = 72
	l.pixel_size = 0.0075
	l.outline_size = 18
	l.modulate = Color.WHITE
	l.outline_modulate = Color(sd["color"]).darkened(0.6)
	l.position = Vector3(0, 4.5, z1 + 6)
	l.rotation.y = 0.0
	stage.add_child(l)
