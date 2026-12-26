extends SceneTree
## Checks every level made in the level editor:
##   godot --headless --path . --script tests/test_levels.gd

var _failures := 0


func _initialize() -> void:
	for level_name in Level.names():
		var level := Level.open(level_name)
		_check(level != null, "%s can be read" % level_name)
		if level == null:
			continue
		_check(level.to_text() == FileAccess.get_file_as_string(Level.path_of(level_name)), "%s stays the same when it is saved" % level_name)
		for problem in LevelSolids.problems(level):
			_check(not problem.begins_with("!"), "%s: %s" % [level_name, problem.trim_prefix("!")])
		# Compared as text, because numbers from a file are never whole.
		var known: Variant = JSON.parse_string(FileAccess.get_file_as_string(LevelSolids.MAPS + level_name + ".json"))
		var now: Variant = JSON.parse_string(JSON.stringify(LevelSolids.map_data(level)))
		_check(known == now, "%s: shared/maps is up to date. If not, run tools/export_maps.gd" % level_name)
	_test_resize()
	print("%d levels, %d failures" % [Level.names().size(), _failures])
	quit(1 if _failures > 0 else 0)


func _test_resize() -> void:
	var level := Level.create("test", Vector2i(20, 10))
	level.fill_row(5, 8, 12, 1)
	level.add({"kind": "spawn", "x": 9, "y": 5})
	level.resize(Vector2i(30, 14), Vector2i(4, 2))
	_check(level.ground.size() == 30 * 14 and level.ground.count(1) == 4 and level.surface_at(12, 7) == 1, "ground moves when a level grows")
	_check(level.spawn() == Vector2(13, 7), "so does what stands on it")
	level.resize(Vector2i(20, 10), Vector2i(-4, -2))
	_check(level.surface_at(8, 5) == 1 and level.surface_at(11, 5) == 1 and level.ground.count(1) == 4, "and back when it shrinks")


func _check(good: bool, what: String) -> void:
	if not good:
		_failures += 1
		printerr("FAILED ", what)
