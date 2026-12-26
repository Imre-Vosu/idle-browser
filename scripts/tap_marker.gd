class_name TapMarker
extends Node2D
## A small ring that shows where you asked to walk.

const LIFETIME := 0.45
const COLOR := Color("fff4c2")

var _age := LIFETIME


func show_at(point: Vector2) -> void:
	position = point.round()
	_age = 0.0


func _process(delta: float) -> void:
	if _age < LIFETIME:
		_age += delta
		queue_redraw()


func _draw() -> void:
	if _age >= LIFETIME:
		return
	var left := 1.0 - _age / LIFETIME
	var radius := roundf(2.0 + 5.0 * left)
	var color := Color(COLOR, minf(1.0, left * 2.0))
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var centre := direction * Vector2(radius, roundf(radius * 0.6))
		var length := Vector2(3, 1) if direction.x == 0 else Vector2(1, 3)
		draw_rect(Rect2((centre - length / 2).round(), length), color)
