class_name LevelArt
## What everything in a [Level] looks like.
##
## All pictures are put together into one, because hundreds of things that share a
## texture are as quick to draw as a few.

## Layout of pillars.png, as drawn by tools/draw_cave.py.
const CELL := 32
const WIDTHS: Array[int] = [18, 22, 15, 25, 19, 16, 23, 20, 14, 26, 17, 21]
const TOP := 30
const BODY := 120
const FRONT := 52
const MOSSY := 52
## Rows of a pillar that runs into the dark that hold its top.
const CAP := 14
## And of the other pictures.
const VINES: Array[int] = [14, 22, 30, 38, 47, 55, 26, 34]
const VINE := Vector2i(11, 56)
const PLANT := Vector2i(22, 56)
const STONE := Vector2i(18, 14)
const MOSS := Vector2i(40, 24)
const SLAB := Vector2i(48, 18)
## Widths of the slabs. There are two of each.
const SLAB_WIDTHS: Array[int] = [44, 40, 36, 33, 30, 27, 24, 21, 18, 15]

## How much of a pillar that runs into the dark is below the edge of the ground.
const SUNK := 7
## A pillar's faces have to reach this far down before they may fade.
const LEAST_FACE := 35

const DOOR := Vector2i(92, 72)
const DOOR_WIDTH := 40
const DOOR_DEPTH := 16
const PASSAGE_LENGTH := 46
## The last part of a passage, where someone leaves.
const LEAVE_DEPTH := 16
## Doorways start this far inside the room, to meet an uneven edge.
const OVERLAP := 14

const PROPS := "res://scenes/props/"
const SURFACES := "res://assets/surfaces/"
const SURFACE := 256
## Later ones lie on top of earlier ones where they meet. Any other picture of
## 256x256 pixels in assets/surfaces is added after these.
const _FIRST_SURFACES: Array[String] = ["dirt", "mud", "gravel", "sand", "stone", "moss", "grass", "dry_grass"]
const _PICTURES := {
	"pillars": preload("res://assets/cave/pillars.png"),
	"plants": preload("res://assets/cave/plants.png"),
	"rubble": preload("res://assets/cave/rubble.png"),
	"patches": preload("res://assets/cave/patches.png"),
	"slabs": preload("res://assets/cave/slabs.png"),
	"door_rocks": preload("res://assets/cave/door_rocks.png"),
	"door_inside": preload("res://assets/cave/door_inside.png"),
}
## Ground that is piled up against a wall lies in its shadow.
const _SHADED := Color(0.76, 0.74, 0.82)

# These have to come before what fills them.
static var _corners: Dictionary[String, Vector2i] = {}
static var _darkness := {}
static var _props := {}

static var surfaces: PackedStringArray = _find_surfaces()
## All surfaces on top of each other, for the ground's shader.
static var surface_tiles: Texture2DArray = _stack_surfaces()
static var atlas: Texture2D = _put_together()


## A piece of a picture, and where it goes from the foot of what it belongs to.
class Part:
	var from: Rect2i
	var at: Vector2i
	var tint := Color.WHITE

	func _init(picture: String, region: Rect2i, corner: Vector2i) -> void:
		from = Rect2i(LevelArt._corners[picture] + region.position, region.size)
		at = corner


static func surface_number(surface: String) -> int:
	var place := surfaces.find(surface)
	if place < 0:
		push_warning("There is no surface called %s" % surface)
	return maxi(place, 0) + 1


static func prop_names() -> PackedStringArray:
	var result := PackedStringArray()
	for file in ResourceLoader.list_directory(PROPS):
		if file.ends_with(".tscn"):
			result.append(file.get_basename())
	return result


## What to draw for an object, from back to front. Props are scenes instead, and
## the areas and markers don't show in the game.
static func parts(object: Dictionary, level: Level) -> Array[Part]:
	match object.kind:
		"pillar":
			return _pillar(object, level)
		"stone":
			return _standing("rubble", STONE, object.look)
		"plant":
			return [Part.new("plants", Rect2i(VINES.size() * VINE.x + object.look * PLANT.x, 0, PLANT.x, PLANT.y), Vector2i(-PLANT.x / 2, -PLANT.y))]
		"moss":
			return [Part.new("patches", Rect2i(object.look * MOSS.x, 0, MOSS.x, MOSS.y), -MOSS / 2)]
		"slab":
			return [Part.new("slabs", Rect2i(object.look * SLAB.x, 0, SLAB.x, SLAB.y), Vector2i(-SLAB.x / 2, 0))]
		"door":
			return [
				Part.new("door_inside", Rect2i(Vector2i.ZERO, DOOR), Vector2i(-DOOR.x / 2, -DOOR.y)),
				Part.new("door_rocks", Rect2i(Vector2i.ZERO, DOOR), Vector2i(-DOOR.x / 2, 1 - DOOR.y)),
			]
	return []


