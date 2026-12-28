class_name OnlineClient
extends Node
## WebSocket client for the chess server (see server/). JSON text frames.

signal message(d: Dictionary)
signal opened
signal closed

## Replaced in CI from the SERVER_URL repository variable when it is set.
const DEFAULT_URL := "wss://chess-server.ercse3661.workers.dev/ws"

static var saved_url := ""
var url := DEFAULT_URL
var token := ""
var wanted_name := "Player"
var wanted_avatar := 1
var wanted_country := ""
var wanted_photo := ""
var auto_reconnect := false
var _ws: WebSocketPeer
var _state := WebSocketPeer.STATE_CLOSED
var _retry := 0.0
var _ping := 0.0


func open_connection() -> void:
	_close_socket()
	_ws = WebSocketPeer.new()
	_ws.handshake_headers = PackedStringArray()
	if _ws.connect_to_url(url) != OK:
		_ws = null
		_schedule_retry()
		return
	_state = WebSocketPeer.STATE_CONNECTING


func close_connection() -> void:
	auto_reconnect = false
	_close_socket()


func is_open() -> bool:
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func send(d: Dictionary) -> void:
	if is_open():
		_ws.send_text(JSON.stringify(d))


func _close_socket() -> void:
	if _ws != null:
		_ws.close()
	_ws = null
	_state = WebSocketPeer.STATE_CLOSED


func _schedule_retry() -> void:
	if auto_reconnect:
		_retry = 2.0


func _process(delta: float) -> void:
	if _ws == null:
		if _retry > 0.0:
			_retry -= delta
			if _retry <= 0.0 and auto_reconnect:
				open_connection()
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if _state != WebSocketPeer.STATE_OPEN:
			_state = st
			send({"t": "hello", "token": token, "name": wanted_name})
			send({"t": "profile", "avatar": wanted_avatar, "country": wanted_country, "photo": wanted_photo})
			opened.emit()
		while _ws.get_available_packet_count() > 0:
			var txt := _ws.get_packet().get_string_from_utf8()
			var parsed = JSON.parse_string(txt)
			if parsed is Dictionary:
				message.emit(parsed)
		_ping += delta
		if _ping > 20.0:
			_ping = 0.0
			send({"t": "ping"})
	elif st == WebSocketPeer.STATE_CLOSED:
		var was_open := _state == WebSocketPeer.STATE_OPEN
		_ws = null
		_state = WebSocketPeer.STATE_CLOSED
		closed.emit()
		if was_open or auto_reconnect:
			_schedule_retry()
