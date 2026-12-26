class_name Rules
## The settings in shared/config.json, which the server reads too.

static var _config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://shared/config.json"))

static var protocol := int(_config.protocol)
static var tick := 1.0 / float(_config.tick_rate)
static var units_per_pixel := int(_config.units_per_pixel)
static var step_units := int(_config.step_units)
static var foot_half_width := int(_config.foot_half_width)
static var foot_height := int(_config.foot_height)
static var name_max_length := int(_config.name_max_length)
static var start_map := str(_config.start_map)
static var helmets := PackedStringArray(_config.helmets)


static func to_pixels(units: Vector2i) -> Vector2:
	return Vector2(units) / units_per_pixel


static func to_units(pixels: Vector2) -> Vector2i:
	return Vector2i((pixels * units_per_pixel).round())
