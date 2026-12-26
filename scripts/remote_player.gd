class_name RemotePlayer
extends RefCounted
## Someone else. Shown slightly in the past, so there is always a next position
## to glide towards even when messages arrive unevenly.

const DELAY := 0.12
## Keeps the walk animation going through tiny gaps.
const STAND_AFTER := 0.1

var character: Character

var _samples: Array[Sample] = []
var _still_for := INF


class Sample:
	var time: float
	var position: Vector2
	var facing: Movement.Facing

	func _init(at_time: float, at: Vector2, face: Movement.Facing) -> void:
		time = at_time
		position = at
		facing = face


func _init(at: Vector2, facing: Movement.Facing, body: Character) -> void:
	character = body
	place(at, facing)


## Jumps to a position without walking there.
func place(at: Vector2, facing: Movement.Facing) -> void:
	_samples = [Sample.new(0.0, at, facing)]
	character.position = at
	character.facing = facing


func move(now: float, at: Vector2, facing: Movement.Facing) -> void:
	var last := _samples[-1]
	var time := now
	if now - last.time > Rules.tick * 4:
		# Was standing. Start walking now rather than gliding from long ago.
		_samples.append(Sample.new(now - Rules.tick, last.position, last.facing))
	else:
		# Moves are sent one tick apart. Trust that more than when they arrive.
		time = clampf(lerpf(last.time + Rules.tick, now, 0.1), now - DELAY, now + DELAY)
	_samples.append(Sample.new(time, at, facing))


func update(now: float, delta: float) -> void:
	var time := now - DELAY
	while _samples.size() > 1 and _samples[1].time <= time:
		_samples.pop_front()
	var from := _samples[0]
	_still_for += delta
	character.position = from.position
	if _samples.size() > 1 and from.time <= time:
		var to := _samples[1]
		character.position = from.position.lerp(to.position, inverse_lerp(from.time, to.time, time))
		character.facing = to.facing
		_still_for = 0.0
	character.walking = _still_for < STAND_AFTER
