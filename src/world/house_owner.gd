class_name HouseOwner
extends Chaser
## The owner of the place (Sara, Lucy, Keeper Gus): a minifig that guards it like the animals
## do, and also loses their temper often. A fit of anger (on a timer, or when someone grabs meat
## nearby) swaps in the furious face, makes them yell, and sends them hunting through the house
## for intruders: whoever they catch gets PUNCHED and drops what they carry.

const MAD_TIME := 9.0
const SHOUTS := ["WHO'S IN MY HOUSE?!", "GET OUT!!", "MY MEAT!!", "GRRRR!", "THIEVES!!"]

var owner_name := "Sara"
var angry := false
var seat_y := 0.0  # > 0: sits on a sofa at home when calm
var _calm: Figure
var _mad: Figure
var _anger_range := Vector2(15, 25)
var _anger_t := 10.0
var _mad_t := 0.0
var _steam_t := 0.0
var _hunt_t := 0.0
var _yaw := 0.0
var _tag: Label3D


func setup_owner(st: Stage, od: Dictionary, spawn: Dictionary, terr: Rect2) -> void:
	stage = st
	kind = "owner"
	owner_name = str(od["name"])
	home = spawn["pos"]
	territory = terr
	speed = float(od["speed"])
	sight = float(od["sight"])
	leash = 3.0  # owners chase you out of the house, not across the yard
	radius = 0.5
	var ar: Array = od["anger"]
	_anger_range = Vector2(float(ar[0]), float(ar[1]))
	_anger_t = _rng.randf_range(_anger_range.x * 0.5, _anger_range.y * 0.7)
	seat_y = float(spawn["seat_y"])
	_yaw = float(spawn["yaw"])
	var look: Dictionary = spawn["look"]
	_calm = Figure.new()
	_calm.build(look)
	add_child(_calm)
	var mad_look := look.duplicate()
	mad_look["face"] = "furious"
	mad_look["skin"] = (look["skin"] as Color).lerp(Color("#ff4a3a"), 0.35)
	_mad = Figure.new()
	_mad.build(mad_look)
	_mad.visible = false
	add_child(_mad)
	position = home
	rotation.y = _yaw
	state = SLEEP if seat_y > 0.0 else WANDER
	_make_bang(2.9)
	_tag = Label3D.new()
	_tag.text = owner_name
	_tag.font = UI.font()
	_tag.font_size = 40
	_tag.pixel_size = 0.006
	_tag.outline_size = 12
	_tag.modulate = Color("#ffcf3a")
	_tag.outline_modulate = Color(0.05, 0.05, 0.08)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.position.y = 2.35
	add_child(_tag)


func _fig() -> Figure:
	return _mad if angry else _calm


func _body() -> Node3D:
	return _fig()


func _animate(dt: float, spd: float, mode: String) -> void:
	var f := _fig()
	if mode == "sleep":
		f.position.y = seat_y
		f.pose_sit()
		return
	f.position.y = 0.0
	f.animate(dt, spd / Catalog.BASE_SPEED, true, false)


func _process(dt: float) -> void:
	super(dt)
	_tag.position.y = 2.35 + (seat_y if state == SLEEP else 0.0)
	_anger_t -= dt
	if _anger_t <= 0.0:
		_anger_t = _rng.randf_range(_anger_range.x, _anger_range.y)
		if state != STUNNED and state != SCARED:
			get_angry(null)
	if angry:
		_mad_t -= dt
		_steam_t -= dt
		if _steam_t <= 0.0:
			_steam_t = 0.35
			Fx.dust(stage, global_position + Vector3.UP * (2.2 + (seat_y if state == SLEEP else 0.0)), 2, Color(0.95, 0.95, 0.95, 0.75), 0.5)
		if state == WANDER:
			_hunt(dt)
		if _mad_t <= 0.0 and state != CHASE and state != ALERT:
			_calm_down()
	elif state == WANDER and seat_y > 0.0 and global_position.distance_to(home) < 2.0 and _rng.randf() < dt * 0.3:
		# back on the sofa
		global_position = home
		rotation.y = _yaw
		state = SLEEP


