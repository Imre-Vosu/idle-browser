extends Node
## The level editor. Start it with the "Level Editor" button in Godot, or with
##   godot --path . res://tools/level_editor/level_editor.tscn
##
## This part keeps the open level, the camera, the selection and undo. The window
## around it is in panels.gd, and what the mouse does in tools/. How to use it is
## in docs/Tech/Level Editor.md.

const Form := preload("form.gd")
const History := preload("history.gd")
const Panels := preload("panels.gd")
const Tool := preload("tool.gd")
const Walls := preload("walls.gd")
const MapExporter := preload("res://addons/map_export/map_exporter.gd")
const CHARACTER := preload("res://assets/sprites/character.png")

const ZOOMS: Array[float] = [0.5, 1.0, 2.0, 3.0, 4.0, 6.0, 8.0]
const HOME := "user://level_editor/"
const STAMPS := "res://tools/level_editor/stamps/"
const AUTOSAVE_SECONDS := 20.0
const GRID := 16

signal level_opened
signal selection_changed
signal history_changed

var level: Level
var view := LevelView.new()
var history := History.new()
var tools: Array[Tool] = []
var tool: Tool
var panels: Panels

var selection := {} # Ids of what is picked.
var locked_layers: Array[String] = []
var clipboard: Array[Dictionary] = []
var unsaved := false
var problems := PackedStringArray()

## Where the mouse is in the level, which button is down on it, and whether it is
## over the level at all.
var mouse := Vector2.ZERO
var pressed := 0
var over_canvas := false
## True for a click on the same place as the one before.
var clicked_again := false

var zoom := 2.0
var centre := Vector2.ZERO
var grid_shown := false
var snap := false
var solids_shown := false
var markers_shown := true

var _camera := Camera2D.new()
var _overlay := Node2D.new()
var _before := {}
var _panning := false
var _space_down := false
var _last_click := Vector2.INF
var _coalesce := "" # The last small change, which the next one like it joins.
var _coalesced_at := 0
var _revision := 0
var _solids_picture: ImageTexture
var _solids_revision := -1
var _autosave_in := AUTOSAVE_SECONDS


func _ready() -> void:
	get_window().content_scale_size = Vector2i.ZERO
	get_window().gui_embed_subwindows = true
	get_window().min_size = Vector2i(900, 600)
	if "--no-maximize" not in OS.get_cmdline_user_args():
		get_window().mode = Window.MODE_MAXIMIZED
	get_window().size_changed.connect(_on_window_resized)
	get_tree().auto_accept_quit = false
	DirAccess.make_dir_recursive_absolute(HOME)
	add_child(view)
	add_child(_camera)
	_overlay.z_index = 100
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	for script: String in ["select", "ground", "wall", "", "shape_walls", "scatter", "steps", "place", "walk"]:
		var one: Tool = preload("tools/place.gd").only("pillar") if script == "" else load("res://tools/level_editor/tools/%s.gd" % script).new()
		one.editor = self
		tools.append(one)
	panels = Panels.new()
	panels.editor = self
	add_child(panels)
	pick_tool(tools[0])

	var settings := ConfigFile.new()
	settings.load(HOME + "settings.cfg")
	var names := Level.names()
	var first: String = settings.get_value("editor", "level", "")
	if first not in names:
		first = names[0] if not names.is_empty() else ""
	if first == "":
		show_level(new_level("first_level", true))
	else:
		open_level(first)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		panels.when_saved(get_tree().quit)


func _process(delta: float) -> void:
	mouse = _overlay.get_global_mouse_position()
	over_canvas = get_viewport().gui_get_hovered_control() == null
	if tool != null:
		tool.update(delta)
	_overlay.queue_redraw()
	_autosave_in -= delta
	if _autosave_in <= 0.0:
		_autosave_in = AUTOSAVE_SECONDS
		if unsaved:
			_write(HOME + level.name + ".json", level.to_text())


# Files

