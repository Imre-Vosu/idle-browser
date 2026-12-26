extends RefCounted
## Undo and redo, by keeping what the level looked like before every change.

const LIMIT := 100

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []


static func picture_of(level: Level) -> Dictionary:
	return {
		"size": level.size, "background": level.background, "ground": level.ground.duplicate(),
		"objects": level.objects.duplicate(true), "next": level._next_id,
	}


static func is_different(level: Level, before: Dictionary) -> bool:
	return level.objects != before.objects or level.ground != before.ground or level.size != before.size or level.background != before.background


func add(before: Dictionary) -> void:
	_undo.append(before)
	if _undo.size() > LIMIT:
		_undo.pop_front()
	_redo.clear()


func clear() -> void:
	_undo.clear()
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo(level: Level) -> void:
	_step(level, _undo, _redo)


func redo(level: Level) -> void:
	_step(level, _redo, _undo)


func _step(level: Level, from: Array[Dictionary], to: Array[Dictionary]) -> void:
	to.append(picture_of(level))
	var state: Dictionary = from.pop_back()
	level.size = state.size
	level.background = state.background
	level.ground = state.ground
	level.objects = state.objects
	level._next_id = state.next
