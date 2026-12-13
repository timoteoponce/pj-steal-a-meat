extends Node
## Input actions for the keyboard and every USB pad at once (PS2 adapters use the SDL layout:
## Cross=A Circle=B Square=X Triangle=Y). Menus use Godot's ui_* actions, extended to pads here.

const KEYS := {
	"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"move_fwd": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
	"cam_left": [KEY_J, KEY_COMMA], "cam_right": [KEY_L, KEY_PERIOD],
	"jump": [KEY_SPACE], "steal": [KEY_E, KEY_ENTER], "bat": [KEY_F, KEY_K],
	"special": [KEY_R], "trap": [KEY_Q, KEY_T], "pause": [KEY_ESCAPE, KEY_P],
}
const PAD := {
	"jump": [JOY_BUTTON_A], "steal": [JOY_BUTTON_B], "bat": [JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER],
	"special": [JOY_BUTTON_Y], "trap": [JOY_BUTTON_LEFT_SHOULDER], "pause": [JOY_BUTTON_START],
	"move_left": [JOY_BUTTON_DPAD_LEFT], "move_right": [JOY_BUTTON_DPAD_RIGHT],
	"move_fwd": [JOY_BUTTON_DPAD_UP], "move_back": [JOY_BUTTON_DPAD_DOWN],
}
const AXES := {
	"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_fwd": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"cam_left": [JOY_AXIS_RIGHT_X, -1.0], "cam_right": [JOY_AXIS_RIGHT_X, 1.0],
}
const PAD_NAMES := {"jump": "✕", "steal": "○", "bat": "▢", "special": "△", "trap": "L1", "pause": "Start"}
const KEY_NAMES := {"jump": "Space", "steal": "E", "bat": "F", "special": "R", "trap": "Q", "pause": "Esc"}

## Set by the game when a pad was the last thing touched, so hints show pad buttons.
var using_pad := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in KEYS:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.25)
		for k in KEYS[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for a in PAD:
		for b in PAD[a]:
			_pad_button(a, b)
	for a in AXES:
		var m := InputEventJoypadMotion.new()
		m.device = -1
		m.axis = AXES[a][0]
		m.axis_value = AXES[a][1]
		InputMap.action_add_event(a, m)
	var bm := InputEventMouseButton.new()
	bm.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("bat", bm)
	# Godot's ui_accept/ui_cancel are keyboard-only: let pads press (Cross) and go back (Circle).
	for b in [JOY_BUTTON_A, JOY_BUTTON_START]:
		_pad_button("ui_accept", b)
	_pad_button("ui_cancel", JOY_BUTTON_B)


func _pad_button(action: String, b: int) -> void:
	var e := InputEventJoypadButton.new()
	e.device = -1
	e.button_index = b
	InputMap.action_add_event(action, e)


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		using_pad = true
	elif e is InputEventKey or e is InputEventMouseButton:
		using_pad = false


## Button label for hints: "E" on keyboard, "○" on a pad.
func hint(action: String) -> String:
	return PAD_NAMES.get(action, "?") if using_pad else KEY_NAMES.get(action, "?")


func pads() -> Array:
	return Input.get_connected_joypads()