## While furious: march toward the nearest intruder in the house and go for them.
func _hunt(dt: float) -> void:
	_hunt_t -= dt
	if _hunt_t > 0.0:
		return
	_hunt_t = 0.5
	var best: Actor = null
	var bd := 1e9
	for a in stage.actors:
		var o: Actor = a
		if o.stun > 0.0 or o.invuln > 0.0 or o.power == "ghost" or not _in_territory(o.global_position, 0.0):
			continue
		var d := o.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = o
	if best == null:
		return
	if bd < sight * 1.4 and stage.nav.line_clear(global_position, best.global_position):
		spot(best)
	else:
		_goal = best.global_position
		_path = stage.nav.path(global_position, _goal)
		_t = 3.0


## A fit of anger: furious face, yelling, and (if they know who) straight after the culprit.
func get_angry(culprit: Actor) -> void:
	var was := angry
	_go_mad()
	if state == SLEEP:
		state = WANDER
		_t = 0.0
	if not was or culprit:
		var f := _fig()
		f.pose_special("shout")
		Fx.float_text(stage, global_position + Vector3.UP * 3.2, SHOUTS[_rng.randi() % SHOUTS.size()], Color("#ff5a4a"), 90, 1.4, 1.0)
		Sfx.play_at("yell", stage.dist_to_listener(global_position), _rng.randf_range(0.9, 1.1), 40.0)
		stage.on_owner_angry(self)
	if culprit and state != CHASE:
		spot(culprit)


func _go_mad() -> void:
	_mad_t = MAD_TIME
	wander_mul = 0.7
	if angry:
		return
	angry = true
	_mad.position = _calm.position
	_calm.visible = false
	_mad.visible = true


func _calm_down() -> void:
	angry = false
	wander_mul = 0.35
	_calm.position = _mad.position
	_mad.visible = false
	_calm.visible = true


func spot(a: Actor, _call_pack := true) -> void:
	_go_mad()
	super(a, false)


func _spot_sound(_a: Actor, _call_pack: bool) -> void:
	Sfx.play_at("yell", stage.dist_to_listener(global_position), _rng.randf_range(1.0, 1.2), 30.0)


func _idle_voice() -> void:
	if angry:
		Sfx.play_at("grumble", stage.dist_to_listener(global_position), _rng.randf_range(0.9, 1.1), 18.0)


## Caught someone: a big brick PUNCH.
func _pounce() -> void:
	var a := target
	_fig().pose_special("punch")
	if a.knock(global_position, 1.7, 1.4, false):
		var d := stage.dist_to_listener(global_position)
		Sfx.play_at("punch", d, _rng.randf_range(0.9, 1.1))
		Fx.float_text(stage, a.global_position + Vector3.UP * 2.6, "POW!", Color("#ffd23d"), 130, 0.9, 0.8)
		Fx.burst(stage, a.global_position + Vector3.UP * 1.3, [Color("#ffd23d"), Color.WHITE, Color("#ff5a4a")], 12, 6.0)
		stage.on_owner_punch(self, a)
	state = COOLDOWN
	_t = 1.2
	target = null
	_bang.visible = false


func _give_up() -> void:
	super()
	_fig().pose_special("shout")
	Fx.float_text(stage, global_position + Vector3.UP * 3.0, "AND STAY OUT!", Color("#ff8a5a"), 80, 1.2, 1.0)


## Calm owners stroll around; furious ones stay close to the supper table if there is one.
func _wander_goal() -> Vector3:
	var f := stage.feast
	if f != null and is_instance_valid(f) and _in_territory(f.global_position, 0.0):
		return stage.nav.nearest_free(f.global_position + Vector3(_rng.randf_range(-4, 4), 0, _rng.randf_range(-4, 4)))
	return super()