func open_level(level_name: String) -> void:
	var opened := Level.open(level_name)
	if opened == null:
		say("%s can't be opened. The Godot console says why" % level_name)
		return
	show_level(opened)
	if FileAccess.file_exists(HOME + level_name + ".json"):
		panels.ask("%s has changes that were never saved, from the last time you worked on it. Bring them back?" % level_name, "Bring back", func() -> void:
			var saved := Level.from_text(level_name, FileAccess.get_file_as_string(HOME + level_name + ".json"))
			if saved != null:
				show_level(saved)
				unsaved = true
				level_opened.emit()
		, func() -> void: _forget_autosave())


func show_level(to: Level) -> void:
	level = to
	unsaved = false
	selection.clear()
	history.clear()
	_before = {}
	_revision += 1
	view.show_level(level)
	if tool != null: # Someone walking around has to start again here.
		tool.stop()
		tool.start()
	fit_view()
	check()
	var settings := ConfigFile.new()
	settings.set_value("editor", "level", level.name)
	settings.save(HOME + "settings.cfg")
	level_opened.emit()
	selection_changed.emit()
	history_changed.emit()


func _on_window_resized() -> void:
	if level != null:
		fit_view.call_deferred()


## With a round room in the middle to start from, or empty.
func new_level(level_name: String, with_room: bool) -> Level:
	var made := Level.create(level_name, Vector2i(752, 560))
	made.add({"kind": "spawn", "x": 376, "y": 300})
	if with_room:
		var outline := PackedVector2Array()
		for i in 90:
			var angle := i * TAU / 90
			var wave := 1.0 + 0.05 * sin(angle * 3.0 + 1.0) + 0.03 * sin(angle * 5.0)
			outline.append(Vector2(376, 300) + Vector2(cos(angle) * 270.0, sin(angle) * 170.0) * wave)
		preload("brush.gd").fill_shape(made, outline, LevelArt.surface_number("dirt"), {"cover": 100, "only_on": "all"})
		var before := level
		level = made # The wall tool works on the open level.
		var walls: Tool = load("res://tools/level_editor/tools/wall.gd").new()
		walls.editor = self
		walls.values.dressing = 60
		walls.build_all()
		if before != null:
			level = before
	return made


func save() -> void:
	var error := level.save()
	if error != OK:
		say("Could not save: %s" % error_string(error))
		return
	unsaved = false
	_forget_autosave()
	history_changed.emit()
	check()
	if Array(problems).any(func(problem: String) -> bool: return problem.begins_with("!")):
		say("Saved. Not in the game yet: see the red problems on the right")
	elif MapExporter.export_level(level):
		say("Saved" + (", with something to look at on the right" if not problems.is_empty() else ""))
	else:
		say("Saved, but the map in shared/maps could not be written")


func check() -> void:
	problems = LevelSolids.problems(level)
	panels.show_problems()


func delete_level() -> void:
	for map in DirAccess.get_files_at(LevelSolids.MAPS):
		if map.ends_with(".json") and map.get_basename() != level.name:
			for way: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(LevelSolids.MAPS + map)).exits:
				if way.map == level.name:
					say("%s still has a doorway to this level. Take that away first" % map.get_basename())
					return
	panels.ask("Move %s to the recycle bin?" % level.name, "Delete", func() -> void:
		for path: String in [Level.path_of(level.name), LevelSolids.MAPS + level.name + ".json"]:
			if FileAccess.file_exists(path):
				OS.move_to_trash(ProjectSettings.globalize_path(path))
		_forget_autosave()
		var names := Level.names()
		if names.is_empty():
			show_level(new_level("first_level", true))
		else:
			open_level(names[0]))


func _forget_autosave() -> void:
	if FileAccess.file_exists(HOME + level.name + ".json"):
		DirAccess.remove_absolute(HOME + level.name + ".json")


static func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)


# Changes

## Everything between this and [method commit] is one step of undo.
func begin() -> void:
	_before = History.picture_of(level)


func commit() -> void:
	if _before.is_empty():
		return
	var before := _before
	_before = {}
	if not History.is_different(level, before):
		return
	history.add(before)
	_coalesce = ""
	_mark_changed()
	selection_changed.emit()


func _mark_changed() -> void:
	unsaved = true
	history_changed.emit()


