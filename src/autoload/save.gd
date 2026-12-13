extends Node
## Persistent profile: coins, upgrades, the pen (meats cooking + Meat Buddies), unlocked stages,
## chosen kid and settings. Test runs use a throwaway file so they never touch real progress.
## Player 2 has a wallet and pen of their own in data["p2"]: every economy function takes a slot
## (0 = player 1, the top-level keys; 1 = player 2). Stages unlocked and settings are shared.

const PATH := "user://steal_a_meat_save.json"
const TEST_PATH := "user://steal_a_meat_test_save.json"
const VERSION := 1
## Buddies keep earning while the game is closed, at this rate, for at most OFFLINE_CAP seconds.
const OFFLINE_RATE := 0.5
const OFFLINE_CAP := 3600.0

var data := {}
var path := PATH
var offline_earned := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--demo" in args or "--autoplay" in args or "--screen" in args or "--test" in args or OS.has_environment("SAM_DEBUG"):
		path = TEST_PATH
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	load_game()


func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"coins": 0.0,
		"bank": 0.0,  # earned by buddies, waiting on the collect pad
		"earned_total": 0.0,
		"steals": 0,
		"upgrades": {"speed": 0, "jump": 0, "slots": 0},
		"traps": 3,
		"kid": "ulises",
		"kid2": "charlie",  # player 2 in 2-player co-op
		"pad_map": {},
		"unlocked": ["sara"],
		"pen": [],  # [{meat, size, cook (seconds left; <= 0 means it is a buddy)}]
		"p2": wallet_defaults(),
		"last_seen": 0,
		"tips": {},
		"settings": {"music": 0.7, "sfx": 0.9, "fullscreen": false, "tips": true, "cam_sens": 1.0, "stop_motion": true},
	}


## The per-player part of a profile (player 2's lives in data["p2"]).
func wallet_defaults() -> Dictionary:
	return {"coins": 0.0, "bank": 0.0, "earned_total": 0.0, "steals": 0,
		"upgrades": {"speed": 0, "jump": 0, "slots": 0}, "traps": 3, "pen": []}


## Player 1's wallet is the top level of data; player 2's is data["p2"].
func prof(slot := 0) -> Dictionary:
	return data["p2"] if slot == 1 else data


func load_game() -> void:
	data = defaults()
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			for k in parsed:
				if data.has(k) and typeof(data[k]) == TYPE_DICTIONARY and parsed[k] is Dictionary:
					data[k].merge(parsed[k], true)
				else:
					data[k] = parsed[k]
	if not Catalog.KIDS.has(str(data["kid"])):
		data["kid"] = "ulises"
	if not Catalog.KIDS.has(str(data["kid2"])):
		data["kid2"] = "charlie"
	if not data["pad_map"] is Dictionary:
		data["pad_map"] = {}
	if not data["p2"] is Dictionary:
		data["p2"] = wallet_defaults()
	var w := wallet_defaults()
	for k in w:
		if not data["p2"].has(k):
			data["p2"][k] = w[k]
	for slot in 2:
		var pr := prof(slot)
		var pen: Array = []
		for e in pr["pen"]:
			if e is Dictionary and Catalog.MEATS.has(str(e.get("meat", ""))):
				pen.append({"meat": str(e["meat"]), "size": float(e.get("size", 1.0)), "cook": float(e.get("cook", 0.0))})
		pr["pen"] = pen.slice(0, slots(slot))
	_offline_income()
	apply_settings()


func _offline_income() -> void:
	var last := int(data.get("last_seen", 0))
	var now := int(Time.get_unix_time_from_system())
	data["last_seen"] = now
	if last <= 0 or now <= last:
		return
	var away := minf(float(now - last), OFFLINE_CAP)
	for slot in 2:
		var pr := prof(slot)
		var earned := income_per_sec(slot) * away * OFFLINE_RATE
		# meats left cooking finish while you are away
		for e in pr["pen"]:
			e["cook"] = float(e["cook"]) - float(now - last)
		if earned >= 1.0:
			if slot == 0:
				offline_earned = earned
			pr["bank"] = float(pr["bank"]) + earned


func save_game() -> void:
	data["last_seen"] = int(Time.get_unix_time_from_system())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))


func setting(key: String, def = null):
	return data["settings"].get(key, def)


func set_setting(key: String, value) -> void:
	data["settings"][key] = value
	apply_settings()
	save_game()


func apply_settings() -> void:
	var fs: bool = data["settings"].get("fullscreen", false)
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
	Figure.stop_motion = bool(data["settings"].get("stop_motion", true))
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.apply_volumes()


# ------------------------------------------------------------------ economy

func coins(slot := 0) -> float:
	return float(prof(slot)["coins"])


func add_coins(n: float, slot := 0) -> void:
	var pr := prof(slot)
	pr["coins"] = coins(slot) + n
	pr["earned_total"] = float(pr["earned_total"]) + maxf(n, 0.0)


func spend(n: float, slot := 0) -> bool:
	if coins(slot) < n:
		return false
	prof(slot)["coins"] = coins(slot) - n
	save_game()
	return true


func level(up: String, slot := 0) -> int:
	return int(prof(slot)["upgrades"].get(up, 0))


func buy_upgrade(up: String, slot := 0) -> bool:
	var u: Dictionary = Catalog.UPGRADES[up]
	var lvl := level(up, slot) if up != "traps" else 0
	if up != "traps" and lvl >= int(u["max"]):
		return false
	if not spend(Catalog.upgrade_cost(up, lvl), slot):
		return false
	if up == "traps":
		prof(slot)["traps"] = int(prof(slot)["traps"]) + 3
	else:
		prof(slot)["upgrades"][up] = lvl + 1
	save_game()
	return true


func slots(slot := 0) -> int:
	return Catalog.START_SLOTS + level("slots", slot)


func is_unlocked(stage_id: String) -> bool:
	return data["unlocked"].has(stage_id)


func unlock_stage(stage_id: String) -> bool:
	if is_unlocked(stage_id):
		return true
	if not spend(float(Catalog.stage(stage_id)["unlock"])):
		return false
	data["unlocked"].append(stage_id)
	save_game()
	return true


func income_per_sec(slot := 0) -> float:
	var t := 0.0
	for e in prof(slot)["pen"]:
		if float(e["cook"]) <= 0.0:
			t += Catalog.income(e["meat"], float(e["size"]))
	return t


func tip_count(id: String) -> int:
	return int(data["tips"].get(id, 0))


func tip_shown(id: String) -> void:
	data["tips"][id] = tip_count(id) + 1
