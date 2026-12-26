extends SceneTree
## Exports every map without opening the editor:
##   godot --headless --path . --script tools/export_maps.gd

const MapExporter := preload("res://addons/map_export/map_exporter.gd")


func _initialize() -> void:
	var ok := true
	for file in DirAccess.get_files_at(MapExporter.SCENES):
		if file.ends_with(".tscn"):
			ok = MapExporter.export_map(MapExporter.SCENES + file) and ok
	quit(0 if ok else 1)
