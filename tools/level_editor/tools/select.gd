extends "../tool.gd"
## Picks things, and moves them.

enum Doing { NOTHING, MOVING, BOXING }

var _doing := Doing.NOTHING
var _from := Vector2.ZERO
var _box := Rect2()
var _before := {} # Where everything was that is being moved, by id.
var _moved := false
var _adding := false


func _init() -> void:
	title = "Select and move"
	hint = "Click to pick, Shift to add, drag a box around several. Click again for what is behind it, double-click for a whole wall.\nArrow keys move back and forward (Shift: 8 pixels), Ctrl + up/down changes the height, Page up/down the draw order."
	super()


func press(at: Vector2, right: bool, event: InputEventMouseButton) -> void:
	if right:
		editor.select([])
		return
	_from = at
	_moved = false
	_adding = event.shift_pressed
	var hits := editor.hits(at)
	if hits.is_empty():
		_doing = Doing.BOXING
		_box = Rect2(at, Vector2.ZERO)
		if not _adding:
			editor.select([])
		return
	if event.double_click and hits[0].kind == "pillar":
		editor.select(editor.connected(hits[0]), _adding)
	elif _adding:
		editor.toggle(hits[0].id)
		return
	elif not hits.any(func(object: Dictionary) -> bool: return editor.selection.has(object.id)):
		editor.select([hits[0].id])
	_doing = Doing.MOVING
	_before.clear()
	for object in editor.selected():
		_before[object.id] = Vector2i(object.x, object.y)


func drag(at: Vector2, _right: bool) -> void:
	match _doing:
		Doing.BOXING:
			_box = Rect2(_from, at - _from).abs()
		Doing.MOVING:
			var by := at - _from
			if not _moved and by.length() * editor.zoom < 4.0:
				return
			_moved = true
			if Input.is_key_pressed(KEY_SHIFT): # Straight along one axis.
				by = Vector2(by.x, 0) if absf(by.x) > absf(by.y) else Vector2(0, by.y)
			for object in editor.selected():
				if _before.has(object.id):
					var to := editor.snapped_to_grid(Vector2(_before[object.id]) + by)
					object.x = to.x
					object.y = to.y
			editor.changed()


func release(at: Vector2, _right: bool) -> void:
	if _doing == Doing.BOXING and _box.size.length() > 2.0:
		var ids := []
		for object in editor.level.objects:
			if editor.can_touch(object) and _box.has_point(Rect2(LevelArt.bounds(object, editor.level)).get_center()):
				ids.append(object.id)
		editor.select(ids, _adding)
	elif _doing == Doing.MOVING:
		if _moved:
			editor.settle(_before)
		else: # Clicked again on the same place: whatever is behind the picked one.
			var hits := editor.hits(at)
			var place := hits.find_custom(func(object: Dictionary) -> bool: return editor.selection.has(object.id))
			if editor.selection.size() == 1 and place >= 0 and editor.clicked_again:
				editor.select([hits[(place + 1) % hits.size()].id])
	_doing = Doing.NOTHING


func key(event: InputEventKey) -> bool:
	if editor.selection.is_empty():
		return false
	var by := Vector2i.ZERO
	match event.keycode:
		KEY_UP: by = Vector2i.UP
		KEY_DOWN: by = Vector2i.DOWN
		KEY_LEFT: by = Vector2i.LEFT
		KEY_RIGHT: by = Vector2i.RIGHT
		KEY_PAGEUP, KEY_PAGEDOWN:
			var way := -1 if event.keycode == KEY_PAGEUP else 1
			editor.change_selected("draw order", func(object: Dictionary) -> void:
				if object.has("depth"):
					object.depth = clampi(object.depth + way * (8 if event.shift_pressed else 1), -200, 200))
			return true
		_: return false
	var far := 8 if event.shift_pressed else 1
	if event.is_command_or_control_pressed():
		editor.change_selected("height", func(object: Dictionary) -> void:
			if object.kind == "pillar":
				object.h = clampi(object.h - by.y * far, 10, 120))
		return true
	var before := {}
	for object in editor.selected():
		before[object.id] = Vector2i(object.x, object.y)
	editor.change_selected("move", func(object: Dictionary) -> void:
		object.x += by.x * far
		object.y += by.y * far
		editor.settle_one(object, before[object.id]))
	return true


func draw(on: CanvasItem) -> void:
	if _doing == Doing.BOXING:
		on.draw_rect(_box, Color(0.4, 0.8, 1.0, 0.15))
		on.draw_rect(_box, Color(0.4, 0.8, 1.0), false, 1.0 / editor.zoom)
	elif _doing == Doing.NOTHING:
		var hits := editor.hits(editor.mouse) if editor.over_canvas else []
		if not hits.is_empty():
			on.draw_rect(LevelArt.bounds(hits[0], editor.level), Color(1, 1, 1, 0.5), false, 1.0 / editor.zoom)
