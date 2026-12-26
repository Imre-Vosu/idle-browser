class_name Character
extends Node2D
## A player's body, helmet and name. Helmets are the only gear that shows.

const HELMETS := "res://assets/sprites/helmets/%s.png"
## Rows in character.png and columns in each helmet. Left is right, mirrored.
const VIEW := {
	Movement.Facing.DOWN: 0, Movement.Facing.LEFT: 1, Movement.Facing.RIGHT: 1, Movement.Facing.UP: 2,
}
## Columns 0-1 of character.png are standing, 2-5 are walking.
const STAND_FRAMES := 2
const WALK_FRAMES := 4
const STAND_FPS := 1.6
const WALK_FPS := 8.0
## How far the head sinks in each column, so helmets follow it.
const HEAD_OFFSET: Array[int] = [0, 1, 0, -1, 0, -1]
const NAME_SIZE := 11
const NAME_OUTLINE := 3

var facing := Movement.Facing.DOWN
var walking := false:
	set(value):
		if walking != value:
			walking = value
			_time = 0.0

var _time := randf() * 2.0

@onready var _body: Sprite2D = $Body
@onready var _helmet: Sprite2D = $Helmet
@onready var _name: Label = $Name


func dress(display_name: String, helmet: String) -> void:
	_name.text = display_name
	set_helmet(helmet)


func set_helmet(helmet: String) -> void:
	var path := HELMETS % helmet
	_helmet.texture = load(path) if helmet != "none" and ResourceLoader.exists(path) else null


## Keeps the name sharp: letters are only drawn well at the scale of the window,
## so instead of zooming them with the world, this picks another font size.
func fit_name(camera_zoom: float) -> void:
	_name.scale = Vector2.ONE / camera_zoom
	_name.position.x = -_name.size.x / camera_zoom / 2.0
	_name.add_theme_font_size_override("font_size", ceili(NAME_SIZE * camera_zoom))
	_name.add_theme_constant_override("outline_size", ceili(NAME_OUTLINE * camera_zoom))


func _process(delta: float) -> void:
	_time += delta
	var column := int(_time * STAND_FPS) % STAND_FRAMES
	if walking:
		column = STAND_FRAMES + int(_time * WALK_FPS) % WALK_FRAMES
	var view: int = VIEW[facing]
	var mirrored := facing == Movement.Facing.LEFT
	_body.frame_coords = Vector2i(column, view)
	_body.flip_h = mirrored
	_helmet.frame = view
	_helmet.flip_h = mirrored
	_helmet.position.y = HEAD_OFFSET[column]
