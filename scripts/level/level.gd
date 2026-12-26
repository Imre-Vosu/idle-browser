@tool
class_name Level
extends RefCounted
## A place made in the level editor: its ground, and everything that stands on it.
##
## Read from and written to levels/<name>.json. [LevelView] shows one, and
## [LevelSolids] works out where you can walk. See docs/Tech/Level Editor.md.

const FOLDER := "res://levels/"
## Raise this when the file changes in a way older code can't read, and convert
## older files in [method from_text].
const FORMAT := 1
const DARKNESS := Color("15101a")

var name := ""
var size := Vector2i(752, 560)
## The colour around the ground.
var background := DARKNESS
## A byte for every pixel, row by row: 0 is no ground, the others are places in
## [member LevelArt.surfaces], counted from 1.
var ground := PackedByteArray()
## Everything else. What they can hold is in [LevelKinds]. In memory each has all
## its fields and an "id", in the file only what differs from the usual.
var objects: Array[Dictionary] = []

var _next_id := 1


static func path_of(level_name: String) -> String:
	return FOLDER + level_name + ".json"


static func exists(level_name: String) -> bool:
	return FileAccess.file_exists(path_of(level_name))


static func names() -> PackedStringArray:
	var result := PackedStringArray()
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".json"):
			result.append(file.get_basename())
	result.sort()
	return result


static func create(level_name: String, level_size: Vector2i) -> Level:
	var level := Level.new()
	level.name = level_name
	level.size = level_size
	level.ground.resize(level_size.x * level_size.y)
	return level


static func open(level_name: String) -> Level:
	return from_text(level_name, FileAccess.get_file_as_string(path_of(level_name)))


## Null if the text isn't a level.
static func from_text(level_name: String, text: String) -> Level:
	var data: Variant = JSON.parse_string(text)
	if data is not Dictionary or not data.has("format"):
		push_error("%s is not a level" % level_name)
		return null
	if int(data.format) > FORMAT:
		push_error("%s was made with a newer version of the level editor" % level_name)
		return null
	var level := create(level_name, Vector2i(int(data.size[0]), int(data.size[1])))
	level.background = Color(str(data.background))
	# Surfaces are written by name, so that new ones never change old levels.
	var known: Array = data.surfaces.map(func(surface: String) -> int: return LevelArt.surface_number(surface))
	var y := 0
	for row: Array in data.ground:
		for i in range(1, row.size(), 3): # After how many rows look like this one.
			for line in int(row[0]):
				level.fill_row(y + line, int(row[i]), int(row[i + 1]), known[int(row[i + 2])])
		y += int(row[0])
	for object: Dictionary in data.objects:
		if LevelKinds.ALL.has(object.kind):
			level.add(object)
		else:
			push_warning("%s holds something unknown: %s" % [level_name, object.kind])
	return level


func to_text() -> String:
	var used: Array[int] = []
	var rows := PackedStringArray()
	var last := PackedInt32Array()
	var same := 0
	for y in size.y + 1:
		var runs := _runs(y, used) if y < size.y else PackedInt32Array()
		if y > 0 and (y == size.y or runs != last):
			rows.append("\t\t" + JSON.stringify([same] + Array(last)))
			same = 0
		last = runs
		same += 1
	var things := PackedStringArray()
	for object in objects:
		things.append("\t\t" + JSON.stringify(LevelKinds.shortened(object), "", false))
	return "{\n%s\n}\n" % ",\n".join([
		'\t"format": %d' % FORMAT,
		'\t"size": [%d,%d]' % [size.x, size.y],
		'\t"background": "%s"' % background.to_html(false),
		'\t"surfaces": %s' % JSON.stringify(used.map(func(number: int) -> String: return LevelArt.surfaces[number - 1])),
		'\t"ground": [\n%s\n\t]' % ",\n".join(rows),
		'\t"objects": [\n%s\n\t]' % ",\n".join(things) if things.size() > 0 else '\t"objects": []',
	])


func save() -> Error:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var file := FileAccess.open(path_of(name), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_text())
	file.close()
	return OK


## Adds a copy, with everything it leaves out filled in.
func add(object: Dictionary) -> Dictionary:
	var whole := LevelKinds.completed(object)
	whole.id = _next_id
	_next_id += 1
	objects.append(whole)
	return whole


func of_kind(kind: String) -> Array[Dictionary]:
	return objects.filter(func(object: Dictionary) -> bool: return object.kind == kind)


func spawn() -> Vector2:
	for object in objects:
		if object.kind == "spawn":
			return Vector2(object.x, object.y)
	return Vector2(size) / 2.0


## The surface at a pixel, or 0 where there is no ground.
func surface_at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= size.x or y >= size.y:
		return 0
	return ground[y * size.x + x]


func fill_row(y: int, from: int, to: int, surface: int) -> void:
	if y < 0 or y >= size.y:
		return
	for i in range(y * size.x + maxi(from, 0), y * size.x + mini(to, size.x)):
		ground[i] = surface


## Gives the level another size, and moves everything in it.
func resize(to: Vector2i, moved: Vector2i) -> void:
	var old := ground
	var old_size := size
	size = to
	ground = PackedByteArray()
	var left := maxi(moved.x, 0)
	var from := maxi(-moved.x, 0)
	var width := maxi(mini(old_size.x - from, to.x - left), 0)
	var before := PackedByteArray()
	before.resize(left)
	var after := PackedByteArray()
	after.resize(to.x - left - width)
	var empty := PackedByteArray()
	empty.resize(to.x)
	for y in to.y:
		var row := y - moved.y
		if row < 0 or row >= old_size.y or width == 0:
			ground.append_array(empty)
		else:
			ground.append_array(before)
			ground.append_array(old.slice(row * old_size.x + from, row * old_size.x + from + width))
			ground.append_array(after)
	for object in objects:
		object.x += moved.x
		object.y += moved.y


## A row of ground as left end, right end and place in [param used], over and over.
func _runs(y: int, used: Array[int]) -> PackedInt32Array:
	var result := PackedInt32Array()
	var row := ground.slice(y * size.x, (y + 1) * size.x)
	var x := 0
	while x < size.x:
		var surface := row[x]
		var from := x
		while x < size.x and row[x] == surface:
			x += 1
		if surface > 0:
			if surface not in used:
				used.append(surface)
			result.append_array([from, x, used.find(surface)])
	return result
