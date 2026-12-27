extends "../tool.gd"
## Puts down one thing at a time.

const Walls := preload("../walls.gd")

const KINDS: Array[String] = ["prop", "stone", "plant", "moss", "slab", "door", "passage", "exit", "arrival", "spawn", "block"]

var kind := ""
var _choosing := true
var _new := {} # What the next one will be like.
var _placed: Dictionary
var _corner := Vector2.ZERO


## With a kind there is no list to choose from.
static func only(one_kind: String) -> RefCounted:
	var tool := new()
	tool._choosing = false
	tool.title = "Single pillars"
	tool.hint = "Left places one, and drags it while you hold the button. Right removes the one under the mouse."
	tool.pick(one_kind)
	return tool


func _init() -> void:
	title = "Place things"
	hint = "Left places one, and drags it while you hold the button. Right removes the one under the mouse. Exits and invisible walls are drawn as rectangles."
	pick("prop")
	super()


func pick(to: String) -> void:
	kind = to
	_new = LevelKinds.completed({"kind": kind, "x": 0, "y": 0})
	fields.clear()
	if _choosing:
		fields.append({"name": "kind", "label": "Thing", "type": "choice", "usual": 0,
			"options": KINDS.map(func(name: String) -> String: return LevelKinds.ALL[name].label)})
	var known: Array = LevelKinds.ALL[kind].fields
	if known.any(func(field: Dictionary) -> bool: return field.type == "look"):
		fields.append({"name": "vary", "label": "Vary the look", "type": "bool", "usual": true, "tip": "Another look every time."})
	if kind == "pillar":
		fields.append({"name": "auto", "label": "Pick the foot", "type": "bool", "usual": true, "tip": "Runs into the dark by itself where there is no ground."})
	if kind in ["door", "passage"]:
		fields.append({"name": "open_up", "label": "Make room", "type": "bool", "usual": true, "tip": "Adds the ground in it, and moves pillars out of the way."})
	fields.append_array(known.filter(func(field: Dictionary) -> bool: return not (_is_area() and field.name in ["w", "h"])))
	for field in fields:
		if not values.has(field.name):
			values[field.name] = field.usual
	for field: Dictionary in known:
		values[field.name] = _new[field.name]
	values.kind = maxi(0, KINDS.find(kind))


func set_value(name: String, to: Variant) -> void:
	if name == "kind":
		pick(KINDS[to])
		editor.show_tool_panel()
		return
	super(name, to)
	if _new.has(name):
		_new[name] = to
	if name == "look":
		values.vary = false
		editor.show_tool_panel()
	elif name == "to": # Other arrival markers to choose from.
		_new.arrive = ""
		values.arrive = ""
		editor.show_tool_panel()


func press(at: Vector2, right: bool, _event: InputEventMouseButton) -> void:
	if right:
		for object in editor.hits(at):
			if LevelKinds.layer_of(object) == LevelKinds.ALL[kind].layer:
				editor.level.objects.erase(object)
				break
		editor.changed()
		return
	if kind == "spawn": # There is only one.
		editor.level.objects = editor.level.objects.filter(func(object: Dictionary) -> bool: return object.kind != "spawn")
	_corner = editor.snapped_to_grid(at)
	_placed = editor.level.add(_next_at(at))
	if kind == "arrival":
		_placed.name = _free_name(_placed.name)
	if _is_area():
		_placed.w = 4
		_placed.h = 4
	editor.changed()


func drag(at: Vector2, right: bool) -> void:
	if right or _placed.is_empty():
		return
	if _is_area():
		var area := Rect2i(Rect2(_corner, Vector2(editor.snapped_to_grid(at)) - _corner).abs())
		_placed.merge({"x": area.position.x, "y": area.position.y, "w": maxi(4, area.size.x), "h": maxi(4, area.size.y)}, true)
	else:
		var there := _next_at(at)
		_placed.x = there.x
		_placed.y = there.y
		if kind == "pillar":
			_placed.dark = there.dark
	editor.changed()


