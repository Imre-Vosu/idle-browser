class_name World
extends Node2D
## Shows the current map and everyone in it.

const CHARACTER := preload("res://scenes/character.tscn")
## For places that weren't made in the level editor.
const MAPS := "res://scenes/maps/%s.tscn"
## Seconds between new routes while a finger or mouse button is held down.
const REROUTE_INTERVAL := 0.2
const HIDDEN_BEHIND := Color(1, 1, 1, 0.45)
const BODY_CENTRE := Vector2(0, -10)
## About as big as a cave room, and how much of one has to fit on the screen.
const ROOM := Vector2(680, 520)
const VISIBLE_PART := 0.7
## A bit less is fine on small screens, where everything would get tiny otherwise.
const VISIBLE_PART_SMALL := 0.5
## Tiles that are added around maps that are smaller than the screen.
const MARGIN := 30

signal map_entered
signal population_changed(place: String, count: int)

var _map_name := ""
var _map: Node2D
var _movement: Movement
var _finder: Pathfinder
var _me: LocalPlayer
var _my_id := 0
var _others: Dictionary[int, RemotePlayer] = {}
var _pressing := false
var _reroute_in := 0.0
var _zoom := 0.0 # Screen pixels to a pixel of the world, always a whole number.

@onready var _camera: Camera2D = $Camera
@onready var _marker: TapMarker = $TapMarker


func _ready() -> void:
	Net.received.connect(_on_received)
	_show_map(Rules.start_map)


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for other: RemotePlayer in _others.values():
		other.update(now, delta)
	if _me != null:
		_control(delta)
	_fit_zoom()
	if _me != null:
		# Whole screen pixels only, or the art shimmers while the camera moves.
		_me.character.position = (_me.character.position * _zoom).round() / _zoom
		_look_at(_me.character.position)
		_fade_what_covers_us(delta)
	else:
		_look_at((_map.get_node("Spawn") as Node2D).position)


## Zooms in as far as possible while most of a room stays visible.
func _fit_zoom() -> void:
	var screen := Vector2(get_window().size)
	var zoom := maxf(1.0, roundf(DisplayServer.screen_get_scale())) # Not too tiny on phones.
	while true:
		var part := (screen / (zoom + 1.0) / ROOM).min(Vector2.ONE)
		if part.x * part.y < (VISIBLE_PART_SMALL if zoom < 2.0 else VISIBLE_PART):
			break
		zoom += 1.0
	# The window is already scaled for the buttons and texts.
	var camera_zoom := zoom / get_viewport().get_stretch_transform().get_scale().x
	if zoom == _zoom and is_equal_approx(camera_zoom, _camera.zoom.x):
		return
	_zoom = zoom
	_camera.zoom = Vector2.ONE * camera_zoom
	for other: RemotePlayer in _others.values():
		other.character.fit_name(camera_zoom)
	if _me != null:
		_me.character.fit_name(camera_zoom)


## Stays inside the map, or in the middle of one that is smaller than the screen.
func _look_at(at: Vector2) -> void:
	var half := get_viewport_rect().size / _camera.zoom / 2.0
	var size := Rules.to_pixels(_movement.size)
	for axis in 2:
		at[axis] = size[axis] / 2.0 if half[axis] * 2.0 > size[axis] else clampf(at[axis], half[axis], size[axis] - half[axis])
	var corner := ((at - half) * _zoom).round() / _zoom
	_camera.position = corner + half


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton # Touches arrive as these too.
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_pressing = button.pressed
		if _pressing: # Right away: a quick tap can be over before the next frame.
			_walk_to_pointer()


func _walk_to_pointer() -> void:
	_reroute_in = REROUTE_INTERVAL
	if _me != null and Net.state == Net.State.ONLINE:
		_me.walker.walk_to(_me.position(), get_global_mouse_position())
		_marker.show_at(get_global_mouse_position())


func _control(delta: float) -> void:
	if Net.state != Net.State.ONLINE:
		_pressing = false
		_me.walker.stop()
		_me.character.walking = false
		return
	_reroute_in -= delta
	if _pressing and _reroute_in <= 0.0:
		_walk_to_pointer()
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	_me.update(delta, Vector2.ZERO if typing else Input.get_vector("move_left", "move_right", "move_up", "move_down"))


