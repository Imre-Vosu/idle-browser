extends CanvasLayer
## The window around the level: files on top, tools on the left, and on the right
## the settings of the tool, of what is picked and of the level.

const Form := preload("form.gd")
const Editor := preload("level_editor.gd")

const LEFT := 132
const RIGHT := 350
const TOP := 44
const BOTTOM := 30

var editor: Editor
var font := SystemFont.new()

var _levels := OptionButton.new()
var _save: Button
var _undo: Button
var _redo: Button
var _options := {}
var _tool_buttons: Array[Button] = []
var _tool_box := VBoxContainer.new()
var _picked_box := VBoxContainer.new()
var _level_box := VBoxContainer.new()
var _problem_box := VBoxContainer.new()
var _status := Label.new()
var _place := Label.new()
var _root := Control.new()
var _dialog: AcceptDialog
var _writing := false # While a setting changes, its own row must stay.


func _ready() -> void:
	font.font_names = PackedStringArray(["Segoe UI", "Helvetica Neue", "Noto Sans", "sans-serif"])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 14
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_top()
	_build_left()
	_build_right()
	_build_bottom()
	editor.level_opened.connect(_on_level_opened)
	editor.selection_changed.connect(func() -> void:
		if not _writing:
			show_picked()
			_show_level())
	editor.history_changed.connect(_show_state)


func _process(_delta: float) -> void:
	_place.text = "%d, %d    zoom %s×    %d things" % [floori(editor.mouse.x), floori(editor.mouse.y), editor.zoom, editor.level.objects.size()]


## The part of the window that shows the level.
func free_space() -> Vector2:
	return _root.get_viewport_rect().size - Vector2(LEFT + RIGHT, TOP + BOTTOM)


## From the middle of that part to the middle of the window.
func off_centre() -> Vector2:
	return Vector2(RIGHT - LEFT, BOTTOM - TOP) / 2.0


func say(text: String) -> void:
	_status.text = text
	_status.modulate = Color(1.0, 0.9, 0.5)
	create_tween().tween_property(_status, "modulate", Color.WHITE, 1.5)


## Runs an action that would lose unsaved changes, after asking.
func when_saved(action: Callable) -> void:
	if not editor.unsaved:
		action.call()
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Not saved yet"
	dialog.dialog_text = "%s has changes that aren't saved." % editor.level.name
	dialog.ok_button_text = "Save"
	dialog.add_button("Don't save", true, "discard")
	dialog.confirmed.connect(func() -> void:
		editor.save()
		if not editor.unsaved:
			action.call())
	dialog.custom_action.connect(func(_name: String) -> void:
		dialog.hide()
		editor._forget_autosave()
		action.call())
	_open(dialog)


func ask(question: String, yes: String, action: Callable, otherwise := Callable()) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Level editor"
	dialog.dialog_text = question
	dialog.dialog_autowrap = true
	dialog.min_size = Vector2i(380, 0)
	dialog.ok_button_text = yes
	dialog.confirmed.connect(action)
	if otherwise.is_valid():
		dialog.canceled.connect(otherwise)
	_open(dialog)


## Asks for a name that can be used for a file.
func ask_name(question: String, yes: String, taken: PackedStringArray, action: Callable, extra: Control = null) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = question
	dialog.ok_button_text = yes
	var box := VBoxContainer.new()
	var input := LineEdit.new()
	input.custom_minimum_size.x = 320
	input.placeholder_text = "lower_case_name"
	var note := Label.new()
	box.add_child(input)
	box.add_child(note)
	if extra != null:
		box.add_child(extra)
	dialog.add_child(box)
	dialog.register_text_enter(input)
	dialog.get_ok_button().disabled = true
	input.text_changed.connect(func(text: String) -> void:
		var wrong := "" if text == text.to_lower().validate_filename() and text.is_valid_ascii_identifier() else "Only small letters, numbers and _"
		if text in taken:
			wrong = "There is one with this name already"
		note.text = wrong
		dialog.get_ok_button().disabled = wrong != "" or text == "")
	dialog.confirmed.connect(func() -> void: action.call(input.text))
	_open(dialog)
	input.grab_focus()


func _open(dialog: AcceptDialog) -> void:
	if is_instance_valid(_dialog):
		_dialog.queue_free()
		remove_child(_dialog)
	_dialog = dialog
	dialog.theme = _root.theme
	add_child(dialog)
	dialog.popup_centered()
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())


# Top

