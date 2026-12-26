extends "../tool.gd"
## A brush that changes the pillars it touches, without building new ones.

const Walls := preload("../walls.gd")

enum Do { RAISE, LOWER, SET, EVEN_OUT, PUSH_BACK, PULL_FORWARD, ADD_MOSS, REMOVE_MOSS, NEW_LOOKS }

const _OPPOSITE := {
	Do.RAISE: Do.LOWER, Do.LOWER: Do.RAISE, Do.PUSH_BACK: Do.PULL_FORWARD, Do.PULL_FORWARD: Do.PUSH_BACK,
	Do.ADD_MOSS: Do.REMOVE_MOSS, Do.REMOVE_MOSS: Do.ADD_MOSS,
}

var _exact := {} # Heights and places with their fractions, while painting.
var _start := {}
var _done := {}
var _last := Vector2.ZERO


func _init() -> void:
	title = "Shape walls"
	hint = "Brush over walls that are there already. Right does the opposite. The middle of the brush works hardest."
	size_field = "size"
	fields = [
		{"name": "do", "label": "Do", "type": "choice", "usual": 0, "options": [
			"Raise", "Lower", "Set to height", "Even out heights", "Push back", "Pull forward", "Add moss", "Remove moss", "New looks"]},
		{"name": "size", "label": "Brush size", "type": "int", "min": 8, "max": 300, "usual": 80},
		{"name": "strength", "label": "Strength", "type": "int", "min": 1, "max": 100, "usual": 30, "suffix": "%"},
		{"name": "height", "label": "Height", "type": "int", "min": 10, "max": 120, "usual": 44, "tip": "For \"Set to height\"."},
	]
	super()


func press(at: Vector2, right: bool, _event: InputEventMouseButton) -> void:
	_exact.clear()
	_start.clear()
	_done.clear()
	_last = at
	_dab(at, right)
	editor.changed()


func drag(at: Vector2, right: bool) -> void:
	along(_last, at, values.size / 8.0, func(place: Vector2) -> void: _dab(place, right))
	_last = at
	editor.changed()


func release(_at: Vector2, _right: bool) -> void:
	editor.settle(_start)


func draw(on: CanvasItem) -> void:
	brush(on, values.size / 2.0)


func _dab(at: Vector2, right: bool) -> void:
	var todo: int = _OPPOSITE.get(values.do, values.do) if right else values.do
	var pillars := editor.level.of_kind("pillar").filter(editor.can_touch)
	var random := RandomNumberGenerator.new()
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.012
	for pillar: Dictionary in pillars:
		# How close the brush is to any part of it.
		var closest := Vector2(clampf(at.x, pillar.x - 6, pillar.x + 6), clampf(at.y, pillar.y - pillar.h, pillar.y))
		var reach: float = 1.0 - closest.distance_to(at) / (values.size / 2.0)
		if reach <= 0.0:
			continue
		var amount: float = smoothstep(0.0, 0.8, reach) * values.strength / 100.0
		if not _exact.has(pillar.id):
			_exact[pillar.id] = Vector2(pillar.h, pillar.y)
			_start[pillar.id] = Vector2i(pillar.x, pillar.y)
		var exact: Vector2 = _exact[pillar.id]
		match todo:
			Do.RAISE:
				exact.x += amount * 4.0
			Do.LOWER:
				exact.x -= amount * 4.0
			Do.SET:
				exact.x = lerpf(exact.x, values.height, amount)
			Do.EVEN_OUT:
				exact.x = lerpf(exact.x, _height_around(pillar, pillars), amount)
			Do.PUSH_BACK:
				exact.y -= amount * 2.0
			Do.PULL_FORWARD:
				exact.y += amount * 2.0
			Do.ADD_MOSS, Do.REMOVE_MOSS, Do.NEW_LOOKS:
				if not _done.has(pillar.id) and random.randf() < amount * 2.0:
					_done[pillar.id] = true
					if todo == Do.NEW_LOOKS:
						pillar.look = random.randi_range(0, 11)
					else:
						var percent := randf_range(60, 100) if todo == Do.ADD_MOSS else 0.0
						pillar.merge(Walls.moss_for(Vector2(pillar.x, pillar.y), percent, pillar.h, pillar.dark, random, noise), true)
		exact.x = clampf(exact.x, 10, 120)
		_exact[pillar.id] = exact
		pillar.h = roundi(exact.x)
		pillar.y = roundi(exact.y)


func _height_around(pillar: Dictionary, pillars: Array) -> float:
	var sum := 0.0
	var count := 0
	for other: Dictionary in pillars:
		if absi(other.x - pillar.x) < 40 and absi(other.y - pillar.y) < 24:
			sum += other.h
			count += 1
	return sum / count
