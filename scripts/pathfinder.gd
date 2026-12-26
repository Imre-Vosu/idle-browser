class_name Pathfinder
extends RefCounted
## Finds a walkable route for tap-to-move.

const CELL := 8
## Units to keep from solid things, so rounding never snags us on a corner.
const MARGIN := 24

var _movement: Movement
var _grid := AStarGrid2D.new()


func _init(movement: Movement) -> void:
	_movement = movement
	_grid.region = Rect2i(Vector2i.ZERO, Vector2i(Rules.to_pixels(movement.size)) / CELL)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = Vector2(CELL, CELL) / 2
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for y in _grid.region.size.y:
		for x in _grid.region.size.x:
			var cell := Vector2i(x, y)
			_grid.set_point_solid(cell, not _is_clear(_grid.get_point_position(cell)))


## Points to walk through, in pixels. If the goal can't be reached, the route
## ends as close to it as possible.
func find(from: Vector2, to: Vector2) -> PackedVector2Array:
	if _is_clear(to) and _is_line_clear(from, to):
		return PackedVector2Array([to])
	var start := _nearest_open(_cell_of(from))
	var goal := _cell_next_to(to) if _is_clear(to) else _cell_of(to)
	var route := PackedVector2Array([from])
	route.append_array(_corners(_grid.get_id_path(start, goal, true)))
	if _is_clear(to) and _is_line_clear(route[-1], to):
		route.append(to)
	return _straighten(route)


## Only the cells where the path turns. Checking every cell is far slower.
func _corners(path: Array[Vector2i]) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in path.size():
		if i == 0 or i == path.size() - 1 or path[i] - path[i - 1] != path[i + 1] - path[i]:
			result.append(_grid.get_point_position(path[i]))
	return result


## Drops every point that can be skipped by walking in a straight line.
func _straighten(route: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	var at := 0
	while at < route.size() - 1:
		var next := route.size() - 1
		while next > at + 1 and not _is_line_clear(route[at], route[next]):
			next -= 1
		result.append(route[next])
		at = next
	return result


func _is_line_clear(from: Vector2, to: Vector2) -> bool:
	var samples := ceili(from.distance_to(to) / 3.0)
	for i in range(1, samples):
		if not _is_clear(from.lerp(to, float(i) / samples)):
			return false
	return true


func _is_clear(point: Vector2) -> bool:
	return _movement.is_free(Rules.to_units(point), MARGIN)


func _cell_of(point: Vector2) -> Vector2i:
	return Vector2i(point / CELL).clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)


## In a tight corner, the cell a goal is in may be blocked or out of reach of it.
func _cell_next_to(goal: Vector2) -> Vector2i:
	var cell := _cell_of(goal)
	var best := cell
	var best_distance := INF
	for y in range(-1, 2):
		for x in range(-1, 2):
			var near := cell + Vector2i(x, y)
			if not _grid.is_in_boundsv(near) or _grid.is_point_solid(near):
				continue
			var distance := _grid.get_point_position(near).distance_to(goal)
			if distance < best_distance and _is_line_clear(_grid.get_point_position(near), goal):
				best = near
				best_distance = distance
	return best


## Standing right against a wall can put us in a cell whose centre is blocked.
func _nearest_open(cell: Vector2i) -> Vector2i:
	if not _grid.is_point_solid(cell):
		return cell
	var best := cell
	var best_distance := INF
	for y in range(-2, 3):
		for x in range(-2, 3):
			var near := cell + Vector2i(x, y)
			var distance := Vector2(x, y).length()
			if distance < best_distance and _grid.is_in_boundsv(near) and not _grid.is_point_solid(near):
				best = near
				best_distance = distance
	return best
