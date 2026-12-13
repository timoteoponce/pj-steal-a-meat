class_name Pen
extends Node3D
## A kid's base: a fenced yard with grills. Stolen meat dropped here cooks, then hatches into a
## Meat Buddy that earns coins every second. The player's pen also has a collect pad (step on it
## to bank the earnings) and a lock button (laser bars keep thieves out for a while).
## A player's entries ARE their saved pen (Save.prof(slot)["pen"]), so it is the same in every
## stage. In 2-player games each player has a pen (and money) of their own.

const W := 14.0
const D := 10.0
const SLOT_POS := [
	Vector2(-4.5, 2.6), Vector2(-1.5, 2.6), Vector2(1.5, 2.6), Vector2(4.5, 2.6),
	Vector2(-4.5, 0.2), Vector2(4.5, 0.2), Vector2(-1.5, 0.2), Vector2(1.5, 0.2),
	Vector2(-4.5, -2.2), Vector2(4.5, -2.2), Vector2(-1.5, -2.2), Vector2(1.5, -2.2),
]
const LOCK_TIME := 40.0
const LOCK_COOLDOWN := 25.0

var stage: Stage
var owner_actor: Actor
var is_player := false
var color := Color.WHITE
var entries: Array = []
var capacity := 4
var locked_t := 0.0
var lock_cd := 0.0
var _slots: Array = []  # [{root, item, label, smoke, kind}]
var _bank_label: Label3D
var _lock_label: Label3D
var _lasers: Node3D
var _pad_mat: StandardMaterial3D
var _t := 0.0
var _on_pad := false
var _on_lock := false
var slot := 0  # whose saved pen (players only)
var alarm_t := 0.0  # a thief got in: the owner's HUD points here


func setup(st: Stage, pos: Vector3, col: Color, nm: String, player: bool, s := 0) -> void:
	stage = st
	slot = s
	position = pos
	color = col
	is_player = player
	if player:
		entries = Save.prof(slot)["pen"]
		capacity = Save.slots(slot)
	else:
		capacity = 4
	_build_fence(nm)
	_refresh_slots()


## A banner for this pen's owner only.
func _tell(text: String, col: Color, dur: float) -> void:
	if owner_actor and owner_actor.is_player:
		stage.hud_of(owner_actor).message(text, col, dur)


func gate_position() -> Vector3:
	return global_position + Vector3(0, 0, -D * 0.5 - 1.0)


func center() -> Vector3:
	return global_position


func collect_pad_position() -> Vector3:
	return global_position + Vector3(-4.0, 0, -D * 0.5 - 2.6)


func lock_pad_position() -> Vector3:
	return global_position + Vector3(4.0, 0, -D * 0.5 - 2.6)


func contains(p: Vector3) -> bool:
	return Rect2(global_position.x - W * 0.5, global_position.z - D * 0.5 - 1.0, W, D + 1.0).has_point(Vector2(p.x, p.z))


func slot_world(i: int) -> Vector3:
	var s: Vector2 = SLOT_POS[i]
	return global_position + Vector3(s.x, 0, s.y)