func _on_received(message: Dictionary) -> void:
	match message.t:
		"welcome":
			_my_id = int(message.id)
			_enter(message.map, message.players)
		"map":
			_enter(message.map, message.players)
			# Until it hears this, the server ignores steps meant for the old map.
			Net.send({"t": "arrived"})
		"sync":
			_catch_up(message.players, int(message.ack))
		"joined":
			_add(message.p)
		"left":
			_remove(int(message.id))
		"look":
			var character := _character_of(int(message.id))
			if character != null:
				character.set_helmet(message.helmet)
		"moves":
			var now := Time.get_ticks_msec() / 1000.0
			for move: Array in message.m:
				var id := int(move[0])
				var at := Vector2i(int(move[1]), int(move[2]))
				if id == _my_id:
					_me.confirm(at, int(move[4]))
				elif _others.has(id):
					_others[id].move(now, Rules.to_pixels(at), int(move[3]) as Movement.Facing)
	population_changed.emit(_map_name.capitalize(), _others.size() + (1 if _me != null else 0))


func _enter(map_name: String, players: Array) -> void:
	_pressing = false
	_show_map(map_name)
	_remove_everyone()
	for player: Dictionary in players:
		_add(player)
	map_entered.emit()


func _add(player: Dictionary) -> void:
	var id := int(player.id)
	_remove(id)
	var character: Character = CHARACTER.instantiate()
	_map.get_node("Things").add_child(character)
	character.dress(player.name, player.helmet)
	character.fit_name(_camera.zoom.x)
	var at := Vector2i(int(player.x), int(player.y))
	var facing := int(player.f) as Movement.Facing
	if id == _my_id:
		character.facing = facing
		_me = LocalPlayer.new(_movement, _finder, at, character)
	else:
		_others[id] = RemotePlayer.new(Rules.to_pixels(at), facing, character)


func _remove(id: int) -> void:
	if _others.has(id):
		_others[id].character.queue_free()
		_others.erase(id)


func _remove_everyone() -> void:
	for id: int in _others.keys():
		_remove(id)
	if _me != null:
		_me.character.queue_free()
		_me = null


func _character_of(id: int) -> Character:
	if id == _my_id and _me != null:
		return _me.character
	return _others[id].character if _others.has(id) else null


## Updates stop while the game is hidden. This is what we missed.
func _catch_up(players: Array, confirmed: int) -> void:
	var here := {}
	for player: Dictionary in players:
		var id := int(player.id)
		here[id] = true
		var at := Vector2i(int(player.x), int(player.y))
		if id == _my_id:
			_me.confirm(at, confirmed)
		elif _others.has(id):
			_others[id].place(Rules.to_pixels(at), int(player.f) as Movement.Facing)
			_others[id].character.dress(player.name, player.helmet)
		else:
			_add(player)
	for id: int in _others.keys():
		if not here.has(id):
			_remove(id)


func _show_map(map_name: String) -> void:
	if map_name == _map_name:
		return
	_remove_everyone()
	if _map != null:
		_map.queue_free()
	_map_name = map_name
	_map = LevelView.create(Level.open(map_name)) if Level.exists(map_name) else load(MAPS % map_name).instantiate()
	add_child(_map)
	move_child(_map, 0)
	_movement = Movement.from_file(map_name)
	_continue_edges()
	_finder = Pathfinder.new(_movement)


## A wide screen can show more than the map. The tiles at its edge go on there.
func _continue_edges() -> void:
	for layer: TileMapLayer in _map.find_children("*", "TileMapLayer", false):
		var map := Rect2i(Vector2i.ZERO, Vector2i(Rules.to_pixels(_movement.size)) / layer.tile_set.tile_size)
		var edge := layer.get_used_cells().filter(func(cell: Vector2i) -> bool: return not map.grow(-1).has_point(cell))
		if edge.size() < 2 * (map.size.x + map.size.y) - 4:
			continue # Doesn't go all the way round.
		var around := map.grow(MARGIN)
		for y in range(around.position.y, around.end.y):
			for x in range(around.position.x, around.end.x):
				if not map.has_point(Vector2i(x, y)):
					var like: Vector2i = edge.pick_random()
					layer.set_cell(Vector2i(x, y), layer.get_cell_source_id(like), layer.get_cell_atlas_coords(like))


## Lets you see yourself when you walk behind something tall.
func _fade_what_covers_us(delta: float) -> void:
	var feet := _me.character.position
	for thing: Node2D in get_tree().get_nodes_in_group("tall"):
		var picture: Sprite2D = thing.get_node("Sprite")
		var area := Rect2(thing.position + picture.offset, picture.get_rect().size).grow(-4.0)
		var covering := feet.y < thing.position.y and area.has_point(feet + BODY_CENTRE)
		thing.modulate = thing.modulate.lerp(HIDDEN_BEHIND if covering else Color.WHITE, minf(1.0, delta * 10.0))
