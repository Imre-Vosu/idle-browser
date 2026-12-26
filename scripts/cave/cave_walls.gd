@tool
class_name CaveWalls
extends RefCounted
## Stands rock pillars along the edge of a [CaveRoom]'s floor, and grows moss,
## grass and rubble around them.
##
## At the back they are tall, and towards the front they get shorter until only
## their tops show, so that they never hide anyone.

const PILLARS := preload("res://assets/cave/pillars.png")
const PLANTS := preload("res://assets/cave/plants.png")
const RUBBLE := preload("res://assets/cave/rubble.png")
const DOOR_ROCKS := preload("res://assets/cave/door_rocks.png")
const DOOR_INSIDE := preload("res://assets/cave/door_inside.png")

## Layout of pillars.png, as drawn by tools/draw_cave.py.
const CELL := 32
const WIDTHS: Array[int] = [18, 22, 15, 25, 19, 16, 23, 20, 14, 26, 17, 21]
const TOP := 30
const BODY := 120
const FRONT := 52
const MOSSY := 52
## Rows of a front pillar that hold its top.
const CAP := 14
## And of the other pictures.
const VINES: Array[int] = [14, 22, 30, 38, 47, 55, 26, 34]
const VINE := Vector2i(11, 56)
const PLANT := Vector2i(22, 56)
const PLANT_KINDS := 12
const STONE := Vector2i(18, 14)
const STONE_KINDS := 16

## How far the pillars in front of a floor, or below it, stick up over its edge.
const LIP := 5.0
## Height of the side walls at the front of a room, and of walls too thin to be high.
const LOW_WALL := 20.0
## How much higher the wall may get with every pixel along it.
const SLOPE := 0.42
## Pillars at the side of a floor stand this far behind each other.
const BEHIND := 14.0
## A wall may be this much higher than asked for, to reach the floor above it.
const STRETCH := 24.0
## Height of the opening in the wall, with the rocks around it.
const DOOR_HEIGHT := 74.0
## The darkness inside it lets the floor through this far from the bottom.
const DOOR_DARK := 17.0
## How much a Marker2D raises the wall.
const PEAK := 26.0
## A wall this high, up to a floor above, is built as steps instead of one drop.
const STEPPED := 60.0
## How far back each row of steps stands, and how high the rows in front may be
## compared to the whole wall. The row at the back always goes all the way up.
const ROW_DEPTH := 12.0
const ROW_HEIGHTS: Array[Array] = [[0.25, 0.35, 0.47, 0.6], [0.5, 0.64, 0.78, 0.9]]


## Something put together from parts of pictures, sorted by where it stands.
class Piece:
	var at: Vector2i
	var area := Rect2i()
	var parts := []

	func add(picture: Image, from: Rect2i, corner: Vector2) -> void:
		var place := Rect2i(Vector2i(corner.round()), from.size)
		area = area.merge(place) if area.has_area() else place
		parts.append([picture, from, place.position])


var _room: CaveRoom
var _outline: CaveOutline
var _floors: Array[CaveShape]
var _floor_outlines: Array[PackedVector2Array] = []
var _floor_spans: Array[Vector2] = [] # Top and bottom of each.
var _random := RandomNumberGenerator.new()
var _hills := FastNoiseLite.new()
var _moss: FastNoiseLite
var _rubble := FastNoiseLite.new()
var _tallest := 0.0

var _pieces: Array[Piece] = []
var _covered := BitMap.new()
var _standing: Array[Vector3] = [] # Where the pillars of this row stand, and how wide they are.
var _last_variant := -1
var _step := 0
var _step_left := 0

var _ground: Image
var _pillar_art: Image
var _plant_art: Image
var _stone_art: Image


## Only decides how high the wall is. See [method build].
func _init(room: CaveRoom, outline: CaveOutline, moss: FastNoiseLite) -> void:
	_room = room
	_outline = outline
	_moss = moss
	_floors = room.shapes(CaveShape.Kind.FLOOR)
	for shape in _floors:
		var points := shape.outline()
		var span := Vector2(INF, -INF)
		for point in points:
			span = Vector2(minf(span.x, point.y), maxf(span.y, point.y))
		_floor_outlines.append(points)
		_floor_spans.append(span)
		_tallest = maxf(_tallest, shape.wall_height)
	_random.seed = room.variation
	_hills.seed = room.variation
	_hills.frequency = 0.011
	_rubble.seed = room.variation + 2
	_rubble.frequency = 0.02
	for loop in outline.loops:
		for place: CaveOutline.Edge in loop:
			_plan_height(place)
		_even_out(loop)


