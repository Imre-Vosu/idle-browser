extends Node

## Bigger makes the buttons and texts smaller. The world has a zoom of its own.
const VIEW_SIZE := 340.0
const FADE_SECONDS := 0.4

@onready var _world: World = $World
@onready var _hud: Hud = %Hud
@onready var _fade: ColorRect = %Fade


func _enter_tree() -> void:
	get_window().size_changed.connect(_fit_window)
	_fit_window()


func _ready() -> void:
	_world.population_changed.connect(_hud.show_population)
	_world.map_entered.connect(_fade_in)


func _fade_in() -> void:
	_fade.modulate.a = 1.0
	create_tween().tween_property(_fade, "modulate:a", 0.0, FADE_SECONDS)


## Picks a whole-number scale for the buttons and texts from the window's area, so
## they look about as big on phones, wide monitors and in small browser windows.
func _fit_window() -> void:
	var window := get_window()
	var size := Vector2(window.size)
	var zoom := maxf(1.0, roundf(sqrt(size.x * size.y) / VIEW_SIZE))
	# Without a base size the factor is used as is, with no bars at the edges.
	window.content_scale_size = Vector2i.ZERO
	window.content_scale_factor = zoom
