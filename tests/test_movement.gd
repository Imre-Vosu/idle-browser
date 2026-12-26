extends SceneTree
## Replays the walk recorded by the server and checks that the client's copy of
## the movement code ends up in exactly the same places:
##   godot --headless --path . --script tests/test_movement.gd

var _failures := 0


func _initialize() -> void:
	var recorded: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/movement_cases.json"))
	var steps: Array = recorded.steps
	for a in Movement.ANGLES:
		_check(Vector2i(int(steps[a][0]), int(steps[a][1])), Movement._steps[a], "step table, angle %d" % a)

	var movement := Movement.new(recorded)
	var at := Rules.to_units(Vector2(recorded.spawn[0], recorded.spawn[1]))
	for i in recorded.angles.size():
		at = movement.step(at, int(recorded.angles[i]))
		if not _check(Vector2i(int(recorded.path[i][0]), int(recorded.path[i][1])), at, "walk, step %d" % i):
			break

	for file in DirAccess.get_files_at("res://shared/maps"):
		_test_paths(file.get_basename())
	print("%d steps replayed, %d failures" % [recorded.angles.size(), _failures])
	quit(1 if _failures > 0 else 0)


## Routes on a real map must be walkable and reach their goal.
func _test_paths(map_name: String) -> void:
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://shared/maps/%s.json" % map_name))
	var movement := Movement.new(map)
	var started := Time.get_ticks_usec()
	var finder := Pathfinder.new(movement)
	print("%s: pathfinder ready in %.1f ms" % [map_name, (Time.get_ticks_usec() - started) / 1000.0])
	var random := RandomNumberGenerator.new()
	random.seed = 1
	var at := Rules.to_units(Vector2(map.spawn[0], map.spawn[1]))
	var free := 0
	var reached := 0
	var slowest := 0
	var total := 0
	for i in 300:
		var goal := Vector2(random.randf_range(0, map.width), random.randf_range(0, map.height))
		started = Time.get_ticks_usec()
		var route := finder.find(Rules.to_pixels(at), goal)
		var took := Time.get_ticks_usec() - started
		slowest = maxi(slowest, took)
		total += took
		at = _walk(movement, at, route, "%s, route %d" % [map_name, i])
		if movement.is_free(Rules.to_units(goal), Pathfinder.MARGIN):
			free += 1
			if Rules.to_pixels(at).distance_to(goal) <= Walker.CLOSE_ENOUGH:
				reached += 1
	print("%d of %d free goals reached" % [reached, free])
	print("routes took %.2f ms on average, %.2f ms at worst" % [total / 300000.0, slowest / 1000.0])
	_check(free, reached, "%s, free goals reached" % map_name)

	for exit: Dictionary in map.exits:
		var area := Rect2(exit.area[0], exit.area[1], exit.area[2] - exit.area[0], exit.area[3] - exit.area[1])
		at = _walk(movement, at, finder.find(Rules.to_pixels(at), area.get_center()), "%s, doorway" % map_name)
		_check(true, area.has_point(Rules.to_pixels(at)), "%s, tapping the doorway to %s walks into it" % [map_name, exit.map])


func _walk(movement: Movement, from: Vector2i, route: PackedVector2Array, what: String) -> Vector2i:
	var at := from
	for point in route:
		for tick in 2000:
			if Rules.to_pixels(at).distance_to(point) <= Walker.CLOSE_ENOUGH:
				break
			var before := at
			at = movement.step(at, Movement.angle_of(point - Rules.to_pixels(at)))
			if at == before:
				break
		_check(true, Rules.to_pixels(at).distance_to(point) <= Walker.CLOSE_ENOUGH, "%s gets stuck at %s" % [what, at])
	return at


func _check(expected: Variant, actual: Variant, what: String) -> bool:
	if expected == actual:
		return true
	_failures += 1
	printerr("FAILED %s: expected %s, got %s" % [what, expected, actual])
	return false
