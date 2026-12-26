extends "../tool.gd"
## Strews plants, stones and moss over the ground.

const WHAT: Array[Array] = [["plant"], ["stone"], ["moss"], ["plant", "plant", "stone", "moss"]]

var _last := Vector2.ZERO


func _init() -> void:
	title = "Scatter"
	hint = "Paints plants, stones or moss patches onto the ground. Right removes them."
	size_field = "size"
	fields = [
		{"name": "what", "label": "What", "type": "choice", "options": ["Grass and plants", "Stones", "Moss patches", "A mix"], "usual": 0},
		{"name": "size", "label": "Brush size", "type": "int", "min": 8, "max": 300, "usual": 60},
		{"name": "density", "label": "Density", "type": "int", "min": 1, "max": 100, "usual": 30, "suffix": "%"},
		{"name": "stones", "label": "Big stones", "type": "bool", "usual": false},
	]
	super()


func press(at: Vector2, right: bool, _event: InputEventMouseButton) -> void:
	_last = at
	_dab(at, right)


func drag(at: Vector2, right: bool) -> void:
	if at.distance_to(_last) < values.size / 6.0:
		return
	along(_last, at, values.size / 4.0, func(place: Vector2) -> void: _dab(place, right))
	_last = at


func draw(on: CanvasItem) -> void:
	brush(on, values.size / 2.0, Color(1, 0.5, 0.4) if editor.pressed == MOUSE_BUTTON_RIGHT else Color.WHITE)


func _dab(at: Vector2, right: bool) -> void:
	var kinds: Array = WHAT[values.what]
	var radius: float = values.size / 2.0
	if right:
		editor.remove_near(at, radius, kinds)
		return
	# The more there is already, the harder it gets to find a place.
	var room := lerpf(26.0, 5.0, values.density / 100.0)
	var near := editor.level.objects.filter(func(object: Dictionary) -> bool:
		return object.kind in kinds and Vector2(object.x, object.y).distance_to(at) < radius + 40.0)
	for i in clampi(roundi(radius * radius / (room * room)), 1, 60):
		var place := at + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * radius
		if editor.level.surface_at(int(place.x), int(place.y)) == 0:
			continue
		var kind: String = kinds.pick_random()
		var apart := room * (2.0 if kind == "moss" else 1.0)
		if near.any(func(object: Dictionary) -> bool: return Vector2(object.x, object.y).distance_to(place) < apart):
			continue
		var look := randi_range(0, 11) if kind == "plant" else randi_range(0, 7) if kind == "moss" else randi_range(0, 7) if values.stones else randi_range(8, 15)
		near.append(editor.level.add({"kind": kind, "x": roundi(place.x), "y": roundi(place.y), "look": look}))
	editor.changed()
