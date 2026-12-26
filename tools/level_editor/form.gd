extends RefCounted
## Builds the rows with which things are set, from a list of fields. See
## [LevelKinds] for the types; the tools use the same ones, and "surface".

const LABEL_WIDTH := 104


## [param read] gets the name of a field and returns its value. [param write] gets
## the name and the new value.
static func fill(into: Container, fields: Array, read: Callable, write: Callable, kind := "") -> void:
	for field: Dictionary in fields:
		var value: Variant = read.call(field.name)
		var input: Control
		var changed := func(to: Variant) -> void: write.call(field.name, to)
		match field.type:
			"int":
				input = _number(field, value, changed)
			"bool":
				input = CheckBox.new()
				input.button_pressed = value
				input.toggled.connect(changed)
			"text":
				input = LineEdit.new()
				input.text = value
				input.text_submitted.connect(func(text: String) -> void:
					changed.call(text)
					input.release_focus())
				input.focus_exited.connect(func() -> void:
					if input.text != str(read.call(field.name)):
						changed.call(input.text))
			"choice":
				input = _choice(field.options, value, changed)
			"look":
				input = _looks(kind, field, value, changed)
			"surface":
				input = _surfaces(value, changed)
			"prop":
				input = _named(LevelArt.prop_names(), value, changed)
			"map":
				var maps := PackedStringArray([""])
				for file in DirAccess.get_files_at(LevelSolids.MAPS):
					if file.ends_with(".json"):
						maps.append(file.get_basename())
				input = _named(maps, value, changed)
			"arrival":
				input = _named(PackedStringArray([""]) + LevelSolids.arrivals_in(read.call("to")), value, changed)
		input.tooltip_text = field.get("tip", "")
		into.add_child(row(field.label, input, field.get("tip", "")))


static func row(label: String, input: Control, tip := "") -> Control:
	var line := HBoxContainer.new()
	var text := Label.new()
	text.text = label
	text.custom_minimum_size.x = LABEL_WIDTH
	text.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	text.autowrap_mode = TextServer.AUTOWRAP_WORD
	text.tooltip_text = tip
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_child(text)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if input is not LineEdit and input is not SpinBox:
		input.focus_mode = Control.FOCUS_NONE
	line.add_child(input)
	return line


static func button(text: String, action: Callable, tip := "") -> Button:
	var result := Button.new()
	result.text = text
	result.tooltip_text = tip
	result.focus_mode = Control.FOCUS_NONE
	result.pressed.connect(action)
	return result


static func _number(field: Dictionary, value: int, changed: Callable) -> Control:
	var box := SpinBox.new()
	box.min_value = field.min
	box.max_value = field.max
	box.step = field.get("step", 1)
	box.value = value
	box.suffix = field.get("suffix", "")
	box.value_changed.connect(func(to: float) -> void: changed.call(int(to)))
	box.get_line_edit().text_submitted.connect(func(_text: String) -> void: box.get_line_edit().release_focus.call_deferred())
	if field.max - field.min > 500:
		return box
	var line := HBoxContainer.new()
	var slider := HSlider.new()
	slider.scrollable = false
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_FILL
	box.share(slider) # This way round, or the box takes over the empty slider.
	box.custom_minimum_size.x = 84
	line.add_child(slider)
	line.add_child(box)
	return line


static func _choice(options: Array, value: int, changed: Callable) -> OptionButton:
	var input := OptionButton.new()
	input.fit_to_longest_item = false
	for option: String in options:
		input.add_item(option)
	input.select(value)
	input.item_selected.connect(changed)
	return input


## A list of names, also when the current one isn't in it.
static func _named(names: PackedStringArray, value: String, changed: Callable) -> OptionButton:
	if value not in names:
		names.append(value)
	var shown := Array(names).map(func(name: String) -> String: return name if name != "" else "(nowhere)")
	return _choice(shown, names.find(value), func(index: int) -> void: changed.call(names[index]))


static func _looks(kind: String, field: Dictionary, value: int, changed: Callable) -> Control:
	var pictures: Array[Texture2D] = []
	var nowhere := Level.create("", Vector2i.ONE)
	for look in range(field.min, field.max + 1):
		var object := LevelKinds.completed({"kind": kind, "x": 0, "y": 0, "look": look, "h": 30})
		var part := LevelArt.parts(object, nowhere)[0]
		var picture := AtlasTexture.new()
		picture.atlas = LevelArt.atlas
		var area := Rect2i(part.from)
		if kind == "plant": # They only use the bottom of their cell.
			area = Rect2i(area.position + Vector2i(0, 36), Vector2i(area.size.x, 20))
		picture.region = area
		pictures.append(picture)
	return _pictures(pictures, [], value - field.min, func(index: int) -> void: changed.call(index + field.min))


static func _surfaces(value: int, changed: Callable) -> Control:
	var pictures: Array[Texture2D] = []
	var names := []
	for surface in LevelArt.surfaces:
		var picture := AtlasTexture.new()
		picture.atlas = load(LevelArt.SURFACES + surface + ".png")
		picture.region = Rect2(0, 0, 24, 24)
		pictures.append(picture)
		names.append(surface.capitalize())
	return _pictures(pictures, names, value - 1, func(index: int) -> void: changed.call(index + 1))


static func _pictures(pictures: Array[Texture2D], names: Array, value: int, changed: Callable) -> Control:
	var box := HFlowContainer.new()
	box.add_theme_constant_override("h_separation", 3)
	box.add_theme_constant_override("v_separation", 3)
	var group := ButtonGroup.new()
	for i in pictures.size():
		var choice := Button.new()
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = i == value
		choice.icon = pictures[i]
		choice.expand_icon = true
		choice.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		choice.custom_minimum_size = Vector2(36, 36)
		choice.focus_mode = Control.FOCUS_NONE
		choice.tooltip_text = names[i] if i < names.size() else ""
		choice.pressed.connect(func() -> void: changed.call(i))
		box.add_child(choice)
	return box