## Everything that stands on the ground, sorted together with the players.
func build(ground: Image) -> Node2D:
	_ground = ground
	_pillar_art = CaveGround.pixels(PILLARS)
	_plant_art = CaveGround.pixels(PLANTS)
	_stone_art = CaveGround.pixels(RUBBLE)
	_covered.create(_outline.size)
	for row in ROW_HEIGHTS.size() + 1:
		_standing.clear()
		for loop in _outline.loops:
			_stand_along(loop, row)
	for loop in _outline.loops:
		_close_gaps(loop)
	for door in _room.doorways():
		if door.direction == CaveDoorway.Direction.UP:
			_open_wall(door)
	for loop in _outline.loops:
		_scatter_stones(loop)
		_scatter_grass(loop)
	return _put_together()


# Heights

func _plan_height(place: CaveOutline.Edge) -> void:
	var at := place.at
	var out := place.outward
	for flight in _room.stairs():
		if flight.is_beside(at) or flight.is_over(at):
			place.stairs = flight
			place.height = 23.0 + 9.0 * _hills.get_noise_2dv(at * 3.0)
			return
	var shape := _floor_at(at - out * 6.0)
	if out.y < 0.3:
		place.above = _distance_to_floor_above(at, out, shape.wall_height + STRETCH)
	if place.above < INF and out.y < -0.15:
		place.height = place.above + LIP
		place.fixed = true
		return

	var back := maxf(0.0, -out.y)
	var front := maxf(0.0, out.y)
	# The sides come down towards the front of the room.
	var span := _floor_spans[_floors.find(shape)]
	var forward := smoothstep(0.1, 0.6, inverse_lerp(span.x, span.y, at.y))
	var side := lerpf(shape.side_height, minf(shape.side_height, LOW_WALL), forward)
	if _is_in_passage(at):
		side = minf(side, LOW_WALL)
	var height := lerpf(side, shape.wall_height * (1.0 + 0.6 * _hills.get_noise_2dv(at)), smoothstep(0.1, 0.9, back))
	for child in _room.get_children():
		if child is Marker2D and back > 0.3:
			height += PEAK * (1.0 - smoothstep(0.0, 50.0, at.distance_to((child as Marker2D).position)))
	if _outline.is_floor(at + out * 14.0) or _outline.is_floor(at + out * 24.0): # A thin wall you can see over.
		height = minf(height, LOW_WALL)
	for door in _room.doorways():
		if door.direction == CaveDoorway.Direction.UP and back > 0.3 and _is_at(door, at, 46.0):
			height = DOOR_HEIGHT
			place.fixed = true
	place.height = lerpf(height, LIP, smoothstep(0.0, 0.8, front))


## Walls rise and fall bit by bit, whatever they were planned to be. Only where one
## has to reach a floor above it or go over a doorway, the rest comes up to meet it.
func _even_out(loop: Array) -> void:
	const RISE := SLOPE * CaveOutline.SPACING
	var count := loop.size()
	for raise: bool in [true, false]:
		for direction: int in [1, -1]:
			var reach := -INF if raise else INF
			for i in count * 2: # Twice round, because the start depends on the end.
				var place: CaveOutline.Edge = loop[posmod(i * direction, count)]
				if place.stairs != null or (place.fixed and place.above >= STEPPED and place.above < INF):
					reach = -INF if raise else INF
				elif raise:
					reach -= RISE
					if place.fixed:
						reach = maxf(reach, place.height)
					elif place.outward.y < 0.3:
						place.height = maxf(place.height, reach)
				else:
					reach += RISE
					if not place.fixed:
						place.height = minf(place.height, reach)
					reach = place.height
	for place: CaveOutline.Edge in loop:
		if not place.fixed and place.stairs == null and place.above < INF:
			place.height = minf(place.height, place.above + LIP)


# Pillars

