extends RefCounted
## Stands pillars along a line, the way the walls of the caves are built.

## Pillars at the side of the ground stand this far behind each other.
const BEHIND := 14.0
## How far the tops of a wall at the front stick up over the edge of the ground.
const LIP := 12.0
## Rows of pillars stand this far behind each other.
const ROW := 12.0
## The ground goes on for this long under a wall.
const UNDER := 9.0


## Where a wall runs: places, and for each the direction away from the ground.
class Line:
	var at := PackedVector2Array()
	var outward := PackedVector2Array()

	func add(point: Vector2, direction: Vector2) -> void:
		at.append(point)
		outward.append(direction)


## Options are the ones of the wall tool. Walls look the same every time they are
## built with the same seed, so a stroke doesn't flicker while it gets longer.
static func build(level: Level, line: Line, options: Dictionary, variation: int) -> Array[Dictionary]:
	var random := RandomNumberGenerator.new()
	random.seed = variation
	var hills := FastNoiseLite.new()
	hills.seed = variation
	hills.frequency = 0.02
	var moss := FastNoiseLite.new()
	moss.seed = 7 # The same everywhere, so that patches go on from one wall to the next.
	moss.frequency = 0.012
	var doors := level.objects.filter(func(object: Dictionary) -> bool: return LevelKinds.layer_of(object) == "Doorways")
	var result: Array[Dictionary] = []
	for row: int in options.rows:
		var gap := INF
		var last := 0
		var last_x := INF
		var look := random.randi_range(0, 11)
		var behind := BEHIND
		var along := 0.0
		for i in line.at.size():
			var out := line.outward[i]
			if i > 0:
				var step := line.at[i].distance_to(line.at[i - 1])
				gap += step
				along += step
			if gap < 8.0 or (row > 0 and out.y > -0.4) or in_doorway(doors, line.at[i]):
				continue
			var width: int = LevelArt.WIDTHS[look]
			var foot := line.at[i] + Vector2(out.x * (width / 2.0 - 2.0), 0)
			var side_by_side: float = (LevelArt.WIDTHS[last] + width) / 2.0 - 3.0 + options.gap
			if gap < lerpf(side_by_side, behind + options.gap, out.x ** 2) and absf(foot.x - last_x) < side_by_side:
				continue
			result.append(_pillar(level, foot, out, look, row, along, gap, options, random, hills, moss))
			gap = 0.0
			last = look
			last_x = foot.x
			look = (look + random.randi_range(1, 11)) % 12
			behind = BEHIND + random.randf_range(-2, 2)
	return result


static func _pillar(level: Level, foot: Vector2, out: Vector2, look: int, row: int, along: float, gap: float, options: Dictionary, random: RandomNumberGenerator, hills: FastNoiseLite, moss: FastNoiseLite) -> Dictionary:
	var height := clampf(options.height + options.slope * along / 100.0, options.lowest, options.highest)
	if options.fit:
		var back := maxf(0.0, -out.y)
		height = lerpf(height * options.sides / 100.0, height, smoothstep(0.1, 0.9, back))
		height = lerpf(height, LIP, smoothstep(0.0, 0.8, maxf(0.0, out.y)))
	var uneven: float = options.uneven * (0.3 if options.fit and out.y > 0.5 else 1.0)
	height += row * options.row_step + uneven * (hills.get_noise_2dv(foot) * 1.4 + random.randf_range(-0.5, 0.5))
	if absf(out.x) > 0.7: # At the sides each has to reach the foot of the one behind it.
		height = maxf(height, clampf(gap + 14.0, 28.0, 44.0) if gap < 40.0 else 28.0)
	var dark := runs_into_the_dark(level, foot, out)
	var at := Vector2i((foot + Vector2(0, random.randf_range(-1.5, 1.0) - ROW * row)).round())
	var pillar := {
		"kind": "pillar", "x": at.x, "y": at.y + (LevelArt.SUNK if dark else 0), "look": look,
		"dark": dark, "h": clampi(roundi(height), 10, 120),
	}
	pillar.merge(moss_for(foot, options.moss, pillar.h, dark, random, moss))
	return pillar


## Moss grows in patches that go on from one pillar to the next.
static func moss_for(foot: Vector2, percent: float, height: int, dark: bool, random: RandomNumberGenerator, noise: FastNoiseLite) -> Dictionary:
	var result := {"moss": 0, "climb": false, "vine": 0, "vine_x": -5}
	if percent <= 0:
		return result
	var amount := noise.get_noise_2dv(foot) + random.randf_range(-0.1, 0.1) + (percent - 50.0) / 60.0
	if amount < -0.06:
		return result
	result.moss = 2 if amount > 0.16 else 1 if random.randf() < 0.8 else 0
	result.climb = not dark and height > 26 and random.randf() < 0.25 + amount
	if height > 28 and random.randf() < 0.2 + amount:
		var vine := random.randi_range(0, LevelArt.VINES.size() - 1)
		if LevelArt.VINES[vine] < height - 10:
			result.vine = vine + 1
			result.vine_x = random.randi_range(-11, 0)
	return result


## True where a pillar has nothing to stand on, so that its faces have to fade.
static func runs_into_the_dark(level: Level, foot: Vector2, out := Vector2.UP) -> bool:
	if absf(out.x) < 0.1 and out.y < 0.0:
		return level.surface_at(int(foot.x), int(foot.y + UNDER + 3)) == 0
	if out.y <= -0.7:
		return false
	var below := Vector2i(foot + Vector2(0, UNDER + 7))
	var inside := Vector2i(foot + Vector2(-signf(out.x) * 5.0, UNDER + 14))
	return level.surface_at(below.x, below.y) == 0 and level.surface_at(inside.x, inside.y) == 0


static func in_doorway(doors: Array, at: Vector2) -> bool:
	for door: Dictionary in doors:
		match door.kind:
			"door": # The rocks around it stand here.
				if Rect2(door.x - 32, door.y - 30, 64, 44).has_point(at):
					return true
			"passage": # Its far end stays open.
				var far := LevelArt.passage(door, LevelArt.PASSAGE_LENGTH - 6, LevelArt.PASSAGE_LENGTH + 12)
				if Rect2(far).has_point(at):
					return true
	return false


## Plants and stones along the foot of a wall, in patches.
static func dress(level: Level, line: Line, percent: float, variation: int) -> Array[Dictionary]:
	var random := RandomNumberGenerator.new()
	random.seed = variation
	var patches := FastNoiseLite.new()
	patches.seed = 7
	patches.frequency = 0.012
	var doors := level.objects.filter(func(object: Dictionary) -> bool: return LevelKinds.layer_of(object) == "Doorways")
	var result: Array[Dictionary] = []
	var gap := 0.0
	for i in line.at.size():
		gap -= 2.0
		if gap > 0.0 or in_doorway(doors, line.at[i]):
			continue
		var amount := patches.get_noise_2dv(line.at[i])
		gap = random.randf_range(4, 12) * (1.6 - amount) * 100.0 / percent
		var stone := random.randf() < 0.4 - amount
		if stone and line.outward[i].y > 0.3 and random.randf() < 0.5:
			continue
		var away := random.randf_range(0, 8 if stone else 6)
		var at := Vector2i((line.at[i] - line.outward[i] * away + Vector2(random.randf_range(-3, 3), 2)).round())
		if level.surface_at(at.x, at.y) > 0:
			var look := random.randi_range(1 if random.randf() < 0.25 else 8, 15) if stone else random.randi_range(0, 11)
			result.append({"kind": "stone" if stone else "plant", "x": at.x, "y": at.y, "look": look})
	return result
