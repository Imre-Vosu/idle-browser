@tool
extends RefCounted
## Turns a map scene, or a level from the level editor, into the file that the server and the client's movement
## prediction both use: what is solid, and where the doorways are.
##
## Solid things are tiles whose "solid" custom data is on, rectangle collision
## shapes on StaticBody2D nodes, and everything around the floor of a CaveRoom.
## Doorways are MapExit nodes, and the markers under "Arrivals" are where
## doorways from other maps lead to.

const SCENES := "res://scenes/maps/"
const OUTPUT := "res://shared/maps/"


static func export_map(scene_path: String) -> bool:
	var map_name := scene_path.get_file().get_basename()
	if Level.exists(map_name):
		push_warning("%s is made in the level editor now, so saving this scene changes nothing in the game" % map_name)
		return true
	var scene := ResourceLoader.load(scene_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if scene == null:
		push_error("Could not load map scene %s" % scene_path)
		return false
	var root := scene.instantiate()
	var ground := root.get_node_or_null("Ground") as TileMapLayer
	var room := root.get_node_or_null("Room") as CaveRoom
	var spawn := root.get_node_or_null("Spawn") as Node2D
	if (ground == null and room == null) or spawn == null:
		push_error("%s needs a TileMapLayer named Ground or a CaveRoom named Room, and a Marker2D named Spawn" % scene_path)
		root.free()
		return false

	var solids: Array[Rect2i] = []
	if room != null:
		solids.append_array(room.solids())
	for layer: TileMapLayer in root.find_children("*", "TileMapLayer", true, false):
		solids.append_array(_solid_tiles(layer))
	for shape: CollisionShape2D in root.find_children("*", "CollisionShape2D", true, false):
		var box := shape.shape as RectangleShape2D
		var where := _transform_in(root, shape)
		if box == null or not is_zero_approx(where.get_rotation()):
			push_error("%s: %s must be an unrotated rectangle; skipped" % [scene_path, root.get_path_to(shape)])
			continue
		var rect := where * Rect2(-box.size / 2, box.size)
		var top_left := Vector2i(rect.position.floor())
		solids.append(Rect2i(top_left, Vector2i(rect.end.ceil()) - top_left))

	var arrivals := {}
	if root.has_node("Arrivals"):
		for marker: Node2D in root.get_node("Arrivals").get_children():
			arrivals[marker.name] = _pair(_transform_in(root, marker).origin)
	var exits := []
	for exit: MapExit in root.find_children("*", "MapExit", true, false):
		if exit is CaveDoorway and not (exit as CaveDoorway).is_open():
			continue
		exits.append({"area": _corners(exit.area()), "map": exit.to_map, "to": exit.arrive_at})

	var spawn_at := spawn.position
	var size := room.size if room != null else ground.get_used_rect().end * ground.tile_set.tile_size
	root.free()
	return write(map_name, {
		"width": size.x, "height": size.y, "spawn": _pair(spawn_at),
		"arrivals": arrivals, "exits": exits, "solids": solids.map(_corners),
	})


## The same for a level from the level editor.
static func export_level(level: Level) -> bool:
	return write(level.name, LevelSolids.map_data(level))


static func write(map_name: String, map: Dictionary) -> bool:
	var lines := PackedStringArray([
		'\t"width": %d' % map.width,
		'\t"height": %d' % map.height,
		'\t"spawn": %s' % JSON.stringify(map.spawn),
		'\t"arrivals": %s' % JSON.stringify(map.arrivals),
		'\t"exits": %s' % _list(map.exits),
		'\t"solids": %s' % _list(map.solids),
	])
	var output := OUTPUT + map_name + ".json"
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("Could not write %s" % output)
		return false
	file.store_string("{\n%s\n}\n" % ",\n".join(lines))
	file.close()
	print("Exported %d solid areas and %d doorways to %s" % [map.solids.size(), map.exits.size(), output])
	return true


## One entry per line, so that changes are easy to compare.
static func _list(entries: Array) -> String:
	if entries.is_empty():
		return "[]"
	return "[\n%s\n\t]" % ",\n".join(entries.map(func(entry: Variant) -> String: return "\t\t" + JSON.stringify(entry)))


static func _pair(point: Vector2) -> Array:
	return [roundi(point.x), roundi(point.y)]


static func _corners(rect: Rect2i) -> Array:
	return [rect.position.x, rect.position.y, rect.end.x, rect.end.y]


## Joins solid tiles into rows, then joins equal rows that touch.
static func _solid_tiles(layer: TileMapLayer) -> Array[Rect2i]:
	var solid := {}
	for cell in layer.get_used_cells():
		var data := layer.get_cell_tile_data(cell)
		if data != null and data.has_custom_data("solid") and data.get_custom_data("solid"):
			solid[cell] = true
	var cells: Array = solid.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var rects: Array[Rect2i] = []
	for cell: Vector2i in cells:
		if solid.has(cell + Vector2i.LEFT):
			continue
		var width := 1
		while solid.has(cell + Vector2i(width, 0)):
			width += 1
		var row := Rect2i(cell, Vector2i(width, 1))
		var above := rects.find_custom(func(r: Rect2i) -> bool:
			return r.position.x == row.position.x and r.size.x == width and r.end.y == row.position.y)
		if above >= 0:
			rects[above].size.y += 1
		else:
			rects.append(row)
	var tile := layer.tile_set.tile_size
	for i in rects.size():
		rects[i] = Rect2i(rects[i].position * tile, rects[i].size * tile)
	return rects


static func _transform_in(root: Node, node: Node2D) -> Transform2D:
	var result := node.transform
	var parent := node.get_parent()
	while parent != root:
		if parent is Node2D:
			result = (parent as Node2D).transform * result
		parent = parent.get_parent()
	return result
