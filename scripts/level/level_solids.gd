class_name LevelSolids
## Works out what is solid in a [Level] and where its doorways are, for the file in
## shared/maps that the server and the client's movement prediction both use.
##
## Solid is everything without ground, and the foot of whatever stands on it.

const MAPS := "res://shared/maps/"
## Solid areas are made of cells of this size.
const CELL := Vector2i(2, 4)
## How far back a pillar's foot goes. Pillars in a row leave no gaps this way.
const DEEP := 16


## Whole cells, row by row: 1 is solid.
static func cells(level: Level) -> PackedByteArray:
	var across := size_in_cells(level)
	var result := PackedByteArray()
	result.resize(across.x * across.y)
	for y in across.y:
		var row := (y * CELL.y + CELL.y / 2) * level.size.x + CELL.x / 2
		for x in across.x:
			if level.ground[row + x * CELL.x] == 0:
				result[y * across.x + x] = 1
	var free: Array[Rect2i] = []
	for object in level.objects:
		for area in _blocked_by(object):
			_fill(result, across, area, 1)
		free.append_array(_kept_free_by(object))
	for area in free: # No pillar can close a doorway.
		_fill(result, across, area, 0, level)
	for object in level.objects:
		for area in _closed_by(object):
			_fill(result, across, area, 1)
	return result


static func size_in_cells(level: Level) -> Vector2i:
	return level.size / CELL


## The solid cells joined into rectangles, in pixels.
static func rects(level: Level) -> Array[Rect2i]:
	var across := size_in_cells(level)
	var solid := cells(level)
	var result: Array[Rect2i] = []
	var open := {} # Solids that reach down to the row above, by left and right edge.
	for y in across.y:
		var next := {}
		var row := y * across.x
		var x := 0
		while x < across.x:
			var from := x
			while x < across.x and solid[row + x] == 1:
				x += 1
			if x == from:
				x += 1
				continue
			var span := Vector2i(from, x)
			if open.has(span):
				next[span] = open[span]
				result[open[span]].size.y += CELL.y
			else:
				next[span] = result.size()
				result.append(Rect2i(from * CELL.x, y * CELL.y, (x - from) * CELL.x, CELL.y))
		open = next
	return result


## The doorways, as areas in which someone leaves.
static func leaving_area(object: Dictionary) -> Rect2i:
	match object.kind:
		"door":
			return Rect2i(object.x - LevelArt.DOOR_WIDTH / 2, object.y - LevelArt.DOOR_DEPTH, LevelArt.DOOR_WIDTH, LevelArt.DOOR_DEPTH - 2)
		"passage":
			return LevelArt.passage(object, LevelArt.PASSAGE_LENGTH - LevelArt.LEAVE_DEPTH, LevelArt.PASSAGE_LENGTH)
	return Rect2i(object.x, object.y, object.w, object.h)


## What goes into shared/maps.
static func map_data(level: Level) -> Dictionary:
	var arrivals := {}
	for object in level.of_kind("arrival"):
		arrivals[object.name] = [object.x, object.y]
	var exits := []
	for object in level.objects:
		if LevelKinds.layer_of(object) == "Doorways" and leads_somewhere(level, object):
			exits.append({"area": _ends(leaving_area(object)), "map": object.to, "to": object.arrive})
	var start := level.spawn()
	return {
		"width": level.size.x, "height": level.size.y, "spawn": [int(start.x), int(start.y)],
		"arrivals": arrivals, "exits": exits, "solids": rects(level).map(_ends),
	}


## False for a doorway that has to stay closed for now.
static func leads_somewhere(level: Level, object: Dictionary) -> bool:
	return object.to != "" and object.arrive in arrivals_in(object.to, level)


## Names of the arrival markers in a map, also one that isn't a level.
static func arrivals_in(map_name: String, open_level: Level = null) -> PackedStringArray:
	if open_level != null and open_level.name == map_name:
		return PackedStringArray(open_level.of_kind("arrival").map(func(object: Dictionary) -> String: return object.name))
	var text := FileAccess.get_file_as_string(MAPS + map_name + ".json") if map_name != "" else ""
	var data: Variant = JSON.parse_string(text) if text != "" else null
	return PackedStringArray(data.arrivals.keys()) if data is Dictionary else PackedStringArray()


