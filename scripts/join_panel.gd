class_name JoinPanel
extends CenterContainer
## Pick a name and helmet, then play.

var _helmet := 0

@onready var _preview: Character = %Preview
@onready var _helmet_name: Label = %HelmetName
@onready var _name: LineEdit = %NameEdit
@onready var _play: Button = %Play
@onready var _status: Label = %Status


func _ready() -> void:
	_name.max_length = Rules.name_max_length
	_name.text = Net.player_name
	_name.text_submitted.connect(func(_text: String) -> void: _join())
	_play.pressed.connect(_join)
	%Previous.pressed.connect(_change_helmet.bind(-1))
	%Next.pressed.connect(_change_helmet.bind(1))
	Net.refused.connect(_say)
	Net.state_changed.connect(_on_state_changed)
	_say("")
	_helmet = Rules.helmets.find(Net.helmet)
	_change_helmet(0)


func _change_helmet(by: int) -> void:
	_helmet = posmod(_helmet + by, Rules.helmets.size())
	var helmet := Rules.helmets[_helmet]
	_preview.dress("", helmet)
	_helmet_name.text = "No helmet" if helmet == "none" else helmet.capitalize()


func _join() -> void:
	if Net.state != Net.State.OFFLINE:
		return
	_name.release_focus()
	_say("")
	Net.join(_name.text, Rules.helmets[_helmet])


func _say(text: String) -> void:
	_status.text = text
	_status.visible = text != ""


func _on_state_changed(state: Net.State) -> void:
	visible = state == Net.State.OFFLINE or state == Net.State.CONNECTING
	_play.disabled = state == Net.State.CONNECTING
	_play.text = "Connecting..." if state == Net.State.CONNECTING else "Play"
	if state == Net.State.OFFLINE:
		_name.text = Net.player_name
		_helmet = Rules.helmets.find(Net.helmet)
		_change_helmet(0)
