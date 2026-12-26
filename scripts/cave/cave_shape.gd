@tool
class_name CaveShape
extends Polygon2D
## A piece of a [CaveRoom], drawn as a polygon. Drag its points to reshape the
## room. The corners are rounded off, so a few points are enough.

enum Kind { FLOOR, ROCK }

## Floors join wherever they overlap. Rock is cut out of them afterwards.
@export var kind := Kind.FLOOR
## Height of the wall behind this floor, in pixels. If another floor starts at
## about that height, the wall reaches exactly up to it, and a high one gets steps.
@export_range(20, 110) var wall_height := 44
## Height of the walls to the left and right of this floor.
@export_range(8, 110) var side_height := 20


## The polygon as the room uses it: rounded, in the room's own coordinates.
func outline() -> PackedVector2Array:
	const PARTS := 6
	var result := PackedVector2Array()
	var count := polygon.size()
	for i in count:
		var before := polygon[posmod(i - 1, count)]
		var from := polygon[i]
		var to := polygon[(i + 1) % count]
		var after := polygon[(i + 2) % count]
		for part in PARTS:
			result.append(transform * from.cubic_interpolate(to, before, after, float(part) / PARTS))
	return result