func release(_at: Vector2, right: bool) -> void:
	if right or _placed.is_empty():
		return
	if _is_area() and _placed.w <= 4 and _placed.h <= 4: # Only clicked.
		_placed.w = 32
		_placed.h = 16
	if values.get("open_up", false) and kind in ["door", "passage"]:
		_open_up(_placed)
	editor.select([_placed.id])
	_placed = {}
	if _new.has("look") and values.vary: # The setting stays on for kinds without looks.
		var last: Dictionary = LevelKinds.ALL[kind].fields.filter(func(field: Dictionary) -> bool: return field.name == "look")[0]
		_new.look = randi_range(last.min, last.max)
	editor.changed(true)


func draw(on: CanvasItem) -> void:
	if not editor.over_canvas or editor.pressed != 0:
		return
	if _is_area():
		var at := editor.snapped_to_grid(editor.mouse)
		on.draw_line(at - Vector2i(6, 0), at + Vector2i(6, 0), Color.WHITE)
		on.draw_line(at - Vector2i(0, 6), at + Vector2i(0, 6), Color.WHITE)
		return
	editor.draw_ghost(on, _next_at(editor.mouse))


func _next_at(at: Vector2) -> Dictionary:
	var result := _new.duplicate()
	var place := editor.snapped_to_grid(at)
	result.x = place.x
	result.y = place.y
	if kind == "pillar" and values.auto:
		result.dark = Walls.runs_into_the_dark(editor.level, Vector2(place))
	return result


func _is_area() -> bool:
	return kind in ["exit", "block"]


func _free_name(wanted: String) -> String:
	var taken := editor.level.of_kind("arrival").filter(func(object: Dictionary) -> bool: return object.id != _placed.id).map(func(object: Dictionary) -> String: return object.name)
	var result := wanted
	var number := 2
	while result in taken:
		result = wanted + str(number)
		number += 1
	return result


func _open_up(way: Dictionary) -> void:
	var level := editor.level
	var beside := level.surface_at(way.x, way.y + 20) if way.kind == "door" else level.surface_at(way.x - LevelArt.outward(way.way).x * 20, way.y - LevelArt.outward(way.way).y * 20)
	var surface := maxi(1, beside)
	var area := LevelArt.passage(way, -LevelArt.OVERLAP, LevelArt.PASSAGE_LENGTH) if way.kind == "passage" \
		else Rect2i(way.x - LevelArt.DOOR_WIDTH / 2 - 6, way.y - LevelArt.DOOR_DEPTH, LevelArt.DOOR_WIDTH + 12, LevelArt.DOOR_DEPTH + LevelArt.OVERLAP)
	# A bit wider, because the ground goes on under the walls.
	var painted := area if way.kind == "door" else area.grow_individual(0, 9, 0, 9) if way.way > 0 else area.grow_individual(9, 0, 9, 0)
	for y in range(painted.position.y, painted.end.y):
		for x in range(maxi(0, painted.position.x), mini(level.size.x, painted.end.x)):
			if level.surface_at(x, y) == 0:
				level.fill_row(y, x, x + 1, surface)
	var cleared := Rect2i(way.x - 34, way.y - 28, 68, 44) if way.kind == "door" else area.grow(3)
	level.objects = level.objects.filter(func(object: Dictionary) -> bool:
		return object.kind not in ["pillar", "stone", "plant"] or not cleared.has_point(Vector2i(object.x, object.y)))
	if way.kind == "door": # The wall goes on behind the darkness, and over the opening.
		var x := -30
		while x <= 32:
			var look := randi_range(0, 11)
			level.add({"kind": "pillar", "x": way.x + x, "y": way.y - 17, "look": look, "h": 57 + randi_range(-4, 4), "depth": -16, "shadow": false})
			x += LevelArt.WIDTHS[look] - 3
