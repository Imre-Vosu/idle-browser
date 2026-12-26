class_name LocalPlayer
extends RefCounted
## Our own player. Moves at once, then checks itself against the server.

## Pixels. Bigger mistakes jump straight to the right place.
const MAX_SMOOTHED_ERROR := 64.0
const SMOOTHING := 12.0

var character: Character
var walker: Walker

var _movement: Movement
var _position: Vector2i
var _previous: Vector2i
var _sequence := 0
var _pending: Array[Step] = []
var _clock := 0.0
var _error := Vector2.ZERO


## A move the server hasn't confirmed yet.
class Step:
	var sequence: int
	var angle: int
	var result: Vector2i


func _init(movement: Movement, finder: Pathfinder, at: Vector2i, body: Character) -> void:
	_movement = movement
	_position = at
	_previous = at
	character = body
	walker = Walker.new(finder)
	character.position = Rules.to_pixels(at)


func position() -> Vector2:
	return Rules.to_pixels(_position)


func update(delta: float, keys: Vector2) -> void:
	_clock = minf(_clock + delta, Rules.tick * 5)
	while _clock >= Rules.tick:
		_clock -= Rules.tick
		_advance(keys)
	_error = _error.lerp(Vector2.ZERO, 1.0 - exp(-SMOOTHING * delta))
	character.position = Rules.to_pixels(_previous).lerp(position(), _clock / Rules.tick) + _error


func _advance(keys: Vector2) -> void:
	_previous = _position
	var angle := walker.next_angle(position(), keys)
	character.walking = angle >= 0
	if angle < 0:
		return
	_sequence += 1
	_position = _movement.step(_position, angle)
	character.facing = Movement.facing_of(angle)
	var step := Step.new()
	step.sequence = _sequence
	step.angle = angle
	step.result = _position
	_pending.append(step)
	Net.send({"t": "move", "s": _sequence, "a": angle})


## The server says where we were after move number [param confirmed].
func confirm(at: Vector2i, confirmed: int) -> void:
	var predicted := Vector2i(-1, -1)
	while not _pending.is_empty() and _pending[0].sequence <= confirmed:
		predicted = _pending.pop_front().result
	if predicted == at:
		return
	# We guessed wrong: start from the server's answer and redo what's pending.
	var guessed := _position
	_position = at
	for step in _pending:
		_position = _movement.step(_position, step.angle)
		step.result = _position
	_previous += _position - guessed
	_error += Rules.to_pixels(guessed - _position)
	if _error.length() > MAX_SMOOTHED_ERROR:
		_error = Vector2.ZERO