func _build_fence(nm: String) -> void:
	var lm := LegoMesh.new()
	var post := LegoMesh.key(color.darkened(0.15))
	var rail := LegoMesh.key(Color("#f4f4f4"))
	var hw := W * 0.5
	var hd := D * 0.5
	# floor
	lm.box(LegoMesh.key(Color("#b98f5e")), Transform3D(Basis(), Vector3(0, 0.03, 0)), Vector3(W, 0.06, D), true, 1.0)
	# fence: back, sides, and the front with a 4 m gate
	var segs := [
		[Vector3(-hw, 0, hd), Vector3(hw, 0, hd)],
		[Vector3(-hw, 0, -hd), Vector3(-hw, 0, hd)],
		[Vector3(hw, 0, -hd), Vector3(hw, 0, hd)],
		[Vector3(-hw, 0, -hd), Vector3(-2.0, 0, -hd)],
		[Vector3(2.0, 0, -hd), Vector3(hw, 0, -hd)],
	]
	for s in segs:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var len := a.distance_to(b)
		var mid := (a + b) * 0.5
		var along_x := absf(b.x - a.x) > 0.1
		var n := int(len / 1.6) + 1
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			lm.box(post, Transform3D(Basis(), p + Vector3(0, 0.55, 0)), Vector3(0.3, 1.1, 0.3), true, 0.3)
		for h in [0.45, 0.85]:
			lm.box(rail, Transform3D(Basis(), mid + Vector3(0, h, 0)), Vector3(len if along_x else 0.14, 0.14, 0.14 if along_x else len))
		var gp := global_position + mid
		stage.add_solid(gp, Vector3(len if along_x else 0.3, 1.1, 0.3 if along_x else len))
	# gate arch with the owner's name
	for sx in [-1.0, 1.0]:
		lm.box(post, Transform3D(Basis(), Vector3(sx * 2.2, 1.4, -hd)), Vector3(0.4, 2.8, 0.4), true, 0.4)
	lm.box(LegoMesh.key(color), Transform3D(Basis(), Vector3(0, 2.9, -hd)), Vector3(4.8, 0.6, 0.3), true, 0.4)
	# flag at the back corner
	lm.cylinder(LegoMesh.key(Color("#dddddd")), Transform3D(Basis(), Vector3(hw - 0.4, 2.5, hd - 0.4)), 0.06, 5.0, 8)
	lm.box(LegoMesh.key(color), Transform3D(Basis(), Vector3(hw - 1.1, 4.5, hd - 0.4)), Vector3(1.3, 0.8, 0.05))
	add_child(lm.to_instance())
	var sign := Label3D.new()
	sign.text = nm
	sign.font = UI.font()
	sign.font_size = 72
	sign.pixel_size = 0.006
	sign.outline_size = 16
	sign.modulate = Color.WHITE
	sign.outline_modulate = color.darkened(0.6)
	sign.position = Vector3(0, 2.9, -hd - 0.2)
	sign.rotation.y = PI
	add_child(sign)
	if not is_player:
		return
	# collect pad + lock button (player only)
	var pad := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.2
	cm.bottom_radius = 1.3
	cm.height = 0.2
	pad.mesh = cm
	_pad_mat = StandardMaterial3D.new()
	_pad_mat.albedo_color = Color("#2fd15a")
	_pad_mat.emission_enabled = true
	_pad_mat.emission = Color("#1a8f3a")
	pad.material_override = _pad_mat
	add_child(pad)
	pad.global_position = collect_pad_position() + Vector3(0, 0.1, 0)
	_bank_label = _label3d(Color("#7dff8a"), 60)
	add_child(_bank_label)
	_bank_label.global_position = collect_pad_position() + Vector3(0, 2.0, 0)
	var lp := LegoMesh.new()
	lp.cylinder(LegoMesh.key(Color("#444a55")), Transform3D(Basis(), Vector3(0, 0.1, 0)), 1.0, 0.2, 16)
	lp.cylinder(LegoMesh.glow(Color("#ff3355")), Transform3D(Basis(), Vector3(0, 0.25, 0)), 0.7, 0.15, 16)
	var lmi := lp.to_instance()
	add_child(lmi)
	lmi.global_position = lock_pad_position()
	_lock_label = _label3d(Color("#ff8fa3"), 48)
	add_child(_lock_label)
	_lock_label.global_position = lock_pad_position() + Vector3(0, 1.6, 0)
	_lasers = Node3D.new()
	var la := LegoMesh.new()
	for h in [0.4, 0.9, 1.4, 1.9]:
		la.box(LegoMesh.glow(Color("#ff2244")), Transform3D(Basis(), Vector3(0, h, -hd)), Vector3(4.0, 0.06, 0.06))
	_lasers.add_child(la.to_instance(false))
	_lasers.visible = false
	add_child(_lasers)


func _label3d(col: Color, size: int) -> Label3D:
	var l := Label3D.new()
	l.font = UI.font()
	l.font_size = size
	l.pixel_size = 0.006
	l.outline_size = 14
	l.modulate = col
	l.outline_modulate = Color(0.05, 0.06, 0.1)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	return l


## Rebuilds the grills (after buying a bigger pen) and the item on each one.
func _refresh_slots() -> void:
	for s in _slots:
		s["root"].queue_free()
	_slots.clear()
	capacity = Save.slots(slot) if is_player else capacity
	for i in capacity:
		var root := Node3D.new()
		add_child(root)
		root.global_position = slot_world(i)
		var lm := LegoMesh.new()
		lm.box(LegoMesh.key(Color("#555b66")), Transform3D(Basis(), Vector3(0, 0.3, 0)), Vector3(1.8, 0.6, 1.8), true, 0.45)
		lm.box(LegoMesh.key(Color("#2b2f36")), Transform3D(Basis(), Vector3(0, 0.62, 0)), Vector3(1.5, 0.05, 1.5))
		for k in 4:
			lm.box(LegoMesh.glow(Color("#ff6a1a")), Transform3D(Basis(), Vector3(-0.54 + k * 0.36, 0.66, 0)), Vector3(0.06, 0.03, 1.4))
		root.add_child(lm.to_instance())
		var smoke := CPUParticles3D.new()
		smoke.amount = 6
		smoke.lifetime = 1.4
		smoke.direction = Vector3.UP
		smoke.spread = 15.0
		smoke.initial_velocity_min = 0.8
		smoke.initial_velocity_max = 1.4
		smoke.gravity = Vector3(0, 0.3, 0)
		smoke.mesh = Fx.piece("plate")
		smoke.angular_velocity_min = -180
		smoke.angular_velocity_max = 180
		smoke.color_initial_ramp = Fx._gradient([Color("#d9dde2"), Color("#bfc5cc"), Color("#f4f4f4")])
		var sc := Curve.new()
		sc.add_point(Vector2(0, 0.6))
		sc.add_point(Vector2(0.5, 1.3))
		sc.add_point(Vector2(1, 0.0))
		smoke.scale_amount_curve = sc
		smoke.position.y = 0.9
		smoke.emitting = false
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(smoke)
		var label := _label3d(Color.WHITE, 36)
		label.position.y = 2.2
		root.add_child(label)
		_slots.append({"root": root, "item": null, "label": label, "smoke": smoke, "kind": ""})
	for i in entries.size():
		_show_entry(i)