func _build_top() -> void:
	var bar := _panel(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = TOP
	var line := HBoxContainer.new()
	bar.add_child(line)
	_levels.focus_mode = Control.FOCUS_NONE
	_levels.custom_minimum_size.x = 170
	_levels.tooltip_text = "The level you are working on"
	_levels.item_selected.connect(func(index: int) -> void:
		var picked := _levels.get_item_text(index)
		_list_levels() # Stays on the open one until it really changes.
		when_saved(func() -> void: editor.open_level(picked)))
	line.add_child(_levels)
	line.add_child(_menu("Level ▾", [
		["New level...", _ask_for_new],
		["Save a copy as...", _ask_for_copy],
		["Change size...", _ask_for_size],
		["Delete this level...", func() -> void: editor.delete_level()],
	]))
	_save = Form.button("Save", editor.save, "Ctrl+S. Also updates what is solid in the game.")
	line.add_child(_save)
	line.add_child(VSeparator.new())
	_undo = Form.button("Undo", editor.undo, "Ctrl+Z")
	_redo = Form.button("Redo", editor.redo, "Ctrl+Y or Ctrl+Shift+Z")
	line.add_child(_undo)
	line.add_child(_redo)
	line.add_child(VSeparator.new())
	for option: Array in [
		["grid", "Grid", "G. Lines every 16 pixels"], ["snap", "Snap", "N. Things you place or move stay on a grid of 8 pixels"],
		["solids", "Solid", "C. Shows in red where nobody can walk"], ["markers", "Markers", "Doorways, arrivals, the start point and invisible walls"],
		["shadows", "Shadows", "The shadows of the walls"],
	]:
		var name: String = option[0]
		var box := Form.button(option[1], func() -> void: set_option(name, (_options[name] as Button).button_pressed), option[2])
		box.toggle_mode = true
		box.button_pressed = name in ["markers", "shadows"]
		_options[name] = box
		line.add_child(box)
	line.add_child(VSeparator.new())
	line.add_child(Form.button("Show all", editor.fit_view, "F. The whole level in the window"))


func set_option(name: String, on: bool) -> void:
	(_options[name] as Button).set_pressed_no_signal(on)
	match name:
		"grid": editor.grid_shown = on
		"snap": editor.snap = on
		"solids": editor.solids_shown = on
		"markers": editor.markers_shown = on
		"shadows":
			editor.view.shadows_shown = on
			editor.view.refresh()


func _menu(text: String, entries: Array) -> MenuButton:
	var menu := MenuButton.new()
	menu.text = text
	menu.flat = false
	menu.focus_mode = Control.FOCUS_NONE
	for entry: Array in entries:
		menu.get_popup().add_item(entry[0])
	menu.get_popup().index_pressed.connect(func(index: int) -> void: (entries[index][1] as Callable).call())
	return menu


func _ask_for_new() -> void:
	var with_room := CheckBox.new()
	with_room.text = "Start with a round cave room"
	with_room.button_pressed = true
	ask_name("New level", "Create", _taken_names(), func(text: String) -> void:
		var round_room := with_room.button_pressed
		when_saved(func() -> void:
			editor.show_level(editor.new_level(text, round_room))
			editor.save()
			_on_level_opened())
	, with_room)


func _ask_for_copy() -> void:
	ask_name("Save a copy as", "Save", _taken_names(), func(text: String) -> void:
		var copied := Level.from_text(text, editor.level.to_text())
		when_saved(func() -> void:
			editor.show_level(copied)
			editor.save()
			_on_level_opened()))


## Maps that are still scenes count too: a level would take their place.
func _taken_names() -> PackedStringArray:
	var result := Level.names()
	for file in DirAccess.get_files_at(LevelSolids.MAPS):
		result.append(file.get_basename())
	return result


func _ask_for_size() -> void:
	var level := editor.level
	var added := {"left": 0, "top": 0, "right": 0, "bottom": 0}
	var dialog := ConfirmationDialog.new()
	dialog.title = "Change size"
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 340
	var note := Label.new()
	var tell := func() -> void: note.text = "%d × %d becomes %d × %d" % [level.size.x, level.size.y, level.size.x + added.left + added.right, level.size.y + added.top + added.bottom]
	var rows := VBoxContainer.new()
	var show_rows := func() -> void:
		for old in rows.get_children():
			old.queue_free()
		var fields := []
		for side: String in added:
			fields.append({"name": side, "label": "Add " + side, "type": "int", "min": -2000, "max": 2000, "usual": 0, "tip": "Below 0 cuts some off."})
		Form.fill(rows, fields, func(side: String) -> int: return added[side], func(side: String, to: int) -> void:
			added[side] = to
			tell.call())
		tell.call()
	show_rows.call()
	box.add_child(rows)
	box.add_child(note)
	box.add_child(Form.button("Fit around the ground", func() -> void:
		var ground := _ground_area(level)
		if ground.has_area(): # Room for the walls, and not too much darkness.
			added.merge({"left": 60 - ground.position.x, "top": 100 - ground.position.y,
				"right": 60 - (level.size.x - ground.end.x), "bottom": 60 - (level.size.y - ground.end.y)}, true)
			show_rows.call()))
	dialog.add_child(box)
	dialog.confirmed.connect(func() -> void:
		var to := Vector2i(level.size.x + added.left + added.right, level.size.y + added.top + added.bottom)
		to = to.clamp(Vector2i(160, 160), Vector2i(4096, 4096)) / 8 * 8 # The pathfinder uses cells of 8.
		editor.change("size", func() -> void: level.resize(to, Vector2i(added.left, added.top)), true)
		editor.fit_view()
		show_picked()
		_show_level())
	_open(dialog)


static func _ground_area(level: Level) -> Rect2i:
	var result := Rect2i()
	for y in level.size.y:
		var row := level.ground.slice(y * level.size.x, (y + 1) * level.size.x)
		if row.count(0) == row.size():
			continue
		var from := 0
		while row[from] == 0:
			from += 1
		var to := row.size()
		while row[to - 1] == 0:
			to -= 1
		var line := Rect2i(from, y, to - from, 1)
		result = result.merge(line) if result.has_area() else line
	return result


# Left

func _build_left() -> void:
	var bar := _panel(Control.PRESET_LEFT_WIDE)
	bar.offset_top = TOP
	bar.offset_bottom = -BOTTOM
	bar.offset_right = LEFT
	var column := VBoxContainer.new()
	bar.add_child(column)
	var group := ButtonGroup.new()
	for i in editor.tools.size():
		var tool := editor.tools[i]
		var button := Form.button("%d  %s" % [i + 1, tool.title], func() -> void: editor.pick_tool(tool), tool.hint)
		button.toggle_mode = true
		button.button_group = group
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.add_theme_font_size_override("font_size", 13)
		button.custom_minimum_size.y = 32
		_tool_buttons.append(button)
		column.add_child(button)


# Right

func _build_right() -> void:
	var bar := _panel(Control.PRESET_RIGHT_WIDE)
	bar.offset_top = TOP
	bar.offset_bottom = -BOTTOM
	bar.offset_left = -RIGHT
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bar.add_child(scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_right", 10)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	for box: VBoxContainer in [_problem_box, _tool_box, _picked_box, _level_box]:
		column.add_child(box)


func show_tool() -> void:
	_empty(_tool_box)
	var tool := editor.tool
	for i in _tool_buttons.size():
		_tool_buttons[i].set_pressed_no_signal(editor.tools[i] == tool)
	_heading(_tool_box, tool.title)
	_note(_tool_box, tool.hint)
	var kind: String = tool.get("kind") if tool.get("kind") != null else ""
	Form.fill(_tool_box, tool.fields, func(name: String) -> Variant: return tool.values[name], tool.set_value, kind)
	tool.add_buttons(_tool_box)


func show_picked() -> void:
	_empty(_picked_box)
	var picked := editor.selected()
	if picked.is_empty():
		return
	var kinds := {}
	for object in picked:
		kinds[object.kind] = true
	var one_kind: bool = kinds.size() == 1
	var kind: String = picked[0].kind
	_heading(_picked_box, LevelKinds.ALL[kind].label if picked.size() == 1 else "%d picked" % picked.size())
	var fields := []
	if picked.size() == 1:
		fields.append({"name": "x", "label": "Left to right", "type": "int", "min": -200, "max": 4096})
		fields.append({"name": "y", "label": "Back to front", "type": "int", "min": -200, "max": 4096})
	if one_kind:
		fields.append_array(LevelKinds.ALL[kind].fields)
	if picked.size() > 1 and one_kind:
		_note(_picked_box, "Changing something here changes all of them.")
	Form.fill(_picked_box, fields, func(name: String) -> Variant: return picked[0][name], func(name: String, to: Variant) -> void:
		_writing = true
		editor.change_selected("panel " + name, func(object: Dictionary) -> void:
			object[name] = to
			if name == "to":
				object.arrive = "")
		_writing = false
		if name == "to":
			show_picked()
	, kind)
	if picked.size() > 1 and one_kind and kind == "pillar":
		_add_slope(picked)

	var actions := HFlowContainer.new()
	actions.add_child(Form.button("Duplicate", editor.duplicate_selected, "Ctrl+D"))
	actions.add_child(Form.button("Copy", editor.copy, "Ctrl+C. Ctrl+V pastes, also in another level"))
	actions.add_child(Form.button("Delete", editor.delete_selected, "Delete"))
	actions.add_child(Form.button("Save as stamp...", func() -> void: ask_name("Save as stamp", "Save", editor.stamp_names(), func(text: String) -> void:
		editor.save_stamp(text)
		_show_level()), "Keeps this to use again, in any level"))
	if kinds.has("pillar"):
		actions.add_child(Form.button("New looks", func() -> void: editor.change_selected("looks", func(object: Dictionary) -> void:
			if object.kind == "pillar":
				object.look = randi_range(0, 11)), "Other pillars in the same places"))
	_picked_box.add_child(actions)


## Lets a wall rise from one end to the other.
func _add_slope(picked: Array[Dictionary]) -> void:
	var by_place := picked.duplicate()
	by_place.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.x < b.x)
	var ends := {"left": by_place[0].h, "right": by_place[-1].h}
	var fields := [
		{"name": "left", "label": "Slope from left", "type": "int", "min": 10, "max": 120},
		{"name": "right", "label": "Slope to right", "type": "int", "min": 10, "max": 120},
	]
	Form.fill(_picked_box, fields, func(name: String) -> int: return ends[name], func(name: String, to: int) -> void:
		ends[name] = to
		_writing = true
		editor.change_selected("panel slope", func(object: Dictionary) -> void:
			var along := inverse_lerp(by_place[0].x, maxi(by_place[-1].x, by_place[0].x + 1), object.x)
			object.h = roundi(lerpf(ends.left, ends.right, along)))
		_writing = false)


func _show_level() -> void:
	_empty(_level_box)
	_heading(_level_box, "Layers")
	for layer in LevelKinds.LAYERS:
		var line := HBoxContainer.new()
		var name := Label.new()
		name.text = layer
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name)
		line.add_child(_switch("Show", layer not in editor.view.hidden_layers, func(on: bool) -> void:
			_keep(editor.view.hidden_layers, layer, not on)
			editor.view.refresh()))
		line.add_child(_switch("Lock", layer in editor.locked_layers, func(on: bool) -> void: _keep(editor.locked_layers, layer, on)))
		_level_box.add_child(line)

	_heading(_level_box, "Level")
	var size := Label.new()
	size.text = "%d × %d pixels" % [editor.level.size.x, editor.level.size.y]
	_level_box.add_child(Form.row("Size", size))
	var colour := ColorPickerButton.new()
	colour.color = editor.level.background
	colour.edit_alpha = false
	colour.custom_minimum_size.y = 28
	colour.color_changed.connect(func(to: Color) -> void:
		editor.change("panel background", func() -> void: editor.level.background = to)
		editor.view.show_level(editor.level))
	_level_box.add_child(Form.row("Darkness", colour, "The colour around the ground"))

	var stamps := editor.stamp_names()
	_heading(_level_box, "Stamps")
	if stamps.is_empty():
		_note(_level_box, "Pick some things and use \"Save as stamp\" to keep them for other places and levels.")
	var flow := HFlowContainer.new()
	for stamp in stamps:
		flow.add_child(Form.button(stamp, editor.paste_stamp.bind(stamp), "Puts it in the middle of the window"))
	_level_box.add_child(flow)


