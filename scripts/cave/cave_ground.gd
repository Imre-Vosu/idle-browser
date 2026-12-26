@tool
class_name CaveGround
extends RefCounted
## Paints the ground of a [CaveRoom] as one picture: dirt, moss, steps and shadows.
##
## Pixel by pixel, instead of with polygons, whose edges would be finer than the
## pixels of everything else.

const FLOOR := preload("res://assets/cave/floor.png")
const PATCHES := preload("res://assets/cave/patches.png")
const SLABS := preload("res://assets/cave/slabs.png")
const PATCH := Vector2i(40, 24)
const SLAB := Vector2i(48, 18)
## Widths of the slabs in the picture, as drawn by tools/draw_cave.py.
const SLAB_WIDTHS: Array[int] = [44, 40, 36, 33, 30, 27, 24, 21, 18, 15]
const STEP := 11

const SHADE := Color(0.13, 0.07, 0.13, 0.32)
const HALF_SHADE := Color(0.13, 0.07, 0.13, 0.17)
## Everything is lit from the top left, so that is where the shadows come from.
const TO_THE_LIGHT := Vector2(-0.55, -0.835)
## The floor goes on for a bit under the walls.
const UNDER_WALLS := 9.0

var image: Image

var _room: CaveRoom
var _outline: CaveOutline
var _moss: FastNoiseLite
var _under: Array[PackedVector2Array]
var _random := RandomNumberGenerator.new()


## [param painted] is the floor together with the ground inside openings.
func _init(room: CaveRoom, outline: CaveOutline, painted: Array[PackedVector2Array], moss: FastNoiseLite) -> void:
	_room = room
	_outline = outline
	_moss = moss
	_random.seed = room.variation
	_under = _widened(painted)
	image = _dirt()
	_grow_moss()
	for flight in room.stairs():
		_lay_steps(flight)
	_keep_to_the_floor(image)
	image.blend_rect(_shadows(), Rect2i(Vector2i.ZERO, outline.size), Vector2i.ZERO)


## A picture the size of the room, or of something in it.
static func blank(size: Vector2i) -> Image:
	return Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)


static func pixels(texture: Texture2D) -> Image:
	var result := texture.get_image()
	result.convert(Image.FORMAT_RGBA8)
	return result


func _dirt() -> Image:
	var tile := pixels(FLOOR)
	var across := tile.get_width()
	var picture := blank(_outline.size)
	for y in _outline.size.y:
		for span in CaveOutline.spans(_under, y, _outline.size.x):
			var x := span.x
			while x < span.y:
				var width := mini(across - x % across, span.y - x)
				picture.blit_rect(tile, Rect2i(x % across, y % tile.get_height(), width, 1), Vector2i(x, y))
				x += width
	return picture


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
			var at := place.at - place.outward * _random.randf_range(-2, 9)
			var kind := _random.randi_range(0, patches.get_width() / PATCH.x - 1)
			image.blend_rect(patches, Rect2i(Vector2i(kind * PATCH.x, 0), PATCH), Vector2i(at) - PATCH / 2)


## Rows of loose slabs. No two lie level, and at both ends some lie out in the dirt.
func _lay_steps(flight: CaveStairs) -> void:
	var slabs := pixels(SLABS)
	var top := int(flight.position.y) - 3
	var rows := ceili((flight.size.y + 4.0) / STEP)
	for row in rows:
		var y := top + row * STEP
		var between := flight.sides(y + STEP / 2.0)
		var x := between.x - _random.randf_range(3, 9)
		var last := row == rows - 1
		while x < between.y + 2.0:
			var kind := _random.randi_range(0 if not last else 4, SLAB_WIDTHS.size() - 3)
			if x + SLAB_WIDTHS[kind] > between.y - 6.0: # Just one more, that fits.
				while kind < SLAB_WIDTHS.size() - 1 and x + SLAB_WIDTHS[kind] > between.y + 9.0:
					kind += 1
			var uneven := 3 if row == 0 or last else 1
			if not last or _random.randf() < 0.75:
				_lay_slab(slabs, kind, Vector2(x, y + _random.randi_range(-uneven, uneven)))
			x += SLAB_WIDTHS[kind] - _random.randi_range(0, 2) + (_random.randi_range(1, 7) if last else 0)
	for end: Array in [[flight.position.y - 7, 2], [flight.position.y + flight.size.y + 3, 3]]:
		var between := flight.sides(end[0])
		for i: int in end[1]:
			var x := lerpf(between.x + 4, between.y - 16, (i + _random.randf()) / end[1])
			_lay_slab(slabs, _random.randi_range(7, 9), Vector2(x, end[0] + _random.randf_range(-4, 3)))


func _lay_slab(slabs: Image, kind: int, at: Vector2) -> void:
	var cell := kind + (SLAB_WIDTHS.size() if _random.randf() < 0.5 else 0)
	var beside := (SLAB.x - SLAB_WIDTHS[kind]) / 2
	image.blend_rect(slabs, Rect2i(Vector2i(cell * SLAB.x, 0), SLAB), Vector2i(at) - Vector2i(beside, 0))


## Every place along the wall that keeps the light out throws a shadow away from
## the light, as far as the wall is high. That way it is whole in every corner.
func _shadows() -> Image:
	var picture := blank(_outline.size)
	for softer: Array in [[4.0, HALF_SHADE], [0.0, SHADE]]:
		_random.seed = _room.variation
		for loop in _outline.loops:
			var ragged := 0.0
			for i in loop.size():
				var place: CaveOutline.Edge = loop[i]
				if i % 3 == 0:
					ragged = clampf(ragged + _random.randf_range(-2, 2), -3, 3)
				var open := _beside_a_door(place.at)
				if open < 0.15 or place.outward.dot(TO_THE_LIGHT) < 0.04:
					continue
				var length: float = (clampf(5.0 + place.height * 0.2, 8.0, 17.0) + ragged + softer[0]) * open
				var at := place.at + TO_THE_LIGHT * UNDER_WALLS
				for step in range(0, int(length + UNDER_WALLS), 2):
					picture.fill_rect(Rect2i(Vector2i(at - TO_THE_LIGHT * step), Vector2i(3, 3)), softer[1])
	_keep_to_the_floor(picture)
	return picture


## Nothing keeps the light out of an opening, so the shadow ends before it.
func _beside_a_door(at: Vector2) -> float:
	var result := 1.0
	for door in _room.doorways():
		if door.direction == CaveDoorway.Direction.UP and absf(at.y - door.position.y) < 20.0:
			result = minf(result, smoothstep(door.width / 2.0 - 2.0, door.width / 2.0 + 26.0, absf(at.x - door.position.x)))
	return result


func _keep_to_the_floor(picture: Image) -> void:
	for y in _outline.size.y:
		var from := 0
		for span in CaveOutline.spans(_under, y, _outline.size.x) + [Vector2i(_outline.size.x, 0)]:
			picture.fill_rect(Rect2i(from, y, span.x - from, 1), Color.TRANSPARENT)
			from = span.y


static func _widened(outlines: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var way_round := Geometry2D.is_polygon_clockwise(outlines[0])
	for outline in outlines:
		if Geometry2D.is_polygon_clockwise(outline) == way_round:
			result.append_array(Geometry2D.offset_polygon(outline, UNDER_WALLS))
		else: # Rock in the middle of the floor.
			var island := outline.duplicate()
			island.reverse()
			result.append_array(Geometry2D.offset_polygon(island, -UNDER_WALLS))
	return result
