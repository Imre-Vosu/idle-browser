@tool
extends EditorPlugin

const MapExporter := preload("map_exporter.gd")


func _enter_tree() -> void:
	scene_saved.connect(_on_scene_saved)


func _exit_tree() -> void:
	scene_saved.disconnect(_on_scene_saved)


func _on_scene_saved(path: String) -> void:
	if path.begins_with(MapExporter.SCENES):
		MapExporter.export_map(path)