## The first row goes all the way round, the others only where the wall has steps.
func _stand_along(loop: Array, row: int) -> void:
	var gap := INF # Since the last pillar.
	var last := 0
	var last_x := 0.0
	var was_level := false
	var variant := _pick()
	var behind := BEHIND
	for place: CaveOutline.Edge in loop:
		gap += CaveOutline.SPACING
		if gap < 8.0 or _is_left_open(place.at):
			continue
		var x := _foot(place, variant).x
		var side_by_side := (WIDTHS[last] + WIDTHS[variant]) / 2.0 - (8.0 if _is_by_a_door(place.at, 50.0) else 3.0)
		if gap < lerpf(side_by_side, behind, place.outward.x ** 2) and absf(x - last_x) < side_by_side:
			continue
		# Where the tops are level, one that is hardly further along would hide the last.
		if place.fixed and was_level and absf(x - last_x) < side_by_side * 0.7 and gap < 30.0:
			continue
		if _stand(place, variant, row, gap):
			gap = 0.0
			was_level = place.fixed
			last = variant
			last_x = x
			variant = _pick()
			behind = BEHIND + _random.randf_range(-2, 2)


## Where a pillar stands, so that its side is on the edge of the floor.
static func _foot(place: CaveOutline.Edge, variant: int) -> Vector2:
	return place.at + Vector2(place.outward.x * (WIDTHS[variant] / 2.0 - 2.0), 0)


## Puts up a pillar, unless there is no room for one or the wall of a lower floor
## already ends here. At the sides it is high enough to reach the foot of the last
## one, which is [param gap] away.
func _stand(place: CaveOutline.Edge, variant: int, row: int, gap := 0.0, anywhere := false) -> bool:
	var at := place.at
	var out := place.outward
	var foot := _foot(place, variant)
	var wanted := place.height
	var uneven := 5.0
	if absf(out.x) > 0.7:
		wanted = maxf(wanted, maxf(23.0, gap + 7.0) if gap < 30.0 else 23.0)
		uneven = 2.0
	if not anywhere and _is_crowded(foot, WIDTHS[variant]):
		return false
	if place.stairs != null:
		return row == 0 and _stand_beside_stairs(place, foot, variant)
	if out.y > 0.15 and not anywhere and _is_below_a_wall(at):
		return false
	if place.fixed and place.above >= STEPPED and place.above < INF:
		for flight in _room.stairs():
			var area := flight.area()
			if foot.x + WIDTHS[variant] / 2.0 > area.position.x + 4 and foot.x - WIDTHS[variant] / 2.0 < area.end.x - 4:
				return false # The rocks beside the steps go here.
		_pillar(foot + Vector2(0, _random.randf_range(-2, 2) - ROW_DEPTH * row), _step_height(row, place.above), variant)
		return true
	if row > 0:
		return false

	for door in _room.doorways():
		if door.direction != CaveDoorway.Direction.UP:
			continue
		if _is_at(door, at, door.width / 2.0 + 12.0): # Behind the darkness inside the opening.
			var height := place.height + _random.randf_range(-4, 4)
			_pillar(Vector2(foot.x, door.position.y - DOOR_DARK), height - DOOR_DARK, variant, door.position.y - 33.0)
			return true
		if _is_at(door, at, (DOOR_ROCKS.get_width() + WIDTHS[variant]) / 2.0): # Behind the rocks around it.
			foot.y = minf(foot.y, door.position.y)

	if out.y > -0.7 and not _outline.is_floor(foot + Vector2(0, 7)) and not _outline.is_floor(foot + Vector2(-signf(out.x) * 5.0, 14)):
		_hanging(foot, wanted + _random.randf_range(-3, 3) * (1.0 - 0.6 * maxf(0.0, out.y)), variant)
		return true
	if place.fixed and place.above < INF:
		_pillar(foot, wanted + _random.randf_range(-1, 3), variant)
		return true
	_pillar(foot + Vector2(0, _random.randf_range(-2, 1)), wanted + _random.randf_range(-uneven, uneven), variant)
	var behind := _hills.get_noise_2dv(at * 1.7 + Vector2(500, 0))
	if out.y < -0.5 and wanted > 34.0 and behind > 0.0 and not _is_in_passage(at):
		# For a stretch, a second row looks over the first. It starts and ends low.
		_pillar(foot + Vector2(0, -8), wanted - 5.0 + minf(18.0, behind * 60.0) + _random.randf_range(-2, 3))
	return true


## Rocks of all heights line the steps. Where the steps wind away from the wall
## beside them, more of them fill the corner.
func _stand_beside_stairs(place: CaveOutline.Edge, foot: Vector2, variant: int) -> bool:
	var area := place.stairs.area()
	var side := signf(place.outward.x)
	var end := area.position.x if side < 0.0 else area.end.x
	while (end - foot.x) * side > -26.0:
		# At the top they stay low, to not hide anyone on the floor above.
		var most := foot.y - place.stairs.position.y + 9.0
		_pillar(foot, minf(place.height + _random.randf_range(-6, 8), most), variant)
		foot += Vector2(side * (WIDTHS[variant] - 3), _random.randf_range(-3, 1))
		variant = _pick()
	return true


