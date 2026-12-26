class_name Movement
extends RefCounted
## Client copy of server/src/movement.ts, used to predict our own movement.
##
## Whole numbers only, so both sides always agree. After changing either copy,
## run `npm run fixtures` in server/ and both test suites; see docs/Tech/Multiplayer.md.

const ANGLES := 256
## Largest margin [method is_free] supports, in units.
const MAX_MARGIN := 32
## Solids are looked up by area so that checks only look at nearby ones.
const BUCKET := 512

enum Facing { DOWN, LEFT, RIGHT, UP }

## Movement per tick for each angle. 0 is right, 64 is down.
static var _steps: Array[Vector2i] = _make_steps()

## Map size and solid areas, in units.
var size: Vector2i
var _buckets := {}


static func from_file(map_name: String) -> Movement:
	return Movement.new(JSON.parse_string(FileAccess.get_file_as_string("res://shared/maps/%s.json" % map_name)))


func _init(map: Dictionary) -> void:
	var u := Rules.units_per_pixel
	size = Vector2i(int(map.width), int(map.height)) * u
	for s: Array in map.solids:
		var top_left := Vector2i(int(s[0]), int(s[1])) * u
		_add_solid(Rect2i(top_left, Vector2i(int(s[2]), int(s[3])) * u - top_left))


## One tick of movement. Slides along anything solid.
func step(from: Vector2i, angle: int) -> Vector2i:
	var move := _steps[angle]
	var half := Rules.foot_half_width
	var height := Rules.foot_height
	var solids := _solids_near(from)
	var x := clampi(from.x + move.x, half, size.x - half)
	for s in solids:
		if _hits(s, x, from.y):
			x = s.position.x - half if move.x > 0 else s.end.x + half
	var y := clampi(from.y + move.y, height, size.y)
	for s in solids:
		if _hits(s, x, y):
			y = s.position.y if move.y > 0 else s.end.y + height
	return Vector2i(x, y)


## True if there is room to stand here with [param margin] units to spare.
func is_free(at: Vector2i, margin := 0) -> bool:
	if at.x < Rules.foot_half_width or at.x > size.x - Rules.foot_half_width:
		return false
	if at.y < Rules.foot_height or at.y > size.y:
		return false
	for s in _solids_near(at):
		if _hits(s.grow(margin), at.x, at.y):
			return false
	return true


static func facing_of(angle: int) -> Facing:
	var move := _steps[angle]
	if absi(move.x) >= absi(move.y):
		return Facing.RIGHT if move.x > 0 else Facing.LEFT
	return Facing.DOWN if move.y > 0 else Facing.UP


static func angle_of(direction: Vector2) -> int:
	return posmod(roundi(direction.angle() / TAU * ANGLES), ANGLES)


## Files a solid under every area from which a step or margin could touch it.
func _add_solid(solid: Rect2i) -> void:
	var half := Rules.foot_half_width
	var reach := solid.grow_individual(half, 0, half, Rules.foot_height).grow(maxi(Rules.step_units, MAX_MARGIN) + 1)
	var first := reach.position.maxi(0) / BUCKET
	var last := reach.end.maxi(0) / BUCKET
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var solids: Array[Rect2i] = _buckets.get_or_add(Vector2i(x, y), [] as Array[Rect2i])
			solids.append(solid)


func _solids_near(at: Vector2i) -> Array[Rect2i]:
	return _buckets.get(at / BUCKET, [] as Array[Rect2i])


static func _hits(solid: Rect2i, x: int, y: int) -> bool:
	return (
		x - Rules.foot_half_width < solid.end.x
		and x + Rules.foot_half_width > solid.position.x
		and y - Rules.foot_height < solid.end.y
		and y > solid.position.y
	)


static func _make_steps() -> Array[Vector2i]:
	var steps: Array[Vector2i] = []
	for a in ANGLES:
		var radians := a * TAU / ANGLES
		steps.append(Vector2i(roundi(cos(radians) * Rules.step_units), roundi(sin(radians) * Rules.step_units)))
	return steps