func _show_entry(i: int) -> void:
	if i >= _slots.size():
		return
	var s: Dictionary = _slots[i]
	if s["item"]:
		s["item"].queue_free()
		s["item"] = null
	s["kind"] = ""
	s["smoke"].emitting = false
	s["label"].text = ""
	if i >= entries.size():
		return
	var e: Dictionary = entries[i]
	var cooked := float(e["cook"]) <= 0.0
	var node: Node3D
	if cooked:
		node = MeatModel.buddy(e["meat"], 0.9 + 0.3 * float(e["size"]))
		node.position = Vector3(0, 0.65, 0)
		s["kind"] = "buddy"
	else:
		node = MeatModel.build(e["meat"], 0.8 + 0.3 * float(e["size"]))
		node.position = Vector3(0, 0.85, 0)
		s["smoke"].emitting = true
		s["kind"] = "cook"
	s["root"].add_child(node)
	s["item"] = node


func free_slots() -> int:
	return capacity - entries.size()


## Puts a meat on a free grill. When the pen is full, the weakest buddy is sold to make room if
## the new meat is worth more. Returns false when it does not fit.
func add(meat_id: String, size: float) -> bool:
	if entries.size() >= capacity:
		var weakest := -1
		var wv := 1e12
		for i in entries.size():
			var v := Catalog.income(entries[i]["meat"], float(entries[i]["size"]))
			if v < wv:
				wv = v
				weakest = i
		if weakest < 0 or wv >= Catalog.income(meat_id, size):
			return false
		var sold: Dictionary = entries[weakest]
		var price := Catalog.income(sold["meat"], float(sold["size"])) * 15.0
		entries.remove_at(weakest)
		if is_player:
			Save.add_coins(price, slot)
			Fx.float_text(stage, slot_world(weakest) + Vector3.UP * 2, "SOLD +%s" % Catalog.money(price), Color("#7dff8a"))
		for k in range(weakest, entries.size() + 1):
			_show_entry(k)
	entries.append({"meat": meat_id, "size": size, "cook": float(Catalog.meat(meat_id)["cook"])})
	_show_entry(entries.size() - 1)
	var i := entries.size() - 1
	Fx.burst(stage, slot_world(i) + Vector3.UP, [Catalog.rarity_color(meat_id), Color.WHITE, color], 14)
	if is_player:
		Sfx.play("sizzle", 1.0, -4.0)
		Save.save_game()
	return true


## Index of a cooking meat a thief standing at p can grab, or -1.
func stealable_at(p: Vector3, reach := 2.2) -> int:
	if locked_t > 0.0:
		return -1
	var best := -1
	var bd := reach
	for i in entries.size():
		if float(entries[i]["cook"]) > 0.0:
			var d := slot_world(i).distance_to(Vector3(p.x, 0, p.z))
			if d < bd:
				bd = d
				best = i
	return best


func has_stealable() -> bool:
	if locked_t > 0.0:
		return false
	for e in entries:
		if float(e["cook"]) > 0.0:
			return true
	return false


func take(i: int) -> Dictionary:
	var e: Dictionary = entries[i]
	entries.remove_at(i)
	for k in range(i, entries.size() + 1):
		_show_entry(k)
	if is_player:
		Save.save_game()
	return e