## Everything an object covers, in the level's coordinates.
static func bounds(object: Dictionary, level: Level) -> Rect2i:
	var at := Vector2i(object.x, object.y)
	match object.kind:
		"pillar":
			var width: int = WIDTHS[object.look]
			var below: int = maxi(LEAST_FACE, object.h) - object.h + 10 if object.dark else 0
			return Rect2i(at.x - width / 2, at.y - object.h, width, object.h + below)
		"plant":
			return Rect2i(at.x - 9, at.y - 13, 18, 13)
		"slab":
			var wide: int = SLAB_WIDTHS[object.look % SLAB_WIDTHS.size()]
			return Rect2i(at.x - wide / 2, at.y, wide, SLAB.y)
		"passage":
			return passage(object, -OVERLAP, PASSAGE_LENGTH)
		"exit", "block":
			return Rect2i(at, Vector2i(object.w, object.h))
		"arrival", "spawn":
			return Rect2i(at.x - 8, at.y - 28, 16, 30)
		"prop":
			return Rect2i(at + prop(object.scene).bounds.position, prop(object.scene).bounds.size)
	var result := Rect2i(at, Vector2i.ONE)
	for part in parts(object, level):
		var area := Rect2i(at + part.at, part.from.size)
		result = area if result.size == Vector2i.ONE else result.merge(area)
	return result


## The strip of a passage between two distances from the edge of the ground.
static func passage(object: Dictionary, from: int, to: int) -> Rect2i:
	var half: int = object.w / 2
	match object.way:
		0:
			return Rect2i(object.x - half, object.y + from, object.w, to - from)
		1:
			return Rect2i(object.x - to, object.y - half, to - from, object.w)
	return Rect2i(object.x + from, object.y - half, to - from, object.w)


static func outward(way: int) -> Vector2i:
	return [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT][way]


## A passage gets darker until you can't see where it goes. The picture's middle
## goes [method darkness_place] from the passage.
static func darkness(object: Dictionary) -> Texture2D:
	const REACH := 72
	const SIDE := 74 # Covers the wall above a passage to the side.
	const SOFT := 26.0
	var key := Vector2i(object.way, object.w)
	if _darkness.has(key):
		return _darkness[key]
	var out := outward(object.way)
	var sideways := out.x != 0
	var half: int = object.w / 2 + SIDE
	var picture := Image.create_empty(REACH if sideways else half * 2, half * 2 if sideways else REACH, false, Image.FORMAT_LA8)
	for along in REACH:
		for across in half * 2:
			var beside := maxf(0.0, absf(across + 0.5 - half) - object.w / 2.0)
			var solid := SIDE - SOFT if sideways and across < half else SOFT
			var amount := smoothstep(0.0, 34.0, along) * (1.0 - smoothstep(solid, solid + SOFT, beside))
			var forward := along if out.x + out.y > 0 else REACH - 1 - along
			picture.set_pixel(forward if sideways else across, across if sideways else forward, Color(1, 1, 1, amount))
	_darkness[key] = ImageTexture.create_from_image(picture)
	return _darkness[key]


static func darkness_place(object: Dictionary) -> Vector2:
	return Vector2(object.x, object.y) + Vector2(outward(object.way)) * PASSAGE_LENGTH


## A prop's scene and picture, the area it covers and the rectangles that are solid, all
## from its foot.
static func prop(scene_name: String) -> Dictionary:
	if _props.has(scene_name):
		return _props[scene_name]
	var path := PROPS + scene_name + ".tscn"
	var result := {"scene": null, "picture": null, "bounds": Rect2i(-8, -16, 16, 16), "solids": []}
	if ResourceLoader.exists(path):
		result.scene = load(path)
		var node: Node = result.scene.instantiate()
		var picture := node.get_node_or_null("Sprite") as Sprite2D
		if picture != null:
			result.picture = picture.texture
			result.bounds = Rect2i(Rect2(picture.position + picture.get_rect().position, picture.get_rect().size))
		for shape: CollisionShape2D in node.find_children("*", "CollisionShape2D", true, false):
			if shape.shape is RectangleShape2D:
				var area: Vector2 = (shape.shape as RectangleShape2D).size
				result.solids.append(Rect2i(Rect2(shape.position - area / 2.0, area)))
		node.free()
	_props[scene_name] = result
	return result


static func _standing(picture: String, cell: Vector2i, look: int) -> Array[Part]:
	return [Part.new(picture, Rect2i(Vector2i(look * cell.x, 0), cell), Vector2i(-cell.x / 2, -cell.y))]


