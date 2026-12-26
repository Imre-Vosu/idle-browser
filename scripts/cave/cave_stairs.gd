@tool
class_name CaveStairs
extends Node2D
## Worn steps between two floors of a [CaveRoom]. The node sits at the top left
## corner, on the edge of the upper floor, and reaches down to the lower one.

## How far the steps go on into the floor above and below.
const OVERLAP := 6

@export var size := Vector2i(72, 84):
	set(value):
		size = value
		queue_redraw()
## How far the top is moved to the side of the bottom, so that the steps wind.
@export_range(-60, 60) var bend := 0


## Everything between the two floors, in the room's coordinates.
func area() -> Rect2:
	return Rect2(position - Vector2(absf(bend) / 2.0 + 8, 0), Vector2(size) + Vector2(absf(bend) + 16, 0))


## The left and right side at some height. Wider at both ends.
func sides(y: float) -> Vector2:
	var down := clampf((y - position.y) / size.y, 0.0, 1.0)
	var middle := position.x + size.x / 2.0 + bend * (0.5 - smoothstep(0.05, 0.95, down))
	var half := size.x / 2.0 + 7.0 * absf(down * 2.0 - 1.0) ** 3
	return Vector2(middle - half - sin(down * 9.0) * 2.0, middle + half + sin(down * 7.0 + 2.0) * 2.0)


func outline() -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for y in range(-OVERLAP, size.y + OVERLAP + 1, 4):
		var at := sides(position.y + y)
		left.append(Vector2(at.x, position.y + y))
		right.append(Vector2(at.y, position.y + y))
	left.reverse()
	right.append_array(left)
	return right


## True for a place on the edge of the steps, but not on the floors they join.
func is_beside(at: Vector2) -> bool:
	if at.y < position.y + 2 or at.y > position.y + size.y - 1:
		return false
	var between := sides(at.y)
	return absf(at.x - between.x) < 4.0 or absf(at.x - between.y) < 4.0


## True for a place at the bottom that has the steps above it, because they wind.
func is_over(at: Vector2) -> bool:
	if absf(at.y - position.y - size.y) > 10.0:
		return false
	for y in range(int(position.y), int(at.y) - 8, 6):
		var between := sides(y)
		if at.x > between.x - 4.0 and at.x < between.y + 4.0:
			return true
	return false
