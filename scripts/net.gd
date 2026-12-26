extends Node
## The connection to the game server. Autoloaded as Net.
##
## Signs in, keeps the account token, notices dead connections and reconnects.
## Everything about the world itself is passed on through [signal received].

signal received(message: Dictionary)
signal state_changed(state: State)
## The server or network turned us away, and the player has to act.
signal refused(reason: String)

enum State { OFFLINE, CONNECTING, ONLINE, RECONNECTING }

const SAVE_FILE := "user://accounts.cfg"
const CONNECT_TIMEOUT := 10.0
const PING_INTERVAL := 5.0
const SILENCE_LIMIT := 12.0
const MAX_RETRY_DELAY := 10.0
## Room for updates that pile up while a browser tab is hidden.
const INBOX_BYTES := 1 << 20
const INBOX_PACKETS := 8192

## Close codes; see CLOSE in server/src/protocol.ts.
const OUTDATED := 4000
const REPLACED := 4001
const MISBEHAVED := 4002
const UNKNOWN_TOKEN := 4003

var state := State.OFFLINE
var player_name := ""
var helmet := "none"

var _socket: WebSocketPeer
var _url := ""
var _token := ""
var _saved := ConfigFile.new()
var _section := ""
var _joined := false
var _waited := 0.0
var _silence := 0.0
var _ping_clock := 0.0
var _retry_in := 0.0
var _retries := 0


func _ready() -> void:
	_url = _find_server()
	_section = (_url + _option("profile")).uri_encode()
	_saved.load(SAVE_FILE)
	_token = _saved.get_value(_section, "token", "")
	player_name = _saved.get_value(_section, "name", "")
	helmet = _saved.get_value(_section, "helmet", "none")
	if helmet not in Rules.helmets:
		helmet = "none"


func join(as_name: String, with_helmet: String) -> void:
	player_name = as_name
	helmet = with_helmet
	_save()
	_retries = 0
	_set_state(State.CONNECTING)
	_open()


func send(message: Dictionary) -> void:
	if state == State.ONLINE:
		_socket.send_text(JSON.stringify(message))


func change_helmet(to: String) -> void:
	helmet = to
	_save()
	send({"t": "look", "helmet": to})


func _process(delta: float) -> void:
	if state == State.OFFLINE:
		return
	# A tab that was hidden resumes with one huge delta. That isn't silence.
	delta = minf(delta, 1.0)
	if _socket == null:
		_retry_in -= delta
		if _retry_in <= 0.0:
			_open()
		return

	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _joined:
				_joined = true
				_socket.send_text(JSON.stringify({
					"t": "join", "v": Rules.protocol, "name": player_name, "helmet": helmet,
					"token": _token if _token != "" else null,
				}))
			_read_all()
			_keep_alive(delta)
		WebSocketPeer.STATE_CLOSED:
			_read_all()
			_on_closed(_socket.get_close_code())
		_:
			_waited += delta
			if _waited > CONNECT_TIMEOUT:
				_on_closed(-1)


func _open() -> void:
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = INBOX_BYTES
	_socket.max_queued_packets = INBOX_PACKETS
	_joined = false
	_waited = 0.0
	_silence = 0.0
	_ping_clock = 0.0
	if _socket.connect_to_url(_url) != OK:
		_on_closed(-1)


func _read_all() -> void:
	while _socket != null and _socket.get_available_packet_count() > 0:
		_silence = 0.0
		var message: Variant = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
		if message is not Dictionary:
			continue
		if message.t == "welcome":
			_token = message.get("token", _token)
			for player: Dictionary in message.players:
				if player.id == message.id:
					player_name = player.name # Tidied by the server, or a guest name.
			_save()
			_retries = 0
			received.emit(message)
			_set_state(State.ONLINE)
		elif state == State.ONLINE:
			received.emit(message)


func _keep_alive(delta: float) -> void:
	_silence += delta
	if _silence > SILENCE_LIMIT:
		_on_closed(-1)
		return
	_ping_clock += delta
	if _ping_clock >= PING_INTERVAL:
		_ping_clock = 0.0
		send({"t": "ping", "c": Time.get_ticks_msec()})


func _on_closed(code: int) -> void:
	if _socket != null and _socket.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		_socket.close()
	_socket = null
	match code:
		OUTDATED:
			_refuse("There is a newer version of the game. Please update or reload.")
		REPLACED:
			_refuse("You started playing somewhere else. Press Play to continue here.")
		MISBEHAVED:
			_refuse("The server ended the connection. Press Play to try again.")
		UNKNOWN_TOKEN:
			# Keep the old token on file in case this is a temporary server mix-up.
			_saved.set_value(_section, "previous_token", _token)
			_token = ""
			_save()
			_refuse("This server doesn't know your saved player. Press Play to start a new one.")
		_:
			if state == State.CONNECTING:
				_refuse("Can't reach the server. Please try again in a moment.")
				return
			_set_state(State.RECONNECTING)
			# Spread out, so a restart isn't followed by everyone at the same instant.
			_retry_in = minf(pow(2.0, _retries), MAX_RETRY_DELAY) * randf_range(0.5, 1.0)
			_retries += 1


func _refuse(reason: String) -> void:
	_set_state(State.OFFLINE)
	refused.emit(reason)


func _set_state(to: State) -> void:
	if state != to:
		state = to
		state_changed.emit(to)


func _save() -> void:
	_saved.set_value(_section, "token", _token)
	_saved.set_value(_section, "name", player_name)
	_saved.set_value(_section, "helmet", helmet)
	_saved.save(SAVE_FILE)


## The web build plays on whichever server it was loaded from.
func _find_server() -> String:
	if OS.has_feature("web"):
		return JavaScriptBridge.eval("location.origin.replace(/^http/, 'ws') + '/ws'")
	var override := _option("server")
	return override if override != "" else str(ProjectSettings.get_setting("game/network/server_url"))


## Reads --name=value from the command line, or ?name=value on the web.
## "profile" gives each window its own account, to test several players at once.
func _option(option: String) -> String:
	if OS.has_feature("web"):
		var value: Variant = JavaScriptBridge.eval("new URLSearchParams(location.search).get('%s')" % option)
		return value if value is String else ""
	for argument in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % option):
			return argument.get_slice("=", 1)
	return ""