## Shows what is different now.
func changed(ground := false) -> void:
	_revision += 1
	view.refresh(ground)


func undo() -> void:
	if pressed == 0 and history.can_undo():
		history.undo(level)
		_after_step()


func redo() -> void:
	if pressed == 0 and history.can_redo():
		history.redo(level)
		_after_step()


func _after_step() -> void:
	_coalesce = ""
	view.backdrop_colour(level.background)
	changed(true)
	_drop_missing()
	_mark_changed()
	selection_changed.emit()


## Changes everything that is picked. Many small changes with the same name in a
## row, like dragging a slider, are one step of undo.
func change_selected(what: String, action: Callable) -> void:
	change(what + str(selection.keys()), func() -> void:
		for object in selected():
			action.call(object))
	if not what.begins_with("panel"):
		selection_changed.emit()


func change(what: String, action: Callable, ground := false) -> void:
	var now := Time.get_ticks_msec()
	var before := History.picture_of(level)
	action.call()
	if not History.is_different(level, before):
		return
	if what != _coalesce or now - _coalesced_at > 1500:
		history.add(before)
	_coalesce = what
	_coalesced_at = now
	changed(ground)
	_mark_changed()


## Pillars that were moved off the ground, or onto it, get the right foot.
func settle(before: Dictionary) -> void:
	for object in level.objects:
		if before.has(object.id):
			settle_one(object, before[object.id])
	changed()


func settle_one(object: Dictionary, was: Vector2i) -> void:
	if object.kind != "pillar" or Vector2i(object.x, object.y) == was:
		return
	var low := 12 - (LevelArt.SUNK if object.dark else 0)
	var had_ground := level.surface_at(was.x, was.y + low) > 0
	var has_ground := level.surface_at(object.x, object.y + low) > 0
	if had_ground != has_ground:
		object.dark = not has_ground


func remove_near(at: Vector2, radius: float, kinds: Array) -> void:
	var before := level.objects.size()
	level.objects = level.objects.filter(func(object: Dictionary) -> bool:
		if object.kind not in kinds or not can_touch(object):
			return true
		var closest := Vector2(object.x, object.y)
		if object.kind == "pillar": # Any part of it counts, not only the foot.
			closest = Vector2(clampf(at.x, object.x - 5, object.x + 5), clampf(at.y, object.y - object.h + 4, object.y))
		return closest.distance_to(at) > radius)
	if level.objects.size() != before:
		_drop_missing()
		changed()


# Selection

func can_touch(object: Dictionary) -> bool:
	var layer := LevelKinds.layer_of(object)
	return layer not in locked_layers and layer not in view.hidden_layers


## Everything under a place, from front to back.
func hits(at: Vector2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var pixel := Vector2i(at.floor())
	for object in level.objects:
		if can_touch(object) and LevelArt.bounds(object, level).has_point(pixel):
			result.append(object)
	var front := {}
	for i in result.size():
		var object := result[i]
		var order: int = object.y + object.get("depth", 0)
		match object.kind:
			"spawn", "arrival": order += 100000
			"passage", "exit", "block": order -= 100000
			"moss", "slab": order = -200000 + level.objects.find(object)
		front[object.id] = order
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return front[a.id] > front[b.id])
	return result


func selected() -> Array[Dictionary]:
	return level.objects.filter(func(object: Dictionary) -> bool: return selection.has(object.id))


func select(ids: Array, add := false) -> void:
	if not add:
		selection.clear()
	for id: int in ids:
		selection[id] = true
	_coalesce = ""
	selection_changed.emit()


func toggle(id: int) -> void:
	if not selection.erase(id):
		selection[id] = true
	_coalesce = ""
	selection_changed.emit()


## All pillars of a wall: each stands right beside another one.
func connected(first: Dictionary) -> Array:
	var others := level.of_kind("pillar").filter(can_touch)
	var result := [first.id]
	var next := [first]
	while not next.is_empty():
		var from: Dictionary = next.pop_back()
		for other: Dictionary in others.duplicate():
			if absi(other.x - from.x) < 27 and absi(other.y - from.y) < 22:
				others.erase(other)
				if other.id != first.id:
					result.append(other.id)
					next.append(other)
	return result


