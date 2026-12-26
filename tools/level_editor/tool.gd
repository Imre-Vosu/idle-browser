extends RefCounted
## What every tool of the level editor can do. The editor calls these, and puts a
## change from press to release into one step of undo.

const Editor := preload("level_editor.gd")

## Set by the editor.
var editor: Editor
var title := ""
var hint := ""
## The settings in the panel, like the fields in [LevelKinds].
var fields: Array[Dictionary] = []
var values := {}
## The one that Ctrl + the mouse wheel changes.
var size_field := ""


func _init() -> void:
	for field in fields:
		values[field.name] = field.usual


func set_value(name: String, to: Variant) -> void:
	values[name] = to


## Extra buttons under the settings.
func add_buttons(_into: Container) -> void:
	pass


func start() -> void:
	pass


func stop() -> void:
	pass


## [param right] is the right mouse button, which usually removes.
func press(_at: Vector2, _right: bool, _event: InputEventMouseButton) -> void:
	pass


func drag(_at: Vector2, _right: bool) -> void:
	pass


func release(_at: Vector2, _right: bool) -> void:
	pass


## Any key the editor itself has no use for. True if it did something.
func key(_event: InputEventKey) -> bool:
	return false


func update(_delta: float) -> void:
	pass


## On top of the level, in its coordinates.
func draw(_on: CanvasItem) -> void:
	pass


func brush(on: CanvasItem, radius: float, colour := Color.WHITE) -> void:
	on.draw_arc(editor.mouse, radius, 0, TAU, 64, Color(0, 0, 0, 0.6), 3.0 / editor.zoom)
	on.draw_arc(editor.mouse, radius, 0, TAU, 64, colour, 1.0 / editor.zoom)


## Calls [param action] at even distances from one place to another.
static func along(from: Vector2, to: Vector2, distance: float, action: Callable) -> void:
	var steps := maxi(1, ceili(from.distance_to(to) / maxf(1.0, distance)))
	for i in range(1, steps + 1):
		action.call(from.lerp(to, float(i) / steps))