## Things to put right, worst first. Those that start with "!" would keep the
## server from starting.
static func problems(level: Level) -> PackedStringArray:
	var grave := PackedStringArray()
	var others := PackedStringArray()
	var movement := Movement.new(map_data(level))
	if level.of_kind("spawn").size() != 1:
		grave.append("!The level needs one start point")
		return grave
	var reached := _reached(movement, level.spawn())
	if reached.is_empty():
		grave.append("!The start point is inside something solid")
	var names := {}
	for object in level.of_kind("arrival"):
		var at := Vector2(object.x, object.y)
		if names.has(object.name):
			grave.append("!Two arrival markers are called %s" % object.name)
		names[object.name] = true
		if not movement.is_free(Rules.to_units(at)):
			grave.append("!Arrival marker %s is inside something solid" % object.name)
		elif not reached.is_empty() and not _is_reached(reached, Rect2(at, Vector2.ZERO).grow(8.0)):
			others.append("You can't walk from arrival marker %s to the start point" % object.name)
		for way in level.objects:
			if LevelKinds.layer_of(way) == "Doorways" and leads_somewhere(level, way) and Rect2(leaving_area(way)).grow(0.1).has_point(at):
				grave.append("!Arrival marker %s is inside a doorway" % object.name)
	for file in DirAccess.get_files_at(MAPS): # Doorways from elsewhere that would lead nowhere now.
		if not file.ends_with(".json") or file.get_basename() == level.name:
			continue
		for way: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(MAPS + file)).exits:
			if way.map == level.name and not names.has(way.to):
				grave.append("!%s leads to an arrival marker %s, which isn't here" % [file.get_basename(), way.to])
	for object in level.objects:
		if LevelKinds.layer_of(object) != "Doorways" or object.to == "":
			continue
		var what := "%s to %s" % [LevelKinds.ALL[object.kind].label, object.to]
		if not leads_somewhere(level, object):
			others.append("%s stays closed: pick where it arrives" % what)
		elif not reached.is_empty() and not _is_reached(reached, leaving_area(object)):
			others.append("%s can't be reached on foot" % what)
	grave.append_array(others)
	return grave


## Places you can walk to, every few pixels.
static func _reached(movement: Movement, from: Vector2) -> Dictionary:
	const STRIDE := 4
	var start := Vector2i(from / STRIDE)
	var result := {}
	if not movement.is_free(Rules.to_units(from)):
		return result
	var next: Array[Vector2i] = [start]
	result[start] = true
	while not next.is_empty():
		var at: Vector2i = next.pop_back()
		for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var to := at + step
			if not result.has(to) and movement.is_free(Rules.to_units(Vector2(to * STRIDE))):
				result[to] = true
				next.append(to)
	return result


static func _is_reached(reached: Dictionary, area: Rect2) -> bool:
	const STRIDE := 4
	for y in range(ceili(area.position.y / STRIDE), floori(area.end.y / STRIDE) + 1):
		for x in range(ceili(area.position.x / STRIDE), floori(area.end.x / STRIDE) + 1):
			if reached.has(Vector2i(x, y)):
				return true
	return false


static func _blocked_by(object: Dictionary) -> Array[Rect2i]:
	match object.kind:
		"pillar":
			if object.solid:
				return [foot(object)]
		"block":
			return [Rect2i(object.x, object.y, object.w, object.h)]
		"prop":
			var result: Array[Rect2i] = []
			if object.solid:
				for area: Rect2i in LevelArt.prop(object.scene).solids:
					result.append(Rect2i(area.position + Vector2i(object.x, object.y), area.size))
			return result
		"door": # The rocks beside the opening.
			var side := (LevelArt.DOOR.x - LevelArt.DOOR_WIDTH) / 2
			return [
				Rect2i(object.x - LevelArt.DOOR.x / 2, object.y - DEEP, side, DEEP),
				Rect2i(object.x + LevelArt.DOOR_WIDTH / 2, object.y - DEEP, side, DEEP),
			]
	return []


## The part of a pillar you can't walk through.
static func foot(object: Dictionary) -> Rect2i:
	var width: int = LevelArt.WIDTHS[object.look] - 4
	# One that runs into the dark stands beyond the edge of the ground, not on it.
	var top: int = object.y - (LevelArt.SUNK if object.dark else DEEP)
	return Rect2i(object.x - width / 2, top, width, DEEP)


static func _kept_free_by(object: Dictionary) -> Array[Rect2i]:
	match object.kind:
		"door":
			return [Rect2i(object.x - LevelArt.DOOR_WIDTH / 2, object.y - DEEP, LevelArt.DOOR_WIDTH, DEEP + LevelArt.OVERLAP)]
		"passage":
			return [LevelArt.passage(object, 0, LevelArt.PASSAGE_LENGTH)]
	return []


## Doorways that lead nowhere have an opening, but nobody gets through.
static func _closed_by(object: Dictionary) -> Array[Rect2i]:
	if object.get("to", "") != "":
		return []
	match object.kind:
		"door":
			return [Rect2i(object.x - LevelArt.DOOR_WIDTH / 2, object.y - DEEP, LevelArt.DOOR_WIDTH, DEEP)]
		"passage":
			return [LevelArt.passage(object, LevelArt.PASSAGE_LENGTH - 26, LevelArt.PASSAGE_LENGTH)]
	return []


static func _fill(solid: PackedByteArray, across: Vector2i, area: Rect2i, value: int, only_ground: Level = null) -> void:
	var from := ((Vector2(area.position) / Vector2(CELL)).round() as Vector2i).clamp(Vector2i.ZERO, across)
	var to := ((Vector2(area.end) / Vector2(CELL)).round() as Vector2i).clamp(Vector2i.ZERO, across)
	for y in range(from.y, to.y):
		for x in range(from.x, to.x):
			if only_ground == null or only_ground.surface_at(x * CELL.x + 1, y * CELL.y + 2) > 0:
				solid[y * across.x + x] = value


static func _ends(rect: Rect2i) -> Array:
	return [rect.position.x, rect.position.y, rect.end.x, rect.end.y]
