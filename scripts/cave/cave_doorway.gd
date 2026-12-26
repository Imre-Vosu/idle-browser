@tool
class_name CaveDoorway
extends MapExit
## A way out of a [CaveRoom]. Place it on the edge of the floor.
##
## Up is an opening in the wall behind the floor. The other directions are
## passages that run off into the dark. Leave "To Map" empty while the place it
## leads to doesn't exist: the opening is there, but nobody can leave through it.

enum Direction { UP, DOWN, LEFT, RIGHT }

## How far you can step into an opening in the wall.
const OPENING_DEPTH := 16
const PASSAGE_LENGTH := 46
## Passages start this far inside the room, to meet an uneven floor edge.
const OVERLAP := 14
## The last part of a passage, where someone leaves.
const LEAVE_DEPTH := 16

@export var direction := Direction.UP:
	set(value):
		direction = value
		queue_redraw()
@export var width := 40:
	set(value):
		width = value
		queue_redraw()


func is_open() -> bool:
	return to_map != ""


## Everything the doorway adds to the floor, in the room's coordinates.
func passage() -> Rect2:
	return _reaching(-OVERLAP, OPENING_DEPTH if direction == Direction.UP else PASSAGE_LENGTH)


## The part of the passage you can walk on.
func walkable() -> Rect2:
	if is_open():
		return passage()
	return _reaching(-OVERLAP, 0 if direction == Direction.UP else PASSAGE_LENGTH - 26)


func area() -> Rect2i:
	if direction == Direction.UP:
		return Rect2i(_reaching(2, OPENING_DEPTH))
	return Rect2i(_reaching(PASSAGE_LENGTH - LEAVE_DEPTH, PASSAGE_LENGTH))


func outward() -> Vector2:
	return [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT][direction]


## The strip between two distances from the edge of the floor.
func _reaching(from: float, to: float) -> Rect2:
	var out := outward()
	var side := out.orthogonal().abs() * width / 2.0
	return Rect2(position + out * from - side, Vector2.ZERO).expand(position + out * to + side)


func _draw() -> void:
	if Engine.is_editor_hint():
		draw_rect(Rect2(Vector2(area().position) - position, area().size), Color(0.3, 0.8, 1.0, 0.4))
