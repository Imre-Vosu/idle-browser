extends RefCounted
## Paints the ground of a level, pixel by pixel.
##
## Edges are ragged by a pattern that stays in one place, so painting over the same
## spot twice doesn't change it.

const EDGE := 128 # Size of the patterns, which repeat.

static var _edge := _pattern(3, 0.11)
static var _patches := _pattern(8, 0.03)


## [param surface] 0 takes the ground away. [param only_on] is "all", "ground" to
## keep the shape as it is, or "empty" to keep what is there. Returns the pixels
## that may have changed.
static func dab(level: Level, at: Vector2, radius: float, surface: int, options: Dictionary) -> Rect2i:
	var area := Rect2i(Vector2i((at - Vector2.ONE * radius).floor()), Vector2i.ONE * (ceili(radius * 2) + 1))
	area = area.intersection(Rect2i(Vector2i.ZERO, level.size))
	var rough: float = minf(options.rough, radius * 0.7)
	# This is _paint for thousands of pixels, so it looks everything up only once.
	var ground := level.ground
	var keep_empty: bool = options.only_on == "ground"
	var keep_ground: bool = options.only_on == "empty"
	var limit: float = options.cover * 2.55 if options.cover < 100 else 256.0
	for y in range(area.position.y, area.end.y):
		var down := y + 0.5 - at.y
		var widest := radius * radius - down * down
		if widest <= 0.0:
			continue
		var half := sqrt(widest)
		var sure := (radius - rough) * (radius - rough) - down * down
		var inner := sqrt(sure) if sure > 0.0 else 0.0
		var row := y * level.size.x
		var pattern := (y % EDGE) * EDGE
		for x in range(maxi(area.position.x, ceili(at.x - half - 0.5)), mini(area.end.x, floori(at.x + half - 0.5) + 1)):
			var old := ground[row + x]
			if old == surface or (keep_empty and old == 0) or (keep_ground and old > 0):
				continue
			var side := absf(x + 0.5 - at.x)
			if side >= inner and sqrt(side * side + down * down) > radius - _edge[pattern + x % EDGE] / 255.0 * rough:
				continue
			if limit < 256.0 and _patches[pattern + x % EDGE] * 0.8 + _edge[pattern + x % EDGE] * 0.2 > limit:
				continue
			ground[row + x] = surface
	level.ground = ground
	return area


## The same for everything inside an outline.
static func fill_shape(level: Level, outline: PackedVector2Array, surface: int, options: Dictionary) -> void:
	for y in level.size.y:
		var ends: Array[float] = []
		var from := outline[-1]
		for to in outline:
			if (from.y > y + 0.5) != (to.y > y + 0.5):
				ends.append(lerpf(from.x, to.x, (y + 0.5 - from.y) / (to.y - from.y)))
			from = to
		ends.sort()
		for i in range(0, ends.size() - 1, 2):
			for x in range(maxi(0, roundi(ends[i])), mini(level.size.x, roundi(ends[i + 1]))):
				_paint(level, x, y, surface, options)


## Paints everything that is connected and has the same surface. False if there is
## no ground here.
static func flood(level: Level, at: Vector2i, surface: int, options: Dictionary) -> bool:
	var old := level.surface_at(at.x, at.y)
	if old == 0:
		return false
	var across := level.size.x
	var seen := PackedByteArray()
	seen.resize(level.ground.size())
	var next := PackedInt32Array([at.y * across + at.x])
	seen[next[0]] = 1
	while not next.is_empty():
		var i := next[-1]
		next.resize(next.size() - 1)
		var x := i % across
		for to: int in [i - across, i + across, i - 1 if x > 0 else -1, i + 1 if x < across - 1 else -1]:
			if to >= 0 and to < seen.size() and seen[to] == 0 and level.ground[to] == old:
				seen[to] = 1
				next.append(to)
		_paint(level, x, i / across, surface, options)
	return true


## Rounds off the edge of the ground: every pixel becomes what most around it are.
static func smooth(level: Level, at: Vector2, radius: float) -> void:
	const REACH := 4
	var area := Rect2i(Vector2i((at - Vector2.ONE * radius).floor()), Vector2i.ONE * (ceili(radius * 2) + 1))
	area = area.intersection(Rect2i(Vector2i.ZERO, level.size))
	var around := area.grow(REACH)
	var across := around.size.x + 1
	var sums := PackedInt32Array() # Of all ground above and to the left.
	sums.resize(across * (around.size.y + 1))
	for y in around.size.y:
		var row := 0
		for x in around.size.x:
			row += int(level.surface_at(around.position.x + x, around.position.y + y) > 0)
			sums[(y + 1) * across + x + 1] = sums[y * across + x + 1] + row
	var before := level.ground.duplicate()
	const SIDE := REACH * 2 + 1
	for y in area.size.y:
		for x in area.size.x:
			var place := area.position + Vector2i(x, y)
			if (Vector2(place) + Vector2(0.5, 0.5)).distance_to(at) > radius:
				continue
			var count := sums[(y + SIDE) * across + x + SIDE] - sums[y * across + x + SIDE] - sums[(y + SIDE) * across + x] + sums[y * across + x]
			var i := place.y * level.size.x + place.x
			if count * 2 < SIDE * SIDE:
				level.ground[i] = 0
			elif before[i] == 0:
				level.ground[i] = _surface_nearby(level, before, place)


static func _surface_nearby(level: Level, ground: PackedByteArray, at: Vector2i) -> int:
	for reach in range(1, 6):
		for way: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var to := at + way * reach
			if Rect2i(Vector2i.ZERO, level.size).has_point(to) and ground[to.y * level.size.x + to.x] > 0:
				return ground[to.y * level.size.x + to.x]
	return 1


static func _paint(level: Level, x: int, y: int, surface: int, options: Dictionary) -> void:
	var i := y * level.size.x + x
	if options.only_on == "ground" and level.ground[i] == 0:
		return
	if options.only_on == "empty" and level.ground[i] > 0:
		return
	if options.cover < 100: # Leaves holes, in patches.
		var patch := _patches[(y % EDGE) * EDGE + x % EDGE] * 0.8 + _edge[(y % EDGE) * EDGE + x % EDGE] * 0.2
		if patch > options.cover * 2.55:
			return
	level.ground[i] = surface


static func _pattern(variation: int, frequency: float) -> PackedByteArray:
	var noise := FastNoiseLite.new()
	noise.seed = variation
	noise.frequency = frequency
	var picture := noise.get_seamless_image(EDGE, EDGE)
	picture.convert(Image.FORMAT_L8)
	# Every value just as often, so that half the cover is half the ground.
	var values := picture.get_data()
	var counts := PackedInt32Array()
	counts.resize(256)
	for value in values:
		counts[value] += 1
	var places := PackedInt32Array()
	var sum := 0
	for count in counts:
		places.append(sum * 255 / values.size())
		sum += count
	for i in values.size():
		values[i] = places[values[i]]
	return values
