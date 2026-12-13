class_name NavGrid
extends RefCounted
## 1 m grid over the whole stage (AStarGrid2D) for cats, wolves and CPU kids. Walls and furniture
## mark cells solid, padded by the agent radius. World y is ignored: everything walks on y = 0.

const CELL := 1.0

var astar := AStarGrid2D.new()
var origin := Vector2.ZERO  # world x/z of cell (0, 0)
var size := Vector2i.ZERO


func _init(x0: float, z0: float, x1: float, z1: float) -> void:
	origin = Vector2(x0, z0)
	size = Vector2i(ceili((x1 - x0) / CELL), ceili((z1 - z0) / CELL))
	astar.region = Rect2i(Vector2i.ZERO, size)
	astar.cell_size = Vector2(CELL, CELL)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()


func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int(floor((p.x - origin.x) / CELL)), 0, size.x - 1), clampi(int(floor((p.z - origin.y) / CELL)), 0, size.y - 1))


func world_of(c: Vector2i) -> Vector3:
	return Vector3(origin.x + (c.x + 0.5) * CELL, 0.0, origin.y + (c.y + 0.5) * CELL)


## Marks an axis-aligned rectangle (world x/z) as solid, grown by pad on every side.
func block(x0: float, z0: float, x1: float, z1: float, pad := 0.45) -> void:
	var a := cell_of(Vector3(minf(x0, x1) - pad, 0, minf(z0, z1) - pad))
	var b := cell_of(Vector3(maxf(x0, x1) + pad - 0.001, 0, maxf(z0, z1) + pad - 0.001))
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			astar.set_point_solid(Vector2i(x, y), true)


func unblock(x0: float, z0: float, x1: float, z1: float) -> void:
	var a := cell_of(Vector3(minf(x0, x1), 0, minf(z0, z1)))
	var b := cell_of(Vector3(maxf(x0, x1) - 0.001, 0, maxf(z0, z1) - 0.001))
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			astar.set_point_solid(Vector2i(x, y), false)


func is_free(p: Vector3) -> bool:
	return not astar.is_point_solid(cell_of(p))


## Nearest free cell to p (spiral search), so agents standing in a padded cell can still path.
func nearest_free(p: Vector3) -> Vector3:
	var c := cell_of(p)
	if not astar.is_point_solid(c):
		return p
	for r in range(1, 8):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if astar.is_in_boundsv(n) and not astar.is_point_solid(n):
					return world_of(n)
	return p


## World-space path from a to b (y = 0). Empty when there is no way at all.
func path(a: Vector3, b: Vector3) -> PackedVector3Array:
	var ca := cell_of(nearest_free(a))
	var cb := cell_of(nearest_free(b))
	var ids := astar.get_id_path(ca, cb, true)
	var out := PackedVector3Array()
	for id in ids:
		out.append(world_of(id))
	if out.size() > 0:
		out.remove_at(0)
	# finish on the exact target when it is reachable
	if out.size() > 0 and is_free(b):
		out[out.size() - 1] = Vector3(b.x, 0, b.z)
	return _smooth(a, out)


## Drops waypoints that can be skipped in a straight line (string pulling).
func _smooth(a: Vector3, pts: PackedVector3Array) -> PackedVector3Array:
	if pts.size() < 3:
		return pts
	var out := PackedVector3Array()
	var cur := a
	var i := 0
	while i < pts.size():
		var j := pts.size() - 1
		while j > i and not line_clear(cur, pts[j]):
			j -= 1
		out.append(pts[j])
		cur = pts[j]
		i = j + 1
	return out


## True when the straight segment a->b crosses no solid cell.
func line_clear(a: Vector3, b: Vector3) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var n := int(ceil(d.length() / (CELL * 0.4)))
	for i in range(1, n + 1):
		var t := float(i) / n
		if astar.is_point_solid(cell_of(Vector3(a.x + d.x * t, 0, a.z + d.y * t))):
			return false
	return true


## Random free point inside a world rect (x, z, w, h).
func random_free(r: Rect2, rng: RandomNumberGenerator) -> Vector3:
	for i in 40:
		var p := Vector3(rng.randf_range(r.position.x, r.end.x), 0, rng.randf_range(r.position.y, r.end.y))
		if is_free(p):
			return p
	return nearest_free(Vector3(r.get_center().x, 0, r.get_center().y))
