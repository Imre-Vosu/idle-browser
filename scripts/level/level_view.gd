class_name LevelView
extends Node2D
## Draws a [Level], in the game and in the level editor.
##
## After changing the level, call [method refresh]: only what is different is drawn
## again. Like the maps that are scenes, it has a node "Things" for the players and
## a marker "Spawn".

const GROUND := preload("res://scripts/level/ground.gdshader")
const ON_GROUND := preload("res://scripts/level/on_ground.gdshader")

## Everything is lit from the top left, so that is where the shadows come from.
const _LIGHT := Vector2(0.55, 0.835)
const _SHADE := Color(0.13, 0.07, 0.13, 0.32)
const _HALF_SHADE := Color(0.13, 0.07, 0.13, 0.17)

var level: Level
## Layers of [LevelKinds] that aren't shown.
var hidden_layers: Array[String] = []
var shadows_shown := true

var _backdrop := Polygon2D.new()
var _ground := Flat.new()
var _marks := Flat.new()
var _shadows := Flat.new()
var _things := Node2D.new()
var _spawn := Marker2D.new()
var _nodes: Dictionary[int, Array] = {} # By the id of the object.
var _looks: Dictionary[int, int] = {}
var _marks_look := 0
var _shadows_look := 0
var _ground_texture: ImageTexture


## Draws parts of a picture onto one node.
class Flat extends Node2D:
	var parts: Array[LevelArt.Part] = []
	var picture: Texture2D

	func _draw() -> void:
		if picture != null:
			draw_texture(picture, Vector2.ZERO)
		for part in parts:
			draw_texture_rect_region(LevelArt.atlas, Rect2(part.at, part.from.size), part.from, part.tint)


static func create(from: Level) -> LevelView:
	var view := LevelView.new()
	view.show_level(from)
	return view


func _init() -> void:
	y_sort_enabled = true
	var below := Node2D.new()
	below.z_index = -10
	add_child(below)
	for node: Node2D in [_backdrop, _ground, _marks, _shadows]:
		below.add_child(node)
	_things.name = "Things"
	_things.y_sort_enabled = true
	add_child(_things)
	_spawn.name = "Spawn"
	add_child(_spawn)


func show_level(to: Level) -> void:
	level = to
	for id: int in _nodes.keys():
		_forget(id)
	_ground_texture = null
	refresh(true)


## [param ground_changed] is only needed when the ground itself is different.
func refresh(ground_changed := false) -> void:
	if ground_changed:
		_show_ground()
	_spawn.position = level.spawn()
	var marks: Array[Dictionary] = []
	var here := {}
	for object in level.objects:
		var layer := LevelKinds.layer_of(object)
		if layer in hidden_layers:
			continue
		if layer == "Ground marks":
			marks.append(object)
			continue
		here[object.id] = true
		var look := object.hash()
		if object.kind == "pillar": # Some of the ground is piled up against it.
			look = hash([look, level.surface_at(object.x, object.y + 10)])
		if _looks.get(object.id, 0) != look:
			_forget(object.id)
			_looks[object.id] = look
			_nodes[object.id] = _standing(object)
	for id: int in _nodes.keys():
		if not here.has(id):
			_forget(id)
	_show_marks(marks)
	_show_shadows()


func backdrop_colour(to: Color) -> void:
	_backdrop.color = to


func _show_ground() -> void:
	var picture := Image.create_from_data(level.size.x, level.size.y, false, Image.FORMAT_R8, level.ground)
	if _ground_texture != null and Vector2i(_ground_texture.get_size()) == level.size:
		_ground_texture.update(picture)
		return
	_shadows.picture = null
	_ground_texture = ImageTexture.create_from_image(picture)
	# Far beyond the map, so that a big screen never shows an edge.
	var around := Rect2(Vector2.ZERO, level.size).grow(2000.0)
	_backdrop.polygon = PackedVector2Array([around.position, Vector2(around.end.x, around.position.y), around.end, Vector2(around.position.x, around.end.y)])
	_backdrop.color = level.background
	_ground.material = _material(GROUND)
	(_ground.material as ShaderMaterial).set_shader_parameter("surfaces", LevelArt.surface_tiles)
	_ground.picture = _ground_texture
	_ground.queue_redraw()
	_marks.material = _material(ON_GROUND)
	_shadows.material = _marks.material
	_shadows_look = 0


