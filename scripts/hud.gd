class_name Hud
extends MarginContainer
## The small overlay while playing.

@onready var _population: Label = %Population
@onready var _helmet: Button = %Helmet
@onready var _reconnecting: Label = %Reconnecting


func _ready() -> void:
	visible = false
	Net.state_changed.connect(_on_state_changed)
	_helmet.pressed.connect(_next_helmet)
	get_viewport().size_changed.connect(_avoid_notches)
	_avoid_notches()


func show_population(place: String, count: int) -> void:
	_population.text = "%s\n%d here" % [place, count]


func _next_helmet() -> void:
	var next := (Rules.helmets.find(Net.helmet) + 1) % Rules.helmets.size()
	Net.change_helmet(Rules.helmets[next])


func _on_state_changed(state: Net.State) -> void:
	visible = state == Net.State.ONLINE or state == Net.State.RECONNECTING
	_reconnecting.visible = state == Net.State.RECONNECTING


func _avoid_notches() -> void:
	const EDGE := 6
	var margins := {"margin_left": EDGE, "margin_top": EDGE, "margin_right": EDGE, "margin_bottom": EDGE}
	if OS.has_feature("mobile"):
		var zoom := get_viewport().get_stretch_transform().get_scale().x
		var safe := DisplayServer.get_display_safe_area()
		var window := DisplayServer.window_get_size()
		margins.margin_left += ceili(safe.position.x / zoom)
		margins.margin_top += ceili(safe.position.y / zoom)
		margins.margin_right += ceili(maxi(0, window.x - safe.end.x) / zoom)
		margins.margin_bottom += ceili(maxi(0, window.y - safe.end.y) / zoom)
	for margin: String in margins:
		add_theme_constant_override(margin, margins[margin])