func _drop_missing() -> void:
	var here := {}
	for object in level.objects:
		here[object.id] = true
	for id: int in selection.keys():
		if not here.has(id):
			selection.erase(id)


func delete_selected() -> void:
	change("delete", func() -> void:
		level.objects = level.objects.filter(func(object: Dictionary) -> bool: return not selection.has(object.id) or object.kind == "spawn"))
	select([])


func copy() -> void:
	clipboard.assign(selected().filter(func(object: Dictionary) -> bool: return object.kind != "spawn").map(LevelKinds.shortened))
	say("Copied %d. Paste with Ctrl+V, also in another level" % clipboard.size())


## Puts the bottom middle of what was copied at a place.
func paste(at: Vector2, things: Array[Dictionary]) -> void:
	if things.is_empty():
		return
	var around := Rect2i(things[0].x, things[0].y, 0, 0)
	for object in things:
		around = around.expand(Vector2i(object.x, object.y))
	var by := snapped_to_grid(at) - Vector2i(around.get_center().x, around.end.y)
	var ids := []
	change("paste", func() -> void:
		for object in things:
			var added := level.add(object)
			added.x += by.x
			added.y += by.y
			ids.append(added.id))
	_coalesce = ""
	pick_tool(tools[0])
	select(ids)


func duplicate_selected() -> void:
	var things: Array[Dictionary] = []
	things.assign(selected().filter(func(object: Dictionary) -> bool: return object.kind != "spawn").map(LevelKinds.shortened))
	if things.is_empty():
		return
	var around := Rect2i(things[0].x, things[0].y, 0, 0)
	for object in things:
		around = around.expand(Vector2i(object.x, object.y))
	paste(Vector2(around.get_center().x + 16, around.end.y + 16), things)


func stamp_names() -> PackedStringArray:
	var result := PackedStringArray()
	if not DirAccess.dir_exists_absolute(STAMPS): # Made with the first stamp.
		return result
	for file in DirAccess.get_files_at(STAMPS):
		if file.ends_with(".json"):
			result.append(file.get_basename())
	return result


func save_stamp(stamp_name: String) -> void:
	DirAccess.make_dir_recursive_absolute(STAMPS)
	var lines := selected().map(func(object: Dictionary) -> String: return "\t" + JSON.stringify(LevelKinds.shortened(object), "", false))
	_write(STAMPS + stamp_name + ".json", "[\n%s\n]\n" % ",\n".join(lines))
	say("Saved the stamp %s" % stamp_name)


func paste_stamp(stamp_name: String) -> void:
	var things: Array[Dictionary] = []
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(STAMPS + stamp_name + ".json"))
	if saved is Array:
		things.assign(saved.map(LevelKinds.completed))
	paste(centre, things)
	say("Drag the stamp to where you want it")


# Mouse and keys

func pick_tool(to: Tool) -> void:
	if tool != null:
		tool.stop()
	tool = to
	tool.start()
	show_tool_panel()


func show_tool_panel() -> void:
	panels.show_tool()


func say(text: String) -> void:
	panels.say(text)


func snapped_to_grid(at: Vector2) -> Vector2i:
	return Vector2i(at.snapped(Vector2.ONE * GRID / 2.0)) if snap else Vector2i(at.round())


## A stroke goes on when the mouse gets over a panel.
func _input(event: InputEvent) -> void:
	if pressed == 0 and not _panning:
		return
	var button := event as InputEventMouseButton
	if event is InputEventMouseMotion or (button != null and not button.pressed):
		_on_mouse(event)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_on_mouse(event)


