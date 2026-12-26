extends "../tool.gd"
## Lays worn stone steps.

const ROW := 11

var _from := Vector2.ZERO


func _init() -> void:
	title = "Steps"
	hint = "Drag a rectangle from the upper floor to the lower one. It is filled with slabs, and gets ground where there was none."
	fields = [
		{"name": "bend", "label": "Bend", "type": "int", "min": -80, "max": 80, "usual": 0, "tip": "How far the top is to the side of the bottom."},
		{"name": "ground", "label": "Add ground", "type": "bool", "usual": true},
		{"name": "clear", "label": "Make room", "type": "bool", "usual": true, "tip": "Removes the pillars and plants that are in the way."},
		{"name": "surface", "label": "Surface", "type": "surface", "usual": 1},
	]
	super()


func press(at: Vector2, _right: bool, _event: InputEventMouseButton) -> void:
	_from = at


func release(at: Vector2, right: bool) -> void:
	var area := Rect2(_from, at - _from).abs()
	if right or area.size.x < 24 or area.size.y < ROW:
		return
	var level := editor.level
	if values.clear:
		level.objects = level.objects.filter(func(object: Dictionary) -> bool:
			var inside := _sides(area, object.y)
			var in_the_way: bool = object.kind in ["pillar", "plant", "stone"] and object.y > area.position.y - 4 and object.y < area.end.y + 6
			return not in_the_way or object.x < inside.x - 2 or object.x > inside.y + 2)
	if values.ground:
		for y in range(int(area.position.y) - 6, int(area.end.y) + 6):
			var inside := _sides(area, y)
			for x in range(maxi(0, int(inside.x) - 9), mini(level.size.x, int(inside.y) + 9)):
				if level.surface_at(x, y) == 0:
					level.fill_row(y, x, x + 1, values.surface)
	var y := area.position.y
	while y < area.end.y:
		_lay_row(level, area, y, y + ROW >= area.end.y)
		y += ROW
	editor.changed(true)


func draw(on: CanvasItem) -> void:
	if editor.pressed != MOUSE_BUTTON_LEFT:
		return
	var area := Rect2(_from, editor.mouse - _from).abs()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in 13:
		var y := lerpf(area.position.y, area.end.y, i / 12.0)
		var inside := _sides(area, y)
		left.append(Vector2(inside.x, y))
		right.append(Vector2(inside.y, y))
	right.reverse()
	left.append_array(right)
	left.append(left[0])
	on.draw_polyline(left, Color.WHITE, 1.0 / editor.zoom)


func _sides(area: Rect2, y: float) -> Vector2:
	var down := clampf((y - area.position.y) / maxf(1.0, area.size.y), 0.0, 1.0)
	var aside: float = values.bend * (1.0 - smoothstep(0.05, 0.95, down))
	return Vector2(area.position.x, area.end.x) + Vector2.ONE * aside


func _lay_row(level: Level, area: Rect2, y: float, last: bool) -> void:
	var widths := LevelArt.SLAB_WIDTHS
	var inside := _sides(area, y + ROW / 2.0)
	var x := inside.x - randf_range(2, 7)
	while x < inside.y - 4.0:
		var look := randi_range(4 if last else 0, widths.size() - 3)
		while look < widths.size() - 1 and x + widths[look] > inside.y + 7.0:
			look += 1
		level.add({
			"kind": "slab", "x": roundi(x + widths[look] / 2.0), "y": roundi(y) + randi_range(-1, 1) - 2,
			"look": look + (widths.size() if randf() < 0.5 else 0),
		})
		x += widths[look] - randi_range(0, 2)
