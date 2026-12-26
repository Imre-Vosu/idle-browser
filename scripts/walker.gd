class_name Walker
extends RefCounted
## Decides which way our own player wants to walk: keys first, then the route
## from the last tap.

## Pixels. One step is 3, so this can't overshoot forever.
const CLOSE_ENOUGH := 2.0

var _finder: Pathfinder
var _route := PackedVector2Array()
var _last_position := Vector2.INF


func _init(finder: Pathfinder) -> void:
	_finder = finder


func walk_to(from: Vector2, goal: Vector2) -> void:
	_route = _finder.find(from, goal)
	_last_position = Vector2.INF


func stop() -> void:
	_route.clear()


func is_walking() -> bool:
	return not _route.is_empty()


## Called once per tick. Returns an angle, or -1 to stand still.
func next_angle(position: Vector2, keys: Vector2) -> int:
	if keys != Vector2.ZERO:
		stop()
		return Movement.angle_of(keys)
	while is_walking() and position.distance_to(_route[0]) <= CLOSE_ENOUGH:
		_route.remove_at(0)
	if not is_walking():
		return -1
	if position == _last_position: # Blocked, so give up.
		stop()
		return -1
	_last_position = position
	return Movement.angle_of(_route[0] - position)