func _on_mouse(event: InputEvent) -> void:
	mouse = _overlay.get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouse).position
	if event is InputEventMouseMotion:
		if _panning:
			look_at(centre - (event as InputEventMouseMotion).relative / zoom)
		elif pressed != 0:
			tool.drag(mouse, pressed == MOUSE_BUTTON_RIGHT)
		return
	var button := event as InputEventMouseButton
	if button == null:
		return
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if button.pressed:
				var way := 1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1
				if button.ctrl_pressed:
					_resize_brush(way)
				else:
					zoom_by(way, mouse)
		MOUSE_BUTTON_MIDDLE:
			_panning = button.pressed
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
			if button.pressed and pressed == 0:
				var focused := get_viewport().gui_get_focus_owner()
				if focused != null:
					focused.release_focus()
				if _space_down and button.button_index == MOUSE_BUTTON_LEFT:
					_panning = true
					return
				clicked_again = _last_click.distance_to(mouse) * zoom < 4.0
				_last_click = mouse
				pressed = button.button_index
				begin()
				tool.press(mouse, pressed == MOUSE_BUTTON_RIGHT, button)
			elif not button.pressed and _panning:
				_panning = false
			elif not button.pressed and button.button_index == pressed:
				tool.release(mouse, pressed == MOUSE_BUTTON_RIGHT)
				pressed = 0
				commit()


func _resize_brush(way: int) -> void:
	if tool.size_field == "":
		return
	var field: Dictionary = tool.fields.filter(func(one: Dictionary) -> bool: return one.name == tool.size_field)[0]
	var size: int = tool.values[tool.size_field]
	tool.set_value(tool.size_field, clampi(size + way * maxi(1, size / 8), field.min, field.max))
	show_tool_panel()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.keycode == KEY_SPACE:
		_space_down = key.pressed
		return
	if not key.pressed or pressed != 0:
		return
	var control := key.is_command_or_control_pressed()
	get_viewport().set_input_as_handled()
	if control:
		match key.keycode:
			KEY_S: save()
			KEY_Z:
				if key.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y: redo()
			KEY_C: copy()
			KEY_X:
				copy()
				delete_selected()
			KEY_V: paste(mouse, clipboard)
			KEY_D: duplicate_selected()
			KEY_A: select(level.objects.filter(can_touch).map(func(object: Dictionary) -> int: return object.id))
			_: tool.key(key)
		return
	if tool.key(key):
		return
	match key.keycode:
		KEY_DELETE, KEY_BACKSPACE: delete_selected()
		KEY_ESCAPE:
			select([])
			pick_tool(tools[0])
		KEY_BRACKETLEFT: _resize_brush(-1)
		KEY_BRACKETRIGHT: _resize_brush(1)
		KEY_F: fit_view()
		KEY_G: panels.set_option("grid", not grid_shown)
		KEY_N: panels.set_option("snap", not snap)
		KEY_C: panels.set_option("solids", not solids_shown)
		_:
			var number := key.keycode - KEY_1
			if number >= 0 and number < tools.size():
				pick_tool(tools[number])


# The camera

func look_at(at: Vector2) -> void:
	centre = at.clamp(Vector2(-200, -200), Vector2(level.size) + Vector2(200, 200))
	_camera.zoom = Vector2.ONE * zoom
	# The panels cover some of the window, so the middle of the rest is elsewhere.
	_camera.position = ((centre + panels.off_centre() / zoom) * zoom).round() / zoom


func zoom_by(way: int, at: Vector2) -> void:
	var before := zoom
	zoom = ZOOMS[clampi(ZOOMS.find(zoom) + way, 0, ZOOMS.size() - 1)]
	look_at(at + (centre - at) * before / zoom)


func fit_view() -> void:
	var room := panels.free_space()
	zoom = ZOOMS[0]
	for one in ZOOMS:
		if level.size.x * one <= room.x + 40 and level.size.y * one <= room.y + 40:
			zoom = one
	look_at(Vector2(level.size) / 2.0)


# On top of the level

