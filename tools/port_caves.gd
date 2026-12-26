extends SceneTree
## Turns the rooms that were made with CaveRoom into levels for the level editor:
##   godot --headless --path . --script tools/port_caves.gd -- cave_bend cave_hollow
##
## Overwrites those levels, so anything changed in the editor since is lost. That
## is why it only does the ones you name.

const LEAD_TO := {CaveDoorway.Direction.DOWN: 0, CaveDoorway.Direction.LEFT: 1, CaveDoorway.Direction.RIGHT: 2}


## Builds the walls as always, and writes down everything it puts up.
class Walls extends CaveWalls:
	var placed: Array[Dictionary] = []

	func _pillar(foot: Vector2, height: float, variant := -1, sorted_at := foot.y) -> void:
		if variant < 0:
			variant = _pick()
		var before := _pieces.size()
		super(foot, height, variant, sorted_at)
		foot = foot.round()
		_note(before, {
			"kind": "pillar", "x": int(foot.x), "y": int(foot.y), "look": variant, "dark": false,
			"h": int(clampf(roundf(height), 14.0, BODY)), "depth": roundi(sorted_at) - int(foot.y),
		})

	func _hanging(foot: Vector2, height: float, variant: int) -> void:
		var before := _pieces.size()
		super(foot, height, variant)
		foot = foot.round()
		_note(before, {
			"kind": "pillar", "x": int(foot.x), "y": int(foot.y) + LevelArt.SUNK, "look": variant, "dark": true,
			"h": int(roundf(height)) + LevelArt.SUNK, "depth": 0,
		})

	## The moss and vines are only known as parts of the pictures.
	func _note(index: int, object: Dictionary) -> void:
		var moss_row := TOP + BODY + FRONT
		for part: Array in _pieces[index].parts:
			var from: Rect2i = part[1]
			if part[0] == _plant_art:
				object.vine = from.position.x / VINE.x + 1
				object.vine_x = part[2].x - object.x
			elif part[0] == _pillar_art and from.position.y >= moss_row:
				if from.position.y == moss_row + MOSSY * 2:
					object.climb = true
				else:
					object.moss = 2 if from.position.y == moss_row + MOSSY else 1
		if object.depth != 0:
			object.shadow = false # Behind the darkness inside an opening.
		placed.append(object)

	func note_the_rest() -> void:
		for piece in _pieces:
			var from: Rect2i = piece.parts[0][1]
			var corner: Vector2i = piece.parts[0][2]
			if piece.parts[0][0] == _stone_art:
				_note_small("stone", from.position.x / STONE.x, corner + Vector2i(STONE.x / 2, STONE.y), piece.at)
			elif piece.parts[0][0] == _plant_art:
				_note_small("plant", (from.position.x - VINES.size() * VINE.x) / PLANT.x, corner + Vector2i(PLANT.x / 2, PLANT.y), piece.at)

	func _note_small(kind: String, look: int, at: Vector2i, sorted: Vector2i) -> void:
		placed.append({"kind": kind, "look": look, "x": at.x, "y": at.y, "depth": sorted.y - at.y})


## The same for the ground.
class Ground extends CaveGround:
	static var placed: Array[Dictionary] = []

	func under() -> Array[PackedVector2Array]:
		return _under

	func _grow_moss() -> void:
		var patches := pixels(PATCHES)
		for loop in _outline.loops:
			var gap := 0.0
			for place: CaveOutline.Edge in loop:
				gap -= CaveOutline.SPACING
				var amount := _moss.get_noise_2dv(place.at)
				if gap > 0.0 or amount < 0.04 or place.stairs != null:
					continue
				gap = _random.randf_range(9, 26) * (1.4 - amount)
				var at := Vector2i(place.at - place.outward * _random.randf_range(-2, 9))
				var kind := _random.randi_range(0, patches.get_width() / PATCH.x - 1)
				placed.append({"kind": "moss", "look": kind, "x": at.x, "y": at.y})

	func _lay_slab(_slabs: Image, kind: int, at: Vector2) -> void:
		var cell := kind + (SLAB_WIDTHS.size() if _random.randf() < 0.5 else 0)
		var corner := Vector2i(at) - Vector2i((SLAB.x - SLAB_WIDTHS[kind]) / 2, 0)
		placed.append({"kind": "slab", "look": cell, "x": corner.x + SLAB.x / 2, "y": corner.y})


func _initialize() -> void:
	for map_name in OS.get_cmdline_user_args():
		_port(map_name)
	quit()


func _port(map_name: String) -> void:
	var map: Node2D = load("res://scenes/maps/%s.tscn" % map_name).instantiate()
	var room: CaveRoom = map.get_node("Room")
	var level := Level.create(map_name, room.size)

	# As in CaveRoom._build.
	var moss := FastNoiseLite.new()
	moss.seed = room.variation + 1
	moss.frequency = 0.012
	var outline := CaveOutline.new(room.size, room.floor_outlines())
	var walls := Walls.new(room, outline, moss)
	Ground.placed.clear()
	var ground := Ground.new(room, outline, room.floor_outlines(true), moss)
	walls.build(ground.image).free()
	walls.note_the_rest()

	var dirt := LevelArt.surface_number("dirt")
	for y in level.size.y:
		for span in CaveOutline.spans(ground.under(), y, level.size.x):
			level.fill_row(y, span.x, span.y, dirt)
	for object: Dictionary in Ground.placed + walls.placed:
		level.add(object)
	for door in room.doorways():
		var object := {"x": roundi(door.position.x), "y": roundi(door.position.y), "to": door.to_map, "arrive": door.arrive_at}
		if door.direction == CaveDoorway.Direction.UP:
			object.kind = "door"
		else:
			object.merge({"kind": "passage", "way": LEAD_TO[door.direction], "w": door.width})
		level.add(object)
	for marker: Node2D in map.get_node("Arrivals").get_children():
		level.add({"kind": "arrival", "name": str(marker.name), "x": roundi(marker.position.x), "y": roundi(marker.position.y)})
	var spawn: Vector2 = (map.get_node("Spawn") as Node2D).position
	level.add({"kind": "spawn", "x": roundi(spawn.x), "y": roundi(spawn.y)})
	map.free()
	level.save()
	print("%s: %d objects" % [map_name, level.objects.size()])
	for problem in LevelSolids.problems(level):
		print("  ", problem)
