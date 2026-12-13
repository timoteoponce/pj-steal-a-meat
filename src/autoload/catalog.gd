extends Node
## Static game data: meats (with rarities), playable kids, stages and shop upgrades.
## Tuning lives here; nothing in this file touches the scene tree.

const RARITY_NAMES := ["Common", "Uncommon", "Rare", "Epic", "Legendary", "SECRET"]
const RARITY_COLORS := [Color("#e8eef2"), Color("#5fe36a"), Color("#3fa0ff"), Color("#c25cff"), Color("#ffc928"), Color("#ff5ad1")]

## value = coins per second once cooked into a Meat Buddy; cook = seconds on the grill.
const MEATS := {
	"sausage": {"name": "Sausage", "rarity": 0, "value": 1.0, "cook": 6.0, "color": Color("#c8644a")},
	"drumstick": {"name": "Drumstick", "rarity": 0, "value": 2.0, "cook": 8.0, "color": Color("#c9803f")},
	"meatball": {"name": "Meatball", "rarity": 1, "value": 4.0, "cook": 11.0, "color": Color("#8a4a32")},
	"steak": {"name": "Steak", "rarity": 1, "value": 6.0, "cook": 14.0, "color": Color("#b8333a")},
	"ham": {"name": "Ham", "rarity": 2, "value": 12.0, "cook": 18.0, "color": Color("#e8788a")},
	"ribs": {"name": "Ribs", "rarity": 2, "value": 18.0, "cook": 22.0, "color": Color("#9c3f2a")},
	"tbone": {"name": "T-Bone", "rarity": 3, "value": 35.0, "cook": 28.0, "color": Color("#a8322c")},
	"turkey": {"name": "Roast Turkey", "rarity": 3, "value": 50.0, "cook": 32.0, "color": Color("#d18a3a")},
	"golden": {"name": "Golden T-Bone", "rarity": 4, "value": 120.0, "cook": 40.0, "color": Color("#ffcc33")},
	"megaham": {"name": "Mega Ham", "rarity": 4, "value": 160.0, "cook": 45.0, "color": Color("#ff8fa8")},
	"rainbow": {"name": "Rainbow Kebab", "rarity": 5, "value": 400.0, "cook": 50.0, "color": Color("#ff5ad1")},
}

## Playable kids, all brick figures. speed is added to the base run speed; carry_slow is the
## fraction of speed lost while holding meat; scale is the figure size.
const KIDS := {
	"ulises": {
		"name": "Ulises", "tag": "Small and SUPER strong",
		"desc": "Carries meat like it's nothing. His Power Shove sends everything flying.",
		"speed": 0.0, "jump": 1.0, "carry_slow": 0.0, "bat": 1.7, "scale": 0.9, "height": 0.92,
		"special": "POWER SHOVE", "special_cd": 9.0,
		"skin": Color("#9c6644"), "hair": Color("#21140d"), "shirt": Color("#1f9e4a"), "pants": Color("#1f3f8f"), "shoes": Color("#222222"),
		"number": "10",
	},
	"charlie": {
		"name": "Charlie", "tag": "Tall basketball star",
		"desc": "Long legs, huge jumps... and allergies! Cats make him sneeze. His ACHOO! blasts chasers away.",
		"speed": 1.2, "jump": 1.35, "carry_slow": 0.15, "bat": 1.0, "scale": 1.0, "height": 1.25,
		"special": "ACHOO!", "special_cd": 10.0,
		"skin": Color("#f6d9c8"), "hair": Color("#e8c56a"), "shirt": Color("#f07a12"), "pants": Color("#f07a12"), "shoes": Color("#f4f4f4"),
		"number": "23",
	},
	"silvan": {
		"name": "Silvan", "tag": "Baby. Energetic. ANGRY.",
		"desc": "The fastest feet in the house. His TANTRUM scares every animal away.",
		"speed": 2.2, "jump": 0.9, "carry_slow": 0.25, "bat": 0.8, "scale": 0.72, "height": 0.8,
		"special": "TANTRUM", "special_cd": 12.0,
		"skin": Color("#b07a52"), "hair": Color("#3a2416"), "shirt": Color("#e53935"), "pants": Color("#f2f2f2"), "shoes": Color("#7a4a26"),
		"number": "",
	},
}
const KID_ORDER := ["ulises", "charlie", "silvan"]

