extends SceneTree
## Exports every map and level without opening an editor:
##   godot --headless --path . --script tools/export_maps.gd

const MapExporter := preload("res://addons/map_export/map_exporter.gd")


func _initialize() -> void:
	var ok := true
	for level_name in Level.names():
		ok = MapExporter.export_level(Level.open(level_name)) and ok
	for file in DirAccess.get_files_at(MapExporter.SCENES):
		if file.ends_with(".tscn") and not Level.exists(file.get_basename()):
			ok = MapExporter.export_map(MapExporter.SCENES + file) and ok
	quit(0 if ok else 1)