## A few pillars next to each other are about as high, then comes the next part.
func _step_height(row: int, above: float) -> float:
	if row == ROW_HEIGHTS.size():
		return above + LIP - ROW_DEPTH * row + _random.randf_range(-1, 4)
	if _step_left == 0:
		_step_left = _random.randi_range(2, 4)
		_step += 1 if _step == 0 else -1 if _step >= ROW_HEIGHTS[row].size() - 1 else 1 - 2 * _random.randi_range(0, 1)
	_step_left -= 1
	return above * ROW_HEIGHTS[row][_step] - ROW_DEPTH * row + _random.randf_range(-3, 3)


## Two pillars that nearly stand in the same place only look like a heap.
func _is_crowded(foot: Vector2, width: float) -> bool:
	for other in _standing:
		if absf(foot.y - other.y) < 10.0 and absf(foot.x - other.x) < (width + other.z) * 0.32:
			return true
	return false


## Wherever the floor still ends in nothing, a pillar has to stand after all. In
## narrow gaps the ground shows, which goes on for a bit under the walls. Only at
## the front that would look like a hole.
func _close_gaps(loop: Array) -> void:
	for place: CaveOutline.Edge in loop:
		var under := 4.0 if place.outward.y > 0.3 else CaveGround.UNDER_WALLS
		var beyond := Vector2i((place.at + place.outward * under).floor())
		if not Rect2i(Vector2i.ZERO, _outline.size).has_point(beyond) or _covered.get_bitv(beyond):
			continue
		if _outline.is_floor(beyond) or _is_left_open(place.at) or _is_by_a_door(place.at, 24.0):
			continue
		_stand(place, _pick(), 0, 0.0, true)


## A pillar that stands on the floor. Whatever stands lower than [param sorted_at]
## is drawn in front of it: normally its foot.
func _pillar(foot: Vector2, height: float, variant := -1, sorted_at := foot.y) -> void:
	if variant < 0:
		variant = _pick()
	foot = foot.round()
	height = clampf(roundf(height), 14.0, BODY)
	var upper := minf(TOP, height - 8)
	var corner := foot + Vector2(-CELL / 2.0, -height)
	var piece := _piece_at(Vector2(foot.x, sorted_at))
	piece.add(_pillar_art, Rect2i(variant * CELL, 0, CELL, int(upper)), corner)
	piece.add(_pillar_art, Rect2i(variant * CELL, int(TOP + BODY - height + upper), CELL, int(height - upper)), corner + Vector2(0, upper))
	_stands_at(foot, height, variant)
	var on_the_floor := sorted_at == foot.y and _outline.is_floor(foot + Vector2(0, 5))
	_grow_moss(piece, foot, corner, variant, height, on_the_floor)
	if on_the_floor:
		_bury(piece, foot, WIDTHS[variant])


## A pillar at the front or the side, whose faces run down into the dark.
func _hanging(foot: Vector2, height: float, variant: int) -> void:
	foot = foot.round()
	height = roundf(height)
	var left := variant * CELL
	var corner := foot + Vector2(-CELL / 2.0, -height)
	var extra := int(maxf(0.0, height - LOW_WALL - 8)) # What a short one can't reach.
	var piece := _piece_at(foot + Vector2(0, 7))
	if extra > 0:
		piece.add(_pillar_art, Rect2i(left, 0, CELL, TOP), corner)
		piece.add(_pillar_art, Rect2i(left, TOP + 20, CELL, extra), corner + Vector2(0, TOP))
		piece.add(_pillar_art, Rect2i(left, TOP + BODY + CAP, CELL, FRONT - CAP), corner + Vector2(0, extra + CAP))
	else:
		piece.add(_pillar_art, Rect2i(left, TOP + BODY, CELL, FRONT), corner)
	_stands_at(foot + Vector2(0, 20), height + 20, variant)
	_standing[-1].y = foot.y
	_grow_moss(piece, foot, corner, variant, 30 + extra, false)


func _stands_at(foot: Vector2, height: float, variant: int) -> void:
	var width := WIDTHS[variant]
	_standing.append(Vector3(foot.x, foot.y, width))
	var area := Rect2i(int(foot.x) - width / 2, int(foot.y - height), width, int(height) + 2)
	_covered.set_bit_rect(area.intersection(Rect2i(Vector2i.ZERO, _outline.size)), true)


