extends "../tool.gd"
## Paints whole walls: along the edge of the ground, or wherever you draw.

const Edge := preload("../edge.gd")
const Walls := preload("../walls.gd")
## How far from the edge of the ground you can paint.
const REACH := 90.0
## Pillars this close to a new wall make room for it.
const REPLACED := 15.0

var _edge: Edge
var _line: Walls.Line
var _loop := -1
var _index := 0
var _last := Vector2.ZERO
var _before: Array[Dictionary] = []
var _variation := 1


func _init() -> void:
	title = "Paint walls"
	hint = "Drag along the edge of the ground to build a wall on it. Right removes pillars. Every stroke looks a bit different."
	size_field = "eraser"
	fields = [
		{"name": "height", "label": "Height", "type": "int", "min": 10, "max": 120, "usual": 44},
		{"name": "slope", "label": "Slope", "type": "int", "min": -100, "max": 100, "usual": 0,
			"tip": "How much higher the wall gets for every 100 pixels you paint. Below 0 it gets lower."},
		{"name": "lowest", "label": "Slope down to", "type": "int", "min": 10, "max": 120, "usual": 14},
		{"name": "highest", "label": "Slope up to", "type": "int", "min": 10, "max": 120, "usual": 110},
		{"name": "uneven", "label": "Unevenness", "type": "int", "min": 0, "max": 60, "usual": 12},
		{"name": "snap", "label": "Follow the edge", "type": "bool", "usual": true, "tip": "Off: the wall goes exactly where you draw."},
		{"name": "fit", "label": "Fit to the room", "type": "bool", "usual": true,
			"tip": "Lower at the sides, and only a low edge at the front so it never hides anyone."},
		{"name": "sides", "label": "Side height", "type": "int", "min": 10, "max": 100, "usual": 60, "suffix": "%"},
		{"name": "inset", "label": "Forward / back", "type": "int", "min": -40, "max": 60, "usual": 9,
			"tip": "How far the wall stands inside the edge of the ground."},
		{"name": "rows", "label": "Rows", "type": "int", "min": 1, "max": 5, "usual": 1, "tip": "More rows behind the first one, only at the back."},
		{"name": "row_step", "label": "Row step", "type": "int", "min": -30, "max": 60, "usual": 14, "tip": "How much higher each row is than the one in front of it."},
		{"name": "gap", "label": "Extra gap", "type": "int", "min": -4, "max": 60, "usual": 0},
		{"name": "moss", "label": "Moss", "type": "int", "min": 0, "max": 100, "usual": 50, "suffix": "%"},
		{"name": "dressing", "label": "Plants, rubble", "type": "int", "min": 0, "max": 100, "usual": 0, "suffix": "%", "tip": "Along the foot of the wall."},
		{"name": "replace", "label": "Replace walls", "type": "bool", "usual": true, "tip": "Pillars that are in the way make room."},
		{"name": "eraser", "label": "Eraser size", "type": "int", "min": 4, "max": 120, "usual": 24},
	]
	super()


func add_buttons(into: Container) -> void:
	into.add_child(editor.Form.button("Build walls around all ground", func() -> void:
		editor.begin()
		build_all()
		editor.commit(), "Uses the settings above. Replaces the walls that are there."))


func build_all() -> void:
	_edge = Edge.new(editor.level)
	_before = editor.level.objects.duplicate(true)
	var line := Walls.Line.new()
	for loop in _edge.loops.size():
		for i in _edge.loops[loop].size():
			_add_place(line, loop, i)
		_build(line)
		_before = editor.level.objects.duplicate(true)
		line = Walls.Line.new()
	editor.changed()


func press(at: Vector2, right: bool, _event: InputEventMouseButton) -> void:
	_last = at
	if right:
		_erase(at)
		return
	_before = editor.level.objects.duplicate(true)
	_line = Walls.Line.new()
	_loop = -1
	_variation = randi() % 100000
	if values.snap:
		_edge = Edge.new(editor.level)
		var place := _edge.nearest(at, REACH)
		if place.is_empty():
			editor.say("There is no edge of the ground here. Turn off \"Follow the edge\" to build anywhere")
			return
		_loop = place[0]
		_index = place[1]
		_add_place(_line, _loop, _index)
	else:
		_line.add(at, Vector2.UP)
	_build(_line)
	editor.changed()


func drag(at: Vector2, right: bool) -> void:
	if right:
		along(_last, at, values.eraser / 4.0, _erase)
		_last = at
		return
	if values.snap:
		if _loop < 0:
			return
		var place := _edge.nearest(at, REACH)
		if place.is_empty() or place[0] != _loop:
			return
		for i in _edge.between(_loop, _index, place[1]):
			_add_place(_line, _loop, i)
		_index = place[1]
	elif at.distance_to(_last) >= 2.0:
		along(_last, at, 2.0, func(point: Vector2) -> void: _line.add(point, Vector2.UP))
		_last = at
	else:
		return
	_build(_line)
	editor.changed()


func draw(on: CanvasItem) -> void:
	if editor.pressed == MOUSE_BUTTON_RIGHT:
		brush(on, values.eraser / 2.0, Color(1, 0.5, 0.4))
		return
	on.draw_circle(editor.mouse, 2.0, Color(1, 1, 1, 0.8))
	if values.snap and editor.pressed == 0 and editor.over_canvas:
		on.draw_arc(editor.mouse, 6.0, 0, TAU, 24, Color(1, 1, 1, 0.7), 1.0 / editor.zoom)


func _add_place(line: Walls.Line, loop: int, i: int) -> void:
	var out := _edge.outward[loop][i]
	line.add(_edge.loops[loop][i] - out * values.inset, out)


## Always from what was there before the stroke, because it is still growing.
func _build(line: Walls.Line) -> void:
	editor.level.objects = _before.duplicate(true)
	if values.replace:
		var cells := {} # Of the line, to find what is close by.
		for point in line.at:
			cells[Vector2i((point / REPLACED).floor())] = true
		editor.level.objects = editor.level.objects.filter(func(object: Dictionary) -> bool:
			if not _is_in_the_way(object):
				return true
			var foot := Vector2(object.x, object.y - (LevelArt.SUNK if object.kind == "pillar" and object.dark else 0))
			return not _is_near(foot, line, cells))
	for pillar in Walls.build(editor.level, line, values, _variation):
		editor.level.add(pillar)
	if values.dressing > 0:
		for thing in Walls.dress(editor.level, line, values.dressing, _variation):
			editor.level.add(thing)


func _is_in_the_way(object: Dictionary) -> bool:
	if object.kind == "pillar":
		return object.depth == 0 # The others stand behind the opening of a doorway.
	return values.dressing > 0 and object.kind in ["plant", "stone"]


static func _is_near(at: Vector2, line: Walls.Line, cells: Dictionary) -> bool:
	var cell := Vector2i((at / REPLACED).floor())
	var close := false
	for y in range(-1, 2):
		for x in range(-1, 2):
			close = close or cells.has(cell + Vector2i(x, y))
	if not close:
		return false
	for point in line.at:
		if point.distance_squared_to(at) < REPLACED * REPLACED:
			return true
	return false


func _erase(at: Vector2) -> void:
	editor.remove_near(at, values.eraser / 2.0, ["pillar"])