func _draw_overlay() -> void:
	var thin := 1.0 / zoom
	if solids_shown or tool == tools[-1]:
		_overlay.draw_texture_rect(_solids(), Rect2(Vector2.ZERO, LevelSolids.size_in_cells(level) * LevelSolids.CELL), false, Color(1, 0.25, 0.25))
	if grid_shown:
		for x in range(0, level.size.x + 1, GRID):
			_overlay.draw_line(Vector2(x, 0), Vector2(x, level.size.y), Color(1, 1, 1, 0.09), thin)
		for y in range(0, level.size.y + 1, GRID):
			_overlay.draw_line(Vector2(0, y), Vector2(level.size.x, y), Color(1, 1, 1, 0.09), thin)
	_overlay.draw_rect(Rect2(Vector2.ZERO, level.size), Color(1, 1, 1, 0.25), false, thin)
	if markers_shown:
		for object in level.objects:
			if LevelKinds.layer_of(object) not in view.hidden_layers:
				_draw_marker(object)
	for object in selected():
		_overlay.draw_rect(Rect2(LevelArt.bounds(object, level)).grow(thin), Color(1.0, 0.8, 0.2), false, 1.5 * thin)
	if over_canvas or pressed != 0:
		tool.draw(_overlay)


func _draw_marker(object: Dictionary) -> void:
	var thin := 1.0 / zoom
	var at := Vector2(object.x, object.y)
	match object.kind:
		"spawn", "arrival":
			var tint := Color(0.5, 1.0, 0.5, 0.85) if object.kind == "spawn" else Color(0.5, 0.8, 1.0, 0.85)
			_overlay.draw_texture_rect_region(CHARACTER, Rect2(at - Vector2(12, 30), Vector2(24, 32)), Rect2(0, 0, 24, 32), tint)
			_write_at(at + Vector2(0, 4), "Start" if object.kind == "spawn" else object.name, tint)
		"door", "passage", "exit":
			var open := LevelSolids.leads_somewhere(level, object)
			var colour := Color(0.4, 0.85, 1.0) if open else Color(0.75, 0.75, 0.75)
			var area := Rect2(LevelSolids.leaving_area(object))
			_overlay.draw_rect(area, Color(colour, 0.25))
			_overlay.draw_rect(area, colour, false, thin)
			_write_at(area.get_center(), object.to if open else "closed", colour)
		"block":
			var area := Rect2(object.x, object.y, object.w, object.h)
			_overlay.draw_rect(area, Color(1, 0.3, 0.3, 0.2))
			_overlay.draw_rect(area, Color(1, 0.4, 0.4), false, thin)


func _write_at(at: Vector2, text: String, colour: Color) -> void:
	const SIZE := 13
	var font := panels.font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
	_overlay.draw_set_transform(at, 0.0, Vector2.ONE / zoom)
	_overlay.draw_string_outline(font, Vector2(-width / 2.0, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 5, Color(0, 0, 0, 0.8))
	_overlay.draw_string(font, Vector2(-width / 2.0, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, colour)
	_overlay.draw_set_transform(Vector2.ZERO)


## What is about to be placed.
func draw_ghost(on: CanvasItem, object: Dictionary) -> void:
	const FAINT := Color(1, 1, 1, 0.7)
	var at := Vector2(object.x, object.y)
	for part in LevelArt.parts(object, level):
		on.draw_texture_rect_region(LevelArt.atlas, Rect2(at + Vector2(part.at), part.from.size), part.from, FAINT * part.tint)
	if object.kind == "prop":
		var prop := LevelArt.prop(object.scene)
		if prop.picture != null:
			on.draw_texture(prop.picture, at + Vector2(prop.bounds.position), FAINT)
	elif object.kind == "passage":
		on.draw_rect(LevelArt.bounds(object, level), Color(0.4, 0.85, 1.0, 0.3))
	_draw_marker(object)


func _solids() -> Texture2D:
	if _solids_revision == _revision or (pressed != 0 and _solids_picture != null):
		return _solids_picture
	_solids_revision = _revision
	var cells := LevelSolids.cells(level)
	var across := LevelSolids.size_in_cells(level)
	var pixels := PackedByteArray()
	pixels.resize(cells.size() * 2)
	for i in cells.size():
		if cells[i] == 1:
			pixels[i * 2] = 255
			pixels[i * 2 + 1] = 80
	var picture := Image.create_from_data(across.x, across.y, false, Image.FORMAT_LA8, pixels)
	picture.convert(Image.FORMAT_RGBA8)
	_solids_picture = ImageTexture.create_from_image(picture)
	return _solids_picture
