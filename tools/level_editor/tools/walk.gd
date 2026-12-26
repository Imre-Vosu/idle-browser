extends "../tool.gd"
## Walks through the level as a player, with the real rules for what is solid.

const CHARACTER := preload("res://scenes/character.tscn")

var _me: LocalPlayer
var _movement: Movement
var _exits := []
var _was_in := ""


func _init() -> void:
	title = "Walk around"
	hint = "Click or use WASD to walk. Red is solid. Right puts you somewhere else. Pick another tool to go on editing."
	super()


func start() -> void:
	var map := LevelSolids.map_data(editor.level)
	_movement = Movement.new(map)
	_exits = map.exits
	_put(editor.level.spawn())


func stop() -> void:
	if _me != null:
		_me.character.queue_free()
		_me = null


func press(at: Vector2, right: bool, _event: InputEventMouseButton) -> void:
	if right:
		_put(at)
	else:
		_me.walker.walk_to(_me.position(), at)


func drag(at: Vector2, right: bool) -> void:
	press(at, right, null)


func update(delta: float) -> void:
	if _me == null:
		return
	_me.update(delta, Input.get_vector("move_left", "move_right", "move_up", "move_down"))
	editor.look_at(editor.centre.lerp(_me.character.position, minf(1.0, delta * 4.0)))
	var inside := ""
	for exit: Dictionary in _exits:
		var area := Rect2(exit.area[0], exit.area[1], exit.area[2] - exit.area[0], exit.area[3] - exit.area[1])
		if area.grow(0.1).has_point(_me.position()):
			inside = "This doorway leads to %s, at %s" % [exit.map, exit.to]
	if inside != _was_in and inside != "":
		editor.say(inside)
	_was_in = inside


func _put(at: Vector2) -> void:
	stop()
	var character: Character = CHARACTER.instantiate()
	editor.view.get_node("Things").add_child(character)
	character.dress("", "none")
	_me = LocalPlayer.new(_movement, Pathfinder.new(_movement), Rules.to_units(at), character)
	if not _movement.is_free(Rules.to_units(at)):
		editor.say("You are standing in something solid here")