static func _pillar(object: Dictionary, level: Level) -> Array[Part]:
	var left: int = object.look * CELL
	var height: int = object.h
	var corner := Vector2i(-CELL / 2, -height)
	var result: Array[Part] = []
	var mossy := height - 2
	if object.dark: # Its faces run down until they are gone.
		var extra := maxi(0, height - LEAST_FACE) # What a short one can't reach.
		mossy = 28 + extra
		if extra > 0:
			result.append(Part.new("pillars", Rect2i(left, 0, CELL, TOP), corner))
			result.append(Part.new("pillars", Rect2i(left, TOP + 20, CELL, extra), corner + Vector2i(0, TOP)))
			result.append(Part.new("pillars", Rect2i(left, TOP + BODY + CAP, CELL, FRONT - CAP), corner + Vector2i(0, extra + CAP)))
		else:
			result.append(Part.new("pillars", Rect2i(left, TOP + BODY, CELL, FRONT), corner))
	else:
		var upper := mini(TOP, height - 8)
		result.append(Part.new("pillars", Rect2i(left, 0, CELL, upper), corner))
		result.append(Part.new("pillars", Rect2i(left, TOP + BODY - height + upper, CELL, height - upper), corner + Vector2i(0, upper)))
	if object.moss > 0:
		var row: int = TOP + BODY + FRONT + (MOSSY if object.moss == 2 else 0)
		result.append(Part.new("pillars", Rect2i(left, row, CELL, mini(MOSSY, mossy)), corner))
	if object.climb and not object.dark:
		result.append(Part.new("pillars", Rect2i(left, TOP + BODY + FRONT + MOSSY * 2, CELL, TOP), Vector2i(-CELL / 2, -TOP)))
	if object.vine > 0:
		result.append(Part.new("plants", Rect2i(Vector2i((object.vine - 1) * VINE.x, 0), VINE), corner + Vector2i(CELL / 2 + object.vine_x, 9)))
	if not object.dark and object.depth == 0:
		_bury(result, object, level)
	return result


## The ground has piled up against the foot, more in some places than in others.
static func _bury(result: Array[Part], object: Dictionary, level: Level) -> void:
	var surface := level.surface_at(object.x, object.y + 10)
	if surface == 0:
		return
	var random := RandomNumberGenerator.new()
	random.seed = object.look * 1000 + object.h
	var high := random.randi_range(0, 3)
	var half: int = WIDTHS[object.look] / 2
	for x in range(-half, half, 2):
		high = clampi(high + random.randi_range(-1, 1), 0, 4)
		if high > 0:
			var from := Vector2i(posmod(object.x + x, SURFACE - 2), posmod(object.y, SURFACE - 4))
			var part := Part.new("surface %d" % surface, Rect2i(from, Vector2i(2, high)), Vector2i(x, -high))
			part.tint = _SHADED
			result.append(part)


static func _find_surfaces() -> PackedStringArray:
	var result := PackedStringArray(_FIRST_SURFACES)
	for file in ResourceLoader.list_directory(SURFACES):
		if file.ends_with(".png") and file.get_basename() not in result:
			result.append(file.get_basename())
	return result


static func _surface_picture(surface: String) -> Image:
	var picture := (load(SURFACES + surface + ".png") as Texture2D).get_image()
	picture.convert(Image.FORMAT_RGBA8)
	return picture


static func _stack_surfaces() -> Texture2DArray:
	var pictures: Array[Image] = []
	for surface in surfaces:
		pictures.append(_surface_picture(surface))
	var result := Texture2DArray.new()
	result.create_from_images(pictures)
	return result


static func _put_together() -> Texture2D:
	const ACROSS := 1024
	var pictures := {}
	for picture: String in _PICTURES:
		pictures[picture] = (_PICTURES[picture] as Texture2D).get_image()
	for i in surfaces.size():
		pictures["surface %d" % (i + 1)] = _surface_picture(surfaces[i])
	_corners = {}
	var at := Vector2i.ZERO
	var row := 0
	for picture: String in pictures:
		var area: Vector2i = pictures[picture].get_size()
		if at.x + area.x > ACROSS:
			at = Vector2i(0, at.y + row)
			row = 0
		_corners[picture] = at
		at.x += area.x + 1
		row = maxi(row, area.y + 1)
	var sheet := Image.create_empty(ACROSS, at.y + row, false, Image.FORMAT_RGBA8)
	for picture: String in pictures:
		pictures[picture].convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(pictures[picture], Rect2i(Vector2i.ZERO, pictures[picture].get_size()), _corners[picture])
	return ImageTexture.create_from_image(sheet)