func show_problems() -> void:
	_empty(_problem_box)
	if editor.problems.is_empty():
		return
	_heading(_problem_box, "To put right")
	for problem in editor.problems:
		var grave := problem.begins_with("!")
		_note(_problem_box, problem.trim_prefix("!"), Color(1.0, 0.5, 0.45) if grave else Color(1.0, 0.85, 0.5))
	_problem_box.add_child(Form.button("Check again", editor.check))


# Bottom

func _build_bottom() -> void:
	var bar := _panel(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -BOTTOM
	var line := HBoxContainer.new()
	bar.add_child(line)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.text = "Mouse wheel zooms, middle button or Space moves the view"
	line.add_child(_status)
	line.add_child(_place)


# Parts

func _on_level_opened() -> void:
	_list_levels()
	_show_level()
	_show_state()


func _list_levels() -> void:
	_levels.clear()
	var names := Level.names()
	if editor.level.name not in names:
		names.append(editor.level.name)
	for name in names:
		_levels.add_item(name)
	_levels.select(names.find(editor.level.name))


func _show_state() -> void:
	_undo.disabled = not editor.history.can_undo()
	_redo.disabled = not editor.history.can_redo()
	_save.text = "Save *" if editor.unsaved else "Save"
	get_window().title = "%s%s - Level Editor" % ["* " if editor.unsaved else "", editor.level.name]


func _panel(preset: Control.LayoutPreset) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(preset)
	var look := StyleBoxFlat.new()
	look.bg_color = Color("26232b")
	look.border_color = Color("3a3542")
	look.set_border_width_all(1)
	look.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", look)
	_root.add_child(panel)
	return panel


static func _switch(text: String, on: bool, changed: Callable) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.button_pressed = on
	box.focus_mode = Control.FOCUS_NONE
	box.toggled.connect(changed)
	return box


static func _keep(list: Array[String], entry: String, inside: bool) -> void:
	list.erase(entry)
	if inside:
		list.append(entry)


static func _empty(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


static func _heading(box: Container, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
	box.add_child(label)


static func _note(box: Container, text: String, colour := Color(1, 1, 1, 0.65)) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", colour)
	box.add_child(label)
