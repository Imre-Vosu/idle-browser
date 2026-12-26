@tool
class_name CaveRoom
extends Node2D
## A cave room, built from the shapes, doorways and stairs placed under it.
##
## Change those and the floor and walls are drawn again, also in the editor. Put
## a Marker2D by a back wall to make it higher there. See docs/Tech/Cave Rooms.md.

const DARKNESS := Color("15101a")
## Solid areas follow the edge of the floor in rows of this many pixels.
const SOLID_ROW := 4

## Size of the whole map, in pixels.
@export var size := Vector2i(800, 640)
## Changes the rocks and plants, but not the shape of the room.
@export var variation := 1

var _built := 0


func _ready() -> void:
	y_sort_enabled = true
	_build()
	set_process(Engine.is_editor_hint())


func _process(_delta: float) -> void:
	if _fingerprint() != _built:
		_build()


func shapes(kind: CaveShape.Kind) -> Array[CaveShape]:
	var result: Array[CaveShape] = []
	for child in get_children():
		if child is CaveShape and (child as CaveShape).kind == kind and (child as CaveShape).polygon.size() > 2:
			result.append(child)
	return result


func doorways() -> Array[CaveDoorway]:
	var result: Array[CaveDoorway] = []
	result.assign(get_children().filter(func(child: Node) -> bool: return child is CaveDoorway))
	return result


func stairs() -> Array[CaveStairs]:
	var result: Array[CaveStairs] = []
	result.assign(get_children().filter(func(child: Node) -> bool: return child is CaveStairs))
	return result


## Outlines of the floor, and of the rock that stands free in the middle of it.
## A point is on the floor if it is inside an odd number of them.
func floor_outlines(with_openings := false) -> Array[PackedVector2Array]:
	return _join(doorways().filter(func(door: CaveDoorway) -> bool:
		return with_openings or door.direction != CaveDoorway.Direction.UP).map(func(door: CaveDoorway) -> Rect2: return door.passage()))


## Everything you can't walk on, for the map export.
func solids() -> Array[Rect2i]:
	var outlines := _join(doorways().map(func(door: CaveDoorway) -> Rect2: return door.walkable()))
	var result: Array[Rect2i] = []
	var open := {} # Solids that reach down to the row above, by left and right edge.
	for top in range(0, size.y, SOLID_ROW):
		var next := {}
		var from := 0
		var edges := CaveOutline.crossings(outlines, top + SOLID_ROW / 2.0, 2)
		edges.append(size.x)
		for i in range(0, edges.size(), 2):
			var span := Vector2i(from, edges[i])
			if i + 1 < edges.size():
				from = edges[i + 1]
			if span.y <= span.x:
				continue
			if open.has(span):
				next[span] = open[span]
				result[open[span]].size.y += SOLID_ROW
			else:
				next[span] = result.size()
				result.append(Rect2i(span.x, top, span.y - span.x, SOLID_ROW))
		open = next
	return result


func _join(passages: Array) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	for shape in shapes(CaveShape.Kind.FLOOR):
		pieces.append(shape.outline())
	for flight in stairs():
		pieces.append(flight.outline())
	for rect: Rect2 in passages:
		pieces.append(_corners(rect))

	var floors: Array[PackedVector2Array] = []
	for piece in pieces:
		var separate: Array[PackedVector2Array] = []
		for other in floors:
			if Geometry2D.intersect_polygons(piece, other).is_empty():
				separate.append(other)
			else:
				piece = Geometry2D.merge_polygons(piece, other)[0]
		separate.append(piece)
		floors = separate
	for rock in shapes(CaveShape.Kind.ROCK):
		var left: Array[PackedVector2Array] = []
		for piece in floors:
			left.append_array(Geometry2D.clip_polygons(piece, rock.outline()))
		floors = left
	return floors


static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


func _build() -> void:
	_built = _fingerprint()
	for child in get_children(true):
		if child.has_meta("built"):
			remove_child(child)
			child.queue_free()

	var moss := FastNoiseLite.new()
	moss.seed = variation + 1
	moss.frequency = 0.012
	var outline := CaveOutline.new(size, floor_outlines())
	var walls := CaveWalls.new(self, outline, moss)
	var ground := CaveGround.new(self, outline, floor_outlines(true), moss)

	var below := Node2D.new()
	below.z_index = -10
	# Far beyond the map, so that a big screen never shows an edge.
	var backdrop := Polygon2D.new()
	backdrop.polygon = _corners(Rect2(Vector2.ZERO, size).grow(2000.0))
	backdrop.color = DARKNESS
	below.add_child(backdrop)
	var picture := Sprite2D.new()
	picture.texture = ImageTexture.create_from_image(ground.image)
	picture.centered = false
	below.add_child(picture)
	for door in doorways():
		if door.direction != CaveDoorway.Direction.UP:
			_keep_out_of_the_scene(_darkness_in(door))
	_keep_out_of_the_scene(below)
	_keep_out_of_the_scene(walls.build(ground.image))


func _keep_out_of_the_scene(node: Node) -> void:
	node.set_meta("built", true)
	add_child(node, false, INTERNAL_MODE_BACK)


## A passage gets darker until you can't see where it goes.
static func _darkness_in(door: CaveDoorway) -> Sprite2D:
	const REACH := 72
	const SIDE := 74 # Covers the wall above a passage to the side.
	const SOFT := 26.0
	var out := door.outward()
	var sideways := out.x != 0
	var half := door.width / 2 + SIDE
	var picture := Image.create_empty(REACH if sideways else half * 2, half * 2 if sideways else REACH, false, Image.FORMAT_RGBA8)
	for along in REACH:
		for across in half * 2:
			var beside := maxf(0.0, absf(across + 0.5 - half) - door.width / 2.0)
			var solid := SIDE - SOFT if sideways and across < half else SOFT
			var amount := smoothstep(0.0, 34.0, along) * (1.0 - smoothstep(solid, solid + SOFT, beside))
			var forward := along if out.x + out.y > 0 else REACH - 1 - along
			picture.set_pixel(forward if sideways else across, across if sideways else forward, Color(DARKNESS, amount))
	var sprite := Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(picture)
	sprite.z_index = 5 # Over whoever walks into it.
	sprite.position = door.position + out * (CaveDoorway.PASSAGE_LENGTH - 36 + REACH / 2.0)
	return sprite


## Changes whenever something the room is built from does.
func _fingerprint() -> int:
	var parts := [size, variation]
	for child in get_children():
		if child is CaveShape:
			parts.append([child.kind, child.wall_height, child.side_height, child.polygon, child.transform])
		elif child is CaveDoorway:
			parts.append([child.direction, child.width, child.position, child.is_open()])
		elif child is CaveStairs:
			parts.append([child.position, child.size, child.bend])
		elif child is Marker2D:
			parts.append(child.position)
	return hash(parts)
