extends "../tool.gd"
## Gives the ground its shape, and paints what it is made of.

const Brush := preload("../brush.gd")

enum Do { ADD, PAINT, ERASE, SMOOTH }
enum With { BRUSH, RECTANGLE, FREEHAND, FILL }

var _last := Vector2.ZERO
var _outline := PackedVector2Array()


func _init() -> void:
	title = "Ground"
	hint = "Left paints, right takes ground away. Without ground there is only darkness, and nobody can walk there."
	size_field = "size"
	fields = [
		{"name": "do", "label": "Do", "type": "choice", "options": ["Add ground", "Paint only on ground", "Take ground away", "Smooth the edge"], "usual": 0},
		{"name": "with", "label": "With a", "type": "choice", "options": ["Brush", "Rectangle", "Freehand outline", "Fill (whole surface)"], "usual": 0},
		{"name": "surface", "label": "Surface", "type": "surface", "usual": 1},
		{"name": "size", "label": "Brush size", "type": "int", "min": 1, "max": 200, "usual": 40},
		{"name": "rough", "label": "Ragged edge", "type": "int", "min": 0, "max": 40, "usual": 4, "tip": "How uneven the edge of the brush is."},
		{"name": "cover", "label": "Cover", "type": "int", "min": 5, "max": 100, "usual": 100, "suffix": "%", "tip": "Less than 100 paints in natural patches."},
	]
	super()


func press(at: Vector2, right: bool, _event: InputEventMouseButton) -> void:
	_last = at
	_outline = PackedVector2Array([at])
	if values.with == With.FILL and not right and values.do != Do.SMOOTH:
		if not Brush.flood(editor.level, Vector2i(at.floor()), _surface(right), _options(right)):
			editor.say("There is no ground here to fill")
		editor.changed(true)
	elif _uses_brush(right):
		_dab(at, right)
		editor.changed(true)


func drag(at: Vector2, right: bool) -> void:
	if _uses_brush(right):
		along(_last, at, values.size / 6.0, func(place: Vector2) -> void: _dab(place, right))
		editor.changed(true)
	elif values.with == With.FREEHAND and at.distance_to(_outline[-1]) > 2.0:
		_outline.append(at)
	_last = at


func release(at: Vector2, right: bool) -> void:
	if _uses_brush(right) or values.with == With.FILL:
		return
	if values.with == With.RECTANGLE:
		var area := Rect2(_outline[0], at - _outline[0]).abs()
		_outline = PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])
	if _outline.size() > 2:
		Brush.fill_shape(editor.level, _outline, _surface(right), _options(right))
		editor.changed(true)
	_outline.clear()


func draw(on: CanvasItem) -> void:
	var right := editor.pressed == MOUSE_BUTTON_RIGHT
	var colour := Color(1, 0.5, 0.4) if right or values.do == Do.ERASE else Color.WHITE
	if _uses_brush(right):
		brush(on, values.size / 2.0, colour)
	elif editor.pressed != 0 and values.with == With.RECTANGLE and not _outline.is_empty():
		on.draw_rect(Rect2(_outline[0], editor.mouse - _outline[0]).abs(), colour, false, 1.0 / editor.zoom)
	elif editor.pressed != 0 and _outline.size() > 1:
		on.draw_polyline(_outline, colour, 1.0 / editor.zoom)


func _dab(at: Vector2, right: bool) -> void:
	if values.do == Do.SMOOTH and not right:
		Brush.smooth(editor.level, at, values.size / 2.0)
	else:
		Brush.dab(editor.level, at, values.size / 2.0, _surface(right), _options(right))


func _uses_brush(right: bool) -> bool:
	return values.with == With.BRUSH or (values.do == Do.SMOOTH and not right) or (values.with == With.FILL and right)


func _surface(right: bool) -> int:
	return 0 if right or values.do == Do.ERASE else values.surface


func _options(right: bool) -> Dictionary:
	var erasing := _surface(right) == 0
	return {
		"rough": values.rough, "cover": 100 if erasing else values.cover,
		"only_on": "ground" if values.do == Do.PAINT and not erasing else "all",
	}
