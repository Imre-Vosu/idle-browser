@tool
class_name MapExit
extends Node2D
## A doorway to another map. The node sits at its top left corner.
##
## This only marks the spot: saving the map exports it, and the server decides
## when someone has walked in. See docs/Tech/Maps.md.

## The doorway in pixels. Keep it where only someone leaving would step.
@export var size := Vector2i(32, 16):
	set(value):
		size = value
		queue_redraw()
## File name of the map it leads to, without .tscn.
@export var to_map := ""
## Name of the marker under "Arrivals" in that map.
@export var arrive_at := ""


## Where someone leaves, in the coordinates of the node this one is in.
func area() -> Rect2i:
	return Rect2i(Vector2i(position.round()), size)


func _draw() -> void:
	if Engine.is_editor_hint():
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 0.8, 1.0, 0.4))
