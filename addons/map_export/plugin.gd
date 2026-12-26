@tool
extends EditorPlugin

const MapExporter := preload("map_exporter.gd")
const LEVEL_EDITOR := "res://tools/level_editor/level_editor.tscn"

var _button := Button.new()


func _enter_tree() -> void:
	scene_saved.connect(_on_scene_saved)
	_button.text = "Level Editor"
	_button.tooltip_text = "Opens the levels in levels/ in a window of their own"
	_button.flat = true
	_button.pressed.connect(func() -> void: EditorInterface.play_custom_scene(LEVEL_EDITOR))
	add_control_to_container(CONTAINER_TOOLBAR, _button)


func _exit_tree() -> void:
	scene_saved.disconnect(_on_scene_saved)
	remove_control_from_container(CONTAINER_TOOLBAR, _button)
	_button.queue_free()


func _on_scene_saved(path: String) -> void:
	if path.begins_with(MapExporter.SCENES):
		MapExporter.export_map(path)