func _process(dt: float) -> void:
	alarm_t = maxf(alarm_t - dt, 0.0)
	_t += dt
	lock_cd = maxf(lock_cd - dt, 0.0)
	if locked_t > 0.0:
		locked_t -= dt
		if locked_t <= 0.0:
			lock_cd = LOCK_COOLDOWN
			if is_player:
				Sfx.play("unlock")
				_tell("Your pen is UNLOCKED", Color("#ffb3c0"), 1.6)
	if _lasers:
		_lasers.visible = locked_t > 0.0
		if _lasers.visible:
			_lasers.position.y = sin(_t * 6.0) * 0.03
	var near := stage.near_player(global_position, 20.0)
	var income := 0.0
	for i in entries.size():
		var e: Dictionary = entries[i]
		var cook := float(e["cook"])
		if cook > 0.0:
			cook -= dt
			e["cook"] = cook
			if cook <= 0.0:
				_hatch(i)
			elif near and i < _slots.size():
				var lab: Label3D = _slots[i]["label"]
				lab.text = "%s\n%ds" % [Catalog.meat(e["meat"])["name"], ceili(cook)]
				lab.modulate = Catalog.rarity_color(e["meat"])
		else:
			income += Catalog.income(e["meat"], float(e["size"]))
			if near and i < _slots.size() and _slots[i]["item"]:
				var it: Node3D = _slots[i]["item"]
				it.position.y = 0.65 + absf(sin(_t * 4.0 + i)) * 0.18
				it.rotation.y = sin(_t * 1.3 + i) * 0.6
				var lab: Label3D = _slots[i]["label"]
				lab.text = "%s/s" % Catalog.money(Catalog.income(e["meat"], float(e["size"])))
				lab.modulate = Color("#7dff8a")
	if is_player:
		Save.prof(slot)["bank"] = float(Save.prof(slot)["bank"]) + income * dt
		_update_pads()


func _hatch(i: int) -> void:
	_show_entry(i)
	if i < _slots.size():
		var p := slot_world(i) + Vector3.UP
		Fx.burst(stage, p, [Catalog.rarity_color(entries[i]["meat"]), Color.WHITE, Color("#ffe14a")], 20, 8.0)
		Fx.dust(stage, p, 8, Color(1, 1, 1, 0.8), 1.3)
		if is_player:
			Sfx.play("hatch")
			var e: Dictionary = entries[i]
			_tell("A %s BUDDY is ready! +%s/s" % [Catalog.meat(e["meat"])["name"].to_upper(), Catalog.money(Catalog.income(e["meat"], float(e["size"])))], Color("#7dff8a"), 2.4)
			stage.tip("collect", "Buddies make money! Step on the GREEN PAD by your pen to collect it.", 2)
			Save.save_game()


func _update_pads() -> void:
	var bank := float(Save.prof(slot)["bank"])
	_bank_label.text = "%s\nCOLLECT" % Catalog.money(bank)
	_pad_mat.emission_energy_multiplier = 0.6 + 0.5 * sin(_t * 4.0) if bank >= 1.0 else 0.2
	if locked_t > 0.0:
		_lock_label.text = "LOCKED %ds" % ceili(locked_t)
	elif lock_cd > 0.0:
		_lock_label.text = "LOCK in %ds" % ceili(lock_cd)
	else:
		_lock_label.text = "STEP TO LOCK"
	if stage.players.is_empty():
		return
	var close := stage.near_player(gate_position(), 16.0)
	_bank_label.visible = close or bank >= 1.0
	_lock_label.visible = close
	var on_pad := false
	var on_lock := false
	for x in stage.players:
		var pl: Actor = x
		if pl != owner_actor or pl.global_position.y >= 1.0:
			continue  # only the owner can collect or lock
		on_pad = on_pad or Vector2(pl.global_position.x - collect_pad_position().x, pl.global_position.z - collect_pad_position().z).length() < 1.5
		on_lock = on_lock or Vector2(pl.global_position.x - lock_pad_position().x, pl.global_position.z - lock_pad_position().z).length() < 1.3
	if on_pad and not _on_pad and bank >= 1.0:
		collect()
	_on_pad = on_pad
	if on_lock and not _on_lock:
		lock()
	_on_lock = on_lock


func collect() -> void:
	var bank := floorf(float(Save.prof(slot)["bank"]))
	if bank < 1.0:
		return
	Save.prof(slot)["bank"] = float(Save.prof(slot)["bank"]) - bank
	Save.add_coins(bank, slot)
	Save.save_game()
	Sfx.play("cash")
	Fx.coins(stage, collect_pad_position() + Vector3.UP * 0.3, clampi(int(bank / 5.0) + 6, 6, 30))
	Fx.float_text(stage, collect_pad_position() + Vector3.UP * 2.6, "+%s" % Catalog.money(bank), Color("#7dff8a"), 120)
	stage.hud_of(owner_actor).bump_coins()


func lock() -> void:
	if locked_t > 0.0 or lock_cd > 0.0:
		if lock_cd > 0.0 and is_player:
			Sfx.play("denied", 1.0, -6.0)
		return
	locked_t = LOCK_TIME
	Sfx.play("lock")
	Fx.ring(stage, gate_position(), Color(1, 0.2, 0.3, 0.8), 4.0)
	if is_player:
		_tell("PEN LOCKED for %ds! Thieves can't get in." % int(LOCK_TIME), Color("#ff8fa3"), 2.0)
