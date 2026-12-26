@tool
class_name CaveOutline
extends RefCounted
## The shape of a [CaveRoom]'s floor: which pixels are floor, and its whole edge.

## A place on the edge of the floor, and the direction away from the floor.
class Edge:
	var at: Vector2
	var outward: Vector2
	## Height the wall should have here, and whether it has to be exactly that.
	var height := 0.0
	var fixed := false
	## Distance to another floor straight above, if the wall ends there.
	var above := INF
	## The stairs this is a side of, if any.
	var stairs: CaveStairs


## Distance between two places on the edge.
const SPACING := 2.0

var size: Vector2i
var outlines: Array[PackedVector2Array]
## All the way round, one closed line after the other.
var loops: Array[Array] = []

var _floor := BitMap.new()


func _init(room_size: Vector2i, floor_outlines: Array[PackedVector2Array]) -> void:
	size = room_size
	outlines = floor_outlines
	_floor.create(size)
	for y in size.y:
		for span in spans(outlines, y, size.x):
			_floor.set_bit_rect(Rect2i(span.x, y, span.y - span.x, 1), true)
	for outline in outlines:
		loops.append(_follow(outline))


func is_floor(at: Vector2) -> bool:
	var pixel := Vector2i(at.floor())
	return Rect2i(Vector2i.ZERO, size).has_point(pixel) and _floor.get_bitv(pixel)


## Distance from a place to the first floor in a direction, or INF.
func distance_to_floor(at: Vector2, direction: Vector2, limit: float) -> float:
	for distance in range(6, int(limit), 2):
		if is_floor(at + direction * distance):
			return distance
	return INF


## The parts of a row of pixels that are inside, as left and right ends.
static func spans(around: Array[PackedVector2Array], y: int, width: int) -> Array[Vector2i]:
	var ends := crossings(around, y + 0.5)
	var result: Array[Vector2i] = []
	for i in range(0, ends.size() - 1, 2):
		var span := Vector2i(maxi(ends[i], 0), mini(ends[i + 1], width))
		if span.x < span.y:
			result.append(span)
	return result


## Where a horizontal line enters and leaves the floor, in multiples of [param snap].
static func crossings(around: Array[PackedVector2Array], y: float, snap := 1) -> Array[int]:
	var result: Array[int] = []
	for outline in around:
		var from := outline[-1]
		for to in outline:
			if (from.y > y) != (to.y > y):
				result.append(roundi(lerpf(from.x, to.x, (y - from.y) / (to.y - from.y)) / snap) * snap)
			from = to
	result.sort()
	return result


func _follow(outline: PackedVector2Array) -> Array[Edge]:
	const SPREAD := 6 # Looks this many places ahead and back, to even out corners.
	var points := PackedVector2Array()
	var left := 0.0
	for i in outline.size():
		var from := outline[i]
		var to := outline[(i + 1) % outline.size()]
		var length := from.distance_to(to)
		while left < length:
			points.append(from.lerp(to, left / length))
			left += SPACING
		left -= length
	var result: Array[Edge] = []
	var count := points.size()
	for i in count:
		var place := Edge.new()
		place.at = points[i]
		place.outward = (points[(i + SPREAD) % count] - points[posmod(i - SPREAD, count)]).normalized().orthogonal()
		result.append(place)
	# Outlines can run either way round. Most places know which side the floor is on.
	var wrong := 0
	for place in result:
		wrong += int(is_floor(place.at + place.outward * 3.0)) - int(is_floor(place.at - place.outward * 3.0))
	if wrong > 0:
		for place in result:
			place.outward = -place.outward
	return result
