class_name Feast
extends Node3D
## SUPPER TIME: a checkered tablecloth on the floor with candles and a pile of meat, laid out
## in the owner's place for a little while. Stage puts the meats on it (Meat nodes in
## `meats`) and the owner keeps close to it (HouseOwner._wander_goal).

const LIFETIME := 45.0
const SIZE := Vector2(4.0, 3.0)

var stage: Stage
var meats: Array = []
var life := LIFETIME


func setup(st: Stage, pos: Vector3) -> void:
	stage = st
	position = pos
	var lm := LegoMesh.new()
	var red := LegoMesh.key(Color("#e5484d"))
	var white := LegoMesh.key(Color("#fbf6ea"))
	# checkered cloth from 1x1 plates (with studs, it's brick-built)
	var nx := int(SIZE.x)
	var nz := int(SIZE.y)
	for ix in nx:
		for iz in nz:
			var c := Vector3(ix - (nx - 1) * 0.5, 0.04, iz - (nz - 1) * 0.5)
			lm.box(red if (ix + iz) % 2 == 0 else white, Transform3D(Basis(), c), Vector3(1.0, 0.08, 1.0), true, 0.5)
	# candles
	for cp in [Vector3(-1.6, 0, -1.1), Vector3(1.6, 0, 1.1)]:
		lm.cylinder(LegoMesh.key(Color("#fff4c2")), Transform3D(Basis(), cp + Vector3(0, 0.38, 0)), 0.09, 0.6, 8)
		lm.box(LegoMesh.glow(Color("#ffb02e")), Transform3D(Basis(), cp + Vector3(0, 0.76, 0)), Vector3(0.1, 0.16, 0.1))
	var mi := MeshInstance3D.new()
	mi.mesh = lm.commit()
	add_child(mi)
	var sign := Label3D.new()
	sign.text = "SUPPER!"
	sign.font = UI.font()
	sign.font_size = 64
	sign.pixel_size = 0.007
	sign.outline_size = 16
	sign.modulate = Color("#ff9a3d")
	sign.outline_modulate = Color(0.05, 0.06, 0.1)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position.y = 2.6
	sign.name = "Sign"
	add_child(sign)


## Where the n-th meat sits on the cloth.
func meat_spot(i: int, n: int) -> Vector3:
	var a := TAU * float(i) / float(maxi(n, 1))
	return global_position + Vector3(cos(a) * 1.3, 0.3, sin(a) * 0.9)


func _process(dt: float) -> void:
	life -= dt
	var sign: Label3D = get_node("Sign")
	sign.position.y = 2.6 + sin(life * 3.0) * 0.15
	sign.text = "SUPPER!  %ds" % ceili(life) if life < 15.0 else "SUPPER!"
	if life <= 0.0:
		stage.feast_over(self)