func _material(shader: Shader) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = shader
	result.set_shader_parameter("level_ground", _ground_texture)
	return result


func _show_marks(marks: Array[Dictionary]) -> void:
	var look := hash(marks)
	if look == _marks_look:
		return
	_marks_look = look
	_marks.parts.clear()
	for object in marks:
		for part in LevelArt.parts(object, level):
			part.at += Vector2i(object.x, object.y)
			_marks.parts.append(part)
	_marks.queue_redraw()


func _standing(object: Dictionary) -> Array:
	var nodes := []
	var at := Vector2i(object.x, object.y)
	match object.kind:
		"door": # The inside goes behind someone walking in, and the rocks in front.
			var parts := LevelArt.parts(object, level)
			nodes.append(_sorted([parts[0]], at, -32))
			nodes.append(_sorted([parts[1]], at, 1))
		"passage":
			var darkness := Sprite2D.new()
			darkness.texture = LevelArt.darkness(object)
			darkness.modulate = level.background
			darkness.position = LevelArt.darkness_place(object)
			darkness.z_index = 5 # Over whoever walks into it.
			nodes.append(darkness)
		"prop":
			var scene: PackedScene = LevelArt.prop(object.scene).scene
			if scene != null:
				var prop: Node2D = scene.instantiate()
				prop.position = at
				nodes.append(prop)
		"pillar", "stone", "plant":
			nodes.append(_sorted(LevelArt.parts(object, level), at, object.depth))
	for node: Node in nodes:
		_things.add_child(node)
	return nodes


## Drawn at one place, but sorted as if it stood [param depth] further down.
func _sorted(parts: Array[LevelArt.Part], at: Vector2i, depth: int) -> Flat:
	var node := Flat.new()
	node.position = at + Vector2i(0, depth)
	for part in parts:
		part.at.y -= depth
	node.parts = parts
	return node


func _forget(id: int) -> void:
	for node: Node in _nodes.get(id, []):
		_things.remove_child(node)
		node.queue_free()
	_nodes.erase(id)
	_looks.erase(id)


## Every pillar throws a shadow away from the light, longer when it is higher.
func _show_shadows() -> void:
	_shadows.visible = shadows_shown and "Walls" not in hidden_layers
	if not _shadows.visible:
		return
	var pillars := level.objects.filter(func(object: Dictionary) -> bool: return object.kind == "pillar" and object.shadow)
	var look := hash(pillars.map(func(object: Dictionary) -> Array: return [object.x, object.y, object.h, object.look, object.dark]))
	if look == _shadows_look:
		return
	_shadows_look = look
	var picture := Image.create_empty(level.size.x, level.size.y, false, Image.FORMAT_RGBA8)
	for softer: Array in [[4.0, _HALF_SHADE], [0.0, _SHADE]]: # The dark ones cover the edges of others.
		for object: Dictionary in pillars:
			_throw_shadow(picture, object, softer[0], softer[1])
	_shadows.picture = ImageTexture.create_from_image(picture)
	_shadows.queue_redraw()


static func _throw_shadow(picture: Image, object: Dictionary, longer: float, shade: Color) -> void:
	const BASE := 9 # From the back of the foot to its front.
	const RAGGED := 2
	var width: int = LevelArt.WIDTHS[object.look] + 2 # Together they leave no gaps.
	var left: int = object.x - width / 2
	var top: int = object.y - BASE
	var length := clampf(8.0 + object.h * 0.2, 11.0, 20.0) + longer
	var down := BASE + roundi(length * _LIGHT.y)
	var aside := _LIGHT.x / _LIGHT.y
	for y in down - RAGGED:
		picture.fill_rect(Rect2i(left + roundi(maxi(0, y - BASE + 2) * aside), top + y, width, 1), shade)
	# The end is ragged, the same way every time.
	var ragged := hash([object.look, object.h])
	for x in range(0, width, 2):
		ragged = hash(ragged)
		var row := down - RAGGED
		picture.fill_rect(Rect2i(left + x + roundi((row - BASE + 2) * aside), top + row, 2, posmod(ragged, RAGGED * 2)), shade)
