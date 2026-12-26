extends RefCounted
## Follows the edge of the ground, so that walls can be painted along it.

## Distance between two places on the edge.
const SPACING := 2.0

## Every closed line around the ground, or around a hole in it.
var loops: Array[PackedVector2Array] = []
## For every place, the direction away from the ground.
var outward: Array[PackedVector2Array] = []


func _init(level: Level) -> void:
	for loop in _trace(level):
		var points := _smoothed(loop)
		if points.size() < 16:
			continue # Only a few loose pixels.
		loops.append(points)
		var directions := PackedVector2Array()
		var count := points.size()
		for i in count:
			directions.append((points[(i + 4) % count] - points[posmod(i - 4, count)]).normalized().orthogonal())
		outward.append(directions)


## The closest place as [loop, index], or nothing if it is further than that.
func nearest(to: Vector2, within: float) -> PackedInt32Array:
	var best := PackedInt32Array()
	var least := within * within
	for loop in loops.size():
		var points := loops[loop]
		for i in points.size():
			var distance := points[i].distance_squared_to(to)
			if distance < least:
				least = distance
				best = PackedInt32Array([loop, i])
	return best


## All places from one to another, the short way round.
func between(loop: int, from: int, to: int) -> PackedInt32Array:
	var count := loops[loop].size()
	var ahead := posmod(to - from, count)
	var step := 1 if ahead <= count / 2 else -1
	var result := PackedInt32Array()
	var at := from
	while at != to:
		at = posmod(at + step, count)
		result.append(at)
	return result


## Follows the outside of the pixels, always with the ground on the right.
static func _trace(level: Level) -> Array[PackedVector2Array]:
	var across := level.size.x
	var ground := level.ground
	var next := {} # Where an edge between two pixels goes on, by its corner.
	for y in level.size.y + 1:
		var here := y * across
		for x in across:
			var below := y < level.size.y and ground[here + x] > 0
			var above := y > 0 and ground[here - across + x] > 0
			if below and not above:
				_connect(next, Vector2i(x, y), Vector2i(x + 1, y))
			elif above and not below:
				_connect(next, Vector2i(x + 1, y), Vector2i(x, y))
			if y < level.size.y:
				var left := x > 0 and ground[here + x - 1] > 0
				if below and not left:
					_connect(next, Vector2i(x, y + 1), Vector2i(x, y))
				elif left and not below:
					_connect(next, Vector2i(x, y), Vector2i(x, y + 1))
		if y < level.size.y and ground[here + across - 1] > 0:
			_connect(next, Vector2i(across, y), Vector2i(across, y + 1))

	var result: Array[PackedVector2Array] = []
	while not next.is_empty():
		var start: Vector2i = next.keys()[0]
		var loop := PackedVector2Array()
		var at := start
		while next.has(at):
			loop.append(at)
			var ways: Array = next[at]
			var to: Vector2i = ways.pop_back()
			if ways.is_empty():
				next.erase(at)
			at = to
		result.append(loop)
	return result


static func _connect(next: Dictionary, from: Vector2i, to: Vector2i) -> void:
	if next.has(from): # Two pixels that only touch at a corner.
		next[from].append(to)
	else:
		next[from] = [to]


## Evens out the steps between pixels, and puts the points at equal distances.
static func _smoothed(loop: PackedVector2Array) -> PackedVector2Array:
	const REACH := 7
	var count := loop.size()
	if count < REACH * 3:
		return PackedVector2Array()
	var sum := Vector2.ZERO
	for i in range(-REACH, REACH + 1):
		sum += loop[posmod(i, count)]
	var even := PackedVector2Array()
	for i in count:
		even.append(sum / (REACH * 2 + 1))
		sum += loop[(i + REACH + 1) % count] - loop[posmod(i - REACH, count)]
	var result := PackedVector2Array()
	var left := 0.0
	for i in count:
		var from := even[i]
		var to := even[(i + 1) % count]
		var length := from.distance_to(to)
		while left < length:
			result.append(from.lerp(to, left / length))
			left += SPACING
		left -= length
	return result
