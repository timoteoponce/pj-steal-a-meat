extends Node
## Per-player input actions ("p0_jump", "p1_move_left", ...), each player bound to one device:
##   "any"  keyboard + mouse + every pad (1 player)
##   "kb"   keyboard + mouse
##   "padN" one USB pad (generic PS2 adapters use the SDL layout: Cross=A Circle=B Square=X Triangle=Y)
## Menus use Godot's ui_* actions, extended here to every pad.
## Pad buttons can be remapped (Controls screen); the map applies to all pads and is saved.

signal pads_changed

const MAX_PLAYERS := 2
const ACTIONS := ["move_left", "move_right", "move_fwd", "move_back", "cam_left", "cam_right",
	"jump", "steal", "bat", "special", "trap", "pause"]
const REMAPPABLE := ["jump", "steal", "bat", "special", "trap", "pause"]
const ACTION_NAMES := {"jump": "Jump", "steal": "Steal / Shop", "bat": "Bat", "special": "Special move", "trap": "Bear trap", "pause": "Pause"}

const KEYS := {
	"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"move_fwd": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
	"cam_left": [KEY_J, KEY_COMMA], "cam_right": [KEY_L, KEY_PERIOD],
	"jump": [KEY_SPACE], "steal": [KEY_E, KEY_ENTER], "bat": [KEY_F, KEY_K],
	"special": [KEY_R], "trap": [KEY_Q, KEY_T], "pause": [KEY_ESCAPE, KEY_P],
}
const PAD_DEFAULT := {
	"jump": [JOY_BUTTON_A], "steal": [JOY_BUTTON_B], "bat": [JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER],
	"special": [JOY_BUTTON_Y], "trap": [JOY_BUTTON_LEFT_SHOULDER], "pause": [JOY_BUTTON_START],
}
const PAD_DPAD := {
	"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT,
	"move_fwd": JOY_BUTTON_DPAD_UP, "move_back": JOY_BUTTON_DPAD_DOWN,
}
const AXES := {
	"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_fwd": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"cam_left": [JOY_AXIS_RIGHT_X, -1.0], "cam_right": [JOY_AXIS_RIGHT_X, 1.0],
}
const BTN_NAMES := {
	JOY_BUTTON_A: "Cross ✕", JOY_BUTTON_B: "Circle ○", JOY_BUTTON_X: "Square ▢", JOY_BUTTON_Y: "Triangle △",
	JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_BACK: "Select",
	JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_DPAD_UP: "D-pad Up", JOY_BUTTON_DPAD_DOWN: "D-pad Down", JOY_BUTTON_DPAD_LEFT: "D-pad Left", JOY_BUTTON_DPAD_RIGHT: "D-pad Right",
}
const BTN_SHORT := {
	JOY_BUTTON_A: "✕", JOY_BUTTON_B: "○", JOY_BUTTON_X: "▢", JOY_BUTTON_Y: "△",
	JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_BACK: "Select", JOY_BUTTON_START: "Start",
}
const KEY_NAMES := {"jump": "Space", "steal": "E", "bat": "F", "special": "R", "trap": "Q", "pause": "Esc"}

var slot_device := ["", ""]
## Set when a pad was the last thing touched, so a keyboard+pad ("any") player sees pad hints.
var using_pad := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for slot in MAX_PLAYERS:
		for a in ACTIONS:
			var n := act(slot, a)
			if not InputMap.has_action(n):
				InputMap.add_action(n, 0.25)
	# Godot's ui_accept/ui_cancel are keyboard-only: let every pad press (Cross/Start) and go back (Circle).
	for b in [JOY_BUTTON_A, JOY_BUTTON_START]:
		_add_ui_pad("ui_accept", b)
	_add_ui_pad("ui_cancel", JOY_BUTTON_B)
	assign(0, "any")
	Input.joy_connection_changed.connect(func(_d, _c): pads_changed.emit())


func _add_ui_pad(action: String, button: int) -> void:
	var e := InputEventJoypadButton.new()
	e.device = -1
	e.button_index = button
	InputMap.action_add_event(action, e)


func act(slot: int, a: String) -> String:
	return "p%d_%s" % [slot, a]


func pad_map() -> Dictionary:
	var m: Dictionary = PAD_DEFAULT.duplicate(true)
	var saved: Dictionary = Save.data.get("pad_map", {})
	for k in saved:
		if m.has(k) and saved[k] is Array and not saved[k].is_empty():
			m[k] = saved[k].map(func(v): return int(v))
	return m


func set_pad_button(action: String, button: int) -> void:
	Save.data["pad_map"][action] = [button]
	Save.save_game()
	refresh()


func reset_pad_map() -> void:
	Save.data["pad_map"] = {}
	Save.save_game()
	refresh()


func refresh() -> void:
	for slot in MAX_PLAYERS:
		if slot_device[slot] != "":
			assign(slot, slot_device[slot])


func clear(slot: int) -> void:
	slot_device[slot] = ""
	for a in ACTIONS:
		InputMap.action_erase_events(act(slot, a))


func assign(slot: int, device: String) -> void:
	clear(slot)
	slot_device[slot] = device
	if device == "any" or device == "kb":
		for a in KEYS:
			for k in KEYS[a]:
				var e := InputEventKey.new()
				e.physical_keycode = k
				InputMap.action_add_event(act(slot, a), e)
		var bm := InputEventMouseButton.new()
		bm.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event(act(slot, "bat"), bm)
	if device == "any":
		_bind_pad(slot, -1)
	elif device.begins_with("pad"):
		_bind_pad(slot, int(device.substr(3)))


func _bind_pad(slot: int, dev: int) -> void:
	var m := pad_map()
	for a in m:
		for b in m[a]:
			var e := InputEventJoypadButton.new()
			e.device = dev
			e.button_index = b
			InputMap.action_add_event(act(slot, a), e)
	for a in PAD_DPAD:
		var e := InputEventJoypadButton.new()
		e.device = dev
		e.button_index = PAD_DPAD[a]
		InputMap.action_add_event(act(slot, a), e)
	for a in AXES:
		var mo := InputEventJoypadMotion.new()
		mo.device = dev
		mo.axis = AXES[a][0]
		mo.axis_value = AXES[a][1]
		InputMap.action_add_event(act(slot, a), mo)


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		using_pad = true
	elif e is InputEventKey or e is InputEventMouseButton:
		using_pad = false


func slot_uses_pad(slot: int) -> bool:
	var dev: String = slot_device[clampi(slot, 0, MAX_PLAYERS - 1)]
	return dev.begins_with("pad") or (dev == "any" and using_pad)


## Button label for hints: "E" on keyboard, "○" on a pad (following the remap).
func hint(action: String, slot := 0) -> String:
	if slot_uses_pad(slot):
		var m := pad_map()
		if m.has(action) and not m[action].is_empty():
			var b := int(m[action][0])
			return BTN_SHORT.get(b, "B%d" % b)
		return "?"
	return KEY_NAMES.get(action, "?")


func device_label(device: String) -> String:
	match device:
		"any":
			return "Keyboard / Any Pad"
		"kb":
			return "Keyboard"
	if device.begins_with("pad"):
		var id := int(device.substr(3))
		var n := Input.get_joy_name(id)
		return "Pad %d%s" % [id + 1, (" - " + n.left(20)) if n != "" else ""]
	return "-"


## Which device produced a "join" press: Space/Enter on the keyboard, Cross/Start on a pad.
func join_device(e: InputEvent) -> String:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		return "kb"
	if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_A, JOY_BUTTON_START]:
		return "pad%d" % e.device
	return ""


func pads() -> Array:
	return Input.get_connected_joypads()
