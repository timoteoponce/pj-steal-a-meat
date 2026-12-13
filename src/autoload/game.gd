extends Node
## Global game flow: screen routing and the current session (which stage, autoplay for tests).

const SCREENS := {
	"title": "res://src/ui/title_screen.gd",
	"kids": "res://src/ui/kid_select.gd",
	"stages": "res://src/ui/stage_select.gd",
	"settings": "res://src/ui/settings_screen.gd",
	"controls": "res://src/ui/controls_screen.gd",
	"players": "res://src/ui/players_screen.gd",
	"play": "res://src/world/stage.gd",
}

var main: Node
var current: Node
var stage_id := "sara"
## 1 = solo, 2 = co-op split-screen. devices[i] is player i's Controls device.
var players := 1
var devices: Array = ["any"]
## Testing: a bot drives the player (see --autoplay / --demo).
var autopilot := false
## Testing: quit after this many seconds of play, printing a summary.
var test_seconds := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	autopilot = "--autoplay" in args or "--demo" in args
	if "--seconds" in args:
		test_seconds = float(args[args.find("--seconds") + 1])


func goto(screen: String, params := {}) -> void:
	get_tree().paused = false
	if current and is_instance_valid(current):
		current.queue_free()
	var script: GDScript = load(SCREENS[screen])
	var node: Node = script.new()
	if node.has_method("setup"):
		node.setup(params)
	current = node
	main.add_child(node)


func set_solo() -> void:
	players = 1
	devices = ["any"]
	Controls.clear(1)
	Controls.assign(0, "any")


func set_duo(d0: String, d1: String) -> void:
	players = 2
	devices = [d0, d1]
	Controls.assign(0, d0)
	Controls.assign(1, d1)


func kid_of(slot: int) -> String:
	return str(Save.data["kid2"] if slot == 1 else Save.data["kid"])


func play(stage: String) -> void:
	stage_id = stage
	goto("play")