const STAGES := {
	"sara": {
		"name": "House of Sara", "level": "NOOB", "color": Color("#5fbf4a"),
		"blurb": "A cozy house full of sleepy cats. Perfect to learn!",
		"chaser": "cat", "count": 6, "speed": 5.6, "sight": 7.0, "leash": 9.0, "boss": "",
		"unlock": 0, "rivals": 2, "rival_speed": 7.2, "music": "sara",
		"pool": {"sausage": 40, "drumstick": 30, "meatball": 18, "steak": 10, "ham": 2},
		"special": ["ham", "ribs"], "spots": 5,
		# the angry owner: run speed, how far they see, seconds between fits of anger
		"owner": {"name": "Sara", "speed": 6.4, "sight": 9.0, "anger": [16.0, 28.0]},
	},
	"lucy": {
		"name": "House of Lucy", "level": "MEDIUM", "color": Color("#ffa630"),
		"blurb": "Lucy's cats are wide awake and FAST. Watch out for Big Mittens!",
		"chaser": "cat", "count": 9, "speed": 8.4, "sight": 9.0, "leash": 14.0, "boss": "mittens",
		"unlock": 750, "rivals": 3, "rival_speed": 9.0, "music": "lucy",
		"pool": {"drumstick": 18, "meatball": 24, "steak": 26, "ham": 18, "ribs": 11, "tbone": 3},
		"special": ["tbone", "turkey"], "spots": 6,
		"owner": {"name": "Lucy", "speed": 8.2, "sight": 11.0, "anger": [11.0, 20.0]},
	},
	"koga": {
		"name": "Cage of Koga", "level": "HIGH MEDIUM", "color": Color("#e5484d"),
		"blurb": "The wolf pack guards the best meat. Koga, the alpha, never sleeps.",
		"chaser": "wolf", "count": 7, "speed": 10.8, "sight": 11.0, "leash": 20.0, "boss": "koga",
		"unlock": 4000, "rivals": 3, "rival_speed": 10.5, "music": "koga",
		"pool": {"steak": 14, "ham": 24, "ribs": 25, "tbone": 20, "turkey": 13, "golden": 4},
		"special": ["golden", "megaham"], "spots": 7,
		"owner": {"name": "Keeper Gus", "speed": 9.6, "sight": 12.0, "anger": [9.0, 16.0]},
	},
}
const STAGE_ORDER := ["sara", "lucy", "koga"]

## Supers: power-up bricks that pop up at random. Anyone who touches one gets the power.
const POWERS := {
	"speed": {"name": "SUPER SPEED", "color": Color("#ffd23d"), "seconds": 8.0, "icon": ">>"},
	"ghost": {"name": "GHOST", "color": Color("#c9d6ff"), "seconds": 8.0, "icon": "?"},
	"giant": {"name": "GIANT", "color": Color("#ff5a4a"), "seconds": 10.0, "icon": "!!"},
	"magnet": {"name": "QUICK HANDS", "color": Color("#b05cff"), "seconds": 12.0, "icon": "+"},
	"shield": {"name": "SHIELD", "color": Color("#33d1ff"), "seconds": 20.0, "icon": "O"},
}
const POWER_DESC := {
	"speed": "You run much faster!",
	"ghost": "Animals and owners can't see you!",
	"giant": "Nothing can knock you over, and your bat is HUGE!",
	"magnet": "Steal meat in a flash, from farther away!",
	"shield": "Blocks the next hit!",
}

const BASE_SPEED := 8.0
const SPEED_STEP := 0.75
const JUMP_VELOCITY := 9.0

## Shop upgrades. cost(level) = base * growth^level.
const UPGRADES := {
	"speed": {"name": "Speed", "desc": "Run faster", "max": 12, "base": 40.0, "growth": 1.65},
	"jump": {"name": "Jump", "desc": "Jump higher", "max": 4, "base": 60.0, "growth": 2.0},
	"slots": {"name": "Pen Size", "desc": "One more grill spot", "max": 8, "base": 120.0, "growth": 1.8},
	"traps": {"name": "Bear Traps x3", "desc": "Drop one behind you: snares for 4s", "max": 999, "base": 75.0, "growth": 1.0},
}
const START_SLOTS := 4

const RIVAL_NAMES := ["Brick Ben", "Tiny Tom", "Stud Sue", "Pixel Pete", "Lily Lego", "Max Block", "Robbie Bricks", "Zoe Zoom"]
const RIVAL_COLORS := [Color("#3d8bff"), Color("#ffd23d"), Color("#b05cff"), Color("#ff6fb5"), Color("#33d1c4")]


func meat(id: String) -> Dictionary:
	return MEATS.get(id, MEATS["sausage"])


func kid(id: String) -> Dictionary:
	return KIDS.get(id, KIDS["ulises"])


func stage(id: String) -> Dictionary:
	return STAGES.get(id, STAGES["sara"])


func rarity_color(id: String) -> Color:
	return RARITY_COLORS[int(meat(id)["rarity"])]


## Income per second of a cooked meat of this size (bigger meat earns more).
func income(id: String, size: float) -> float:
	return float(meat(id)["value"]) * size * size


func upgrade_cost(id: String, level: int) -> int:
	var u: Dictionary = UPGRADES[id]
	return int(round(float(u["base"]) * pow(float(u["growth"]), level) / 5.0) * 5.0)


func pick_meat(stage_id: String, rng: RandomNumberGenerator) -> String:
	var pool: Dictionary = stage(stage_id)["pool"]
	var total := 0.0
	for k in pool:
		total += float(pool[k])
	var r := rng.randf() * total
	for k in pool:
		r -= float(pool[k])
		if r <= 0.0:
			return k
	return pool.keys()[0]


func roll_size(rng: RandomNumberGenerator) -> float:
	var r := rng.randf()
	if r < 0.04:
		return 2.0  # HUGE
	if r < 0.18:
		return rng.randf_range(1.4, 1.7)
	return rng.randf_range(0.8, 1.3)


static func size_word(size: float) -> String:
	if size >= 1.9:
		return "HUGE "
	if size >= 1.4:
		return "Big "
	if size < 0.9:
		return "Small "
	return ""


static func money(v: float) -> String:
	var n := int(floor(v))
	if n >= 1000000:
		return "$%.1fM" % (n / 1000000.0)
	if n >= 10000:
		return "$%.1fK" % (n / 1000.0)
	return "$%d" % n