## Dirt has piled up against the foot, more in some places than in others.
func _bury(piece: Piece, foot: Vector2, width: int) -> void:
	var high := _random.randi_range(0, 3)
	for x in range(-width / 2, width / 2, 2):
		high = clampi(high + _random.randi_range(-1, 1), 0, 4)
		if high > 0:
			var ground := Rect2i(int(foot.x) + x, int(foot.y) + 1, 2, high)
			if Rect2i(Vector2i.ZERO, _outline.size).encloses(ground):
				piece.add(_ground, ground, Vector2(ground.position) - Vector2(0, high + 1))


func _open_wall(door: CaveDoorway) -> void:
	var from := Rect2i(Vector2i.ZERO, DOOR_ROCKS.get_size())
	var corner := door.position - Vector2(from.size.x / 2.0, from.size.y)
	# The inside goes behind someone walking in, and the rocks in front.
	_piece_at(door.position + Vector2(0, -32)).add(CaveGround.pixels(DOOR_INSIDE), from, corner)
	_piece_at(door.position + Vector2(0, 1)).add(CaveGround.pixels(DOOR_ROCKS), from, corner + Vector2(0, 1))


# Plants and rubble

## Grows in patches that go on from one pillar to the next.
func _grow_moss(piece: Piece, foot: Vector2, corner: Vector2, variant: int, height: float, on_the_floor: bool) -> void:
	var amount := _moss.get_noise_2dv(foot) + _random.randf_range(-0.1, 0.1)
	if amount < -0.06 or _is_in_passage(foot):
		return
	var left := variant * CELL
	var row := TOP + BODY + FRONT
	if amount > 0.16:
		piece.add(_pillar_art, Rect2i(left, row + MOSSY, CELL, mini(MOSSY, int(height) - 2)), corner)
	elif _random.randf() < 0.8:
		piece.add(_pillar_art, Rect2i(left, row, CELL, mini(MOSSY, int(height) - 2)), corner)
	if on_the_floor and height > 26.0 and _random.randf() < 0.25 + amount:
		piece.add(_pillar_art, Rect2i(left, row + MOSSY * 2, CELL, TOP), foot + Vector2(-CELL / 2.0, -TOP))
	if height > 28.0 and _random.randf() < 0.2 + amount:
		var kind := _random.randi_range(0, VINES.size() - 1)
		if VINES[kind] < height - 10.0:
			piece.add(_plant_art, Rect2i(Vector2i(kind * VINE.x, 0), VINE), corner + Vector2(CELL / 2.0 + _random.randf_range(-11, 0), 9))


## Stones that came off the wall. Most are small, and they lie in heaps.
func _scatter_stones(loop: Array) -> void:
	var gap := 0.0
	for place: CaveOutline.Edge in loop:
		gap -= CaveOutline.SPACING
		if gap > 0.0:
			continue
		var amount := _rubble.get_noise_2dv(place.at)
		gap = _random.randf_range(3, 11) * (1.9 - amount * 2.0)
		if _is_left_open(place.at) or _is_by_a_door(place.at, 22.0) or (place.outward.y > 0.3 and _random.randf() < 0.5):
			continue
		var small := place.outward.y > -0.3 or place.stairs != null or _random.randf() < 0.75
		var kind := _random.randi_range(8 if small else 1, STONE_KINDS - 1 if small else 8)
		var away := _random.randf_range(0, 9 if small else 4) * (0.5 if place.stairs != null else 1.0)
		var at := place.at - place.outward * away + Vector2(_random.randf_range(-2, 2), 2)
		if _outline.is_floor(at):
			_piece_at(at).add(_stone_art, Rect2i(Vector2i(kind * STONE.x, 0), STONE), at - Vector2(STONE.x / 2.0, STONE.y))


func _scatter_grass(loop: Array) -> void:
	var gap := 0.0
	for place: CaveOutline.Edge in loop:
		gap -= CaveOutline.SPACING
		if gap > 0.0:
			continue
		var amount := _moss.get_noise_2dv(place.at)
		gap = _random.randf_range(5, 13) * (1.5 - amount)
		if _random.randf() > (0.9 if amount > -0.06 else 0.28) or _is_left_open(place.at) or _is_by_a_door(place.at, 22.0):
			continue
		var kind := _random.randi_range(0, PLANT_KINDS - 1)
		var at := place.at - place.outward * _random.randf_range(0, 6) + Vector2(_random.randf_range(-3, 3), 2)
		if _outline.is_floor(at):
			var from := Vector2i(VINES.size() * VINE.x + kind * PLANT.x, 0)
			_piece_at(at).add(_plant_art, Rect2i(from, PLANT), at - Vector2(PLANT.x / 2.0, PLANT.y))


