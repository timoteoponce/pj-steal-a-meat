class_name FollowCam
extends Camera3D
## Third-person camera: orbits the player (right stick, J/L, or drag with the right mouse button,
## wheel to zoom), drifts back behind the player while running, and shakes on hits.

var target: Actor
var slot := 0  # whose camera: reads that player's cam_left/cam_right
var yaw := 0.0  # 0 = camera on the +Z side, looking toward -Z (from the base toward the house)
var pitch := -0.62
var dist := 11.0
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var _init_done := false
var _trauma := 0.0
var _manual_t := 0.0
var _dragging := false


func _ready() -> void:
	near = 0.1
	far = 600.0
	fov = 68.0
	current = true


func shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _unhandled_input(e: InputEvent) -> void:
	var dev: String = Controls.slot_device[slot]
	if dev != "any" and dev != "kb":
		return  # the mouse belongs to the keyboard player
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			dist = clampf(dist - 0.8, 5.0, 18.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			dist = clampf(dist + 0.8, 5.0, 18.0)
	elif e is InputEventMouseMotion and _dragging:
		var sens: float = float(Save.setting("cam_sens", 1.0))
		yaw -= e.relative.x * 0.006 * sens
		pitch = clampf(pitch - e.relative.y * 0.004 * sens, -1.2, -0.15)
		_manual_t = 1.5


func _process(dt: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var sens: float = float(Save.setting("cam_sens", 1.0))
	var turn := Input.get_axis(Controls.act(slot, "cam_left"), Controls.act(slot, "cam_right"))
	if absf(turn) > 0.05:
		yaw -= turn * dt * 2.6 * sens
		_manual_t = 1.2
	_manual_t -= dt
	# drift behind the player when running forward-ish and the camera is left alone
	var hv := Vector3(target.velocity.x, 0, target.velocity.z)
	if _manual_t <= 0.0 and hv.length() > 3.0:
		var behind := atan2(-hv.x, -hv.z)
		var diff := wrapf(behind - yaw, -PI, PI)
		if absf(diff) < 2.2:
			yaw = lerp_angle(yaw, behind, dt * 0.9)
	var tp := target.global_position + Vector3.UP * 1.4
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	var want := tp + off
	if not _init_done:
		_pos = want
		_look = tp
		_init_done = true
	_pos = _pos.lerp(want, 1.0 - exp(-dt * 10.0))
	_pos.y = maxf(_pos.y, 0.6)
	_look = _look.lerp(tp, 1.0 - exp(-dt * 14.0))
	_trauma = maxf(_trauma - dt * 1.6, 0.0)
	var sh := _trauma * _trauma
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * sh * 0.6
	global_position = _pos + jitter
	look_at(_look + jitter * 0.5, Vector3.UP)


## Camera-relative movement: forward on the stick moves away from the camera.
func move_basis_dir(input: Vector2) -> Vector3:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(-fwd.z, 0, fwd.x)
	return (right * input.x + fwd * -input.y)