# Pictures

func _piece_at(at: Vector2) -> Piece:
	var piece := Piece.new()
	piece.at = Vector2i(at.round())
	_pieces.append(piece)
	return piece


## Paints all pieces into one picture. Hundreds of things that share a texture are
## as quick to draw as a few.
func _put_together() -> Node2D:
	const ACROSS := 1024
	var places: Array[Vector2i] = []
	var at := Vector2i.ZERO
	var row := 0
	for piece in _pieces:
		if at.x + piece.area.size.x > ACROSS:
			at = Vector2i(0, at.y + row)
			row = 0
		places.append(at)
		at.x += piece.area.size.x + 1
		row = maxi(row, piece.area.size.y + 1)
	var sheet := CaveGround.blank(Vector2i(ACROSS, at.y + row))
	for i in _pieces.size():
		for part: Array in _pieces[i].parts:
			sheet.blend_rect(part[0], part[1], places[i] + part[2] - _pieces[i].area.position)

	var texture := ImageTexture.create_from_image(sheet)
	var result := Node2D.new()
	result.y_sort_enabled = true
	for i in _pieces.size():
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.region_enabled = true
		sprite.region_rect = Rect2(places[i], _pieces[i].area.size)
		sprite.centered = false
		sprite.position = _pieces[i].at
		sprite.offset = _pieces[i].area.position - _pieces[i].at
		result.add_child(sprite)
	return result


## Never the same pillar twice in a row.
func _pick() -> int:
	_last_variant = (_last_variant + _random.randi_range(1, WIDTHS.size() - 1)) % WIDTHS.size()
	return _last_variant


# Places

static func _is_at(door: CaveDoorway, at: Vector2, reach: float) -> bool:
	return absf(at.x - door.position.x) < reach and absf(at.y - door.position.y) < 20.0


func _is_by_a_door(at: Vector2, reach: float) -> bool:
	for door in _room.doorways():
		if door.direction == CaveDoorway.Direction.UP and _is_at(door, at, reach):
			return true
	return false


## The far end of a passage has no wall.
func _is_left_open(at: Vector2) -> bool:
	for door in _room.doorways():
		if door.direction != CaveDoorway.Direction.UP:
			var far := (at - door.position).dot(door.outward()) > CaveDoorway.PASSAGE_LENGTH - 6
			if far and door.passage().grow(4).has_point(at):
				return true
	return false


func _is_in_passage(at: Vector2) -> bool:
	for door in _room.doorways():
		if door.direction != CaveDoorway.Direction.UP and door.passage().grow(4).has_point(at):
			return true
	return false


## True on the edge of a floor where the wall of a lower one already ends.
func _is_below_a_wall(at: Vector2) -> bool:
	if _outline.is_floor(at + Vector2(0, 6)): # Only a bulge in the edge.
		return false
	var distance := _outline.distance_to_floor(at, Vector2.DOWN, _tallest + STRETCH)
	return distance < INF and _floor_at(at + Vector2(0, distance + 4)).wall_height + STRETCH >= distance


func _distance_to_floor_above(at: Vector2, out: Vector2, limit: float) -> float:
	var straight := _outline.distance_to_floor(at + Vector2(maxf(0.0, absf(out.x) - 0.7) * signf(out.x) * 20.0, 0), Vector2.UP, limit)
	if straight < INF or out.y > -0.15:
		return straight
	for beside: float in [-9.0, 9.0]: # Also just past the corner of that floor.
		var distance := _outline.distance_to_floor(at + Vector2(beside, 0), Vector2.UP, limit)
		if distance > 24.0 and distance < INF: # Closer by, it is the floor in front of this wall.
			return distance
	return INF


func _floor_at(at: Vector2) -> CaveShape:
	for i in _floors.size():
		if Geometry2D.is_point_in_polygon(at, _floor_outlines[i]):
			return _floors[i]
	# In a passage: whatever floor is closest.
	var best := _floors[0]
	var best_distance := INF
	for i in _floors.size():
		for point in _floor_outlines[i]:
			if point.distance_squared_to(at) < best_distance:
				best_distance = point.distance_squared_to(at)
				best = _floors[i]
	return best
