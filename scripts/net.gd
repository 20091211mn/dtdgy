extends Node
## Autoload "Net": one small message API on top of two transports.
##   LAN       -> Godot high-level multiplayer (ENet) + UDP broadcast discovery.
##   Bluetooth -> Android plugin "ChessBluetooth" (RFCOMM). Godot has no built-in
##                Bluetooth, see android/ChessBluetooth for the plugin source.
## Both transports exchange JSON dictionaries, handled in the same way.

signal connected
signal disconnected
signal message(d: Dictionary)
signal hosts_changed
signal connect_failed(reason: String)

const PORT := 24777
const DISCOVERY_PORT := 24778
const BT_SINGLETON := "ChessBluetooth"

enum Mode { NONE, LAN, BLUETOOTH }

var mode: Mode = Mode.NONE
var is_host := false
var player_name := "Player"
## ip -> {"name": String, "seen": float}
var found_hosts := {}
## LAN host: the player's peer id (0 = none yet) and the spectators' ids.
var player_peer := 0
var spec_peers: Array = []

var _udp_send: PacketPeerUDP
var _udp_listen: PacketPeerUDP
var _broadcast_timer := 0.0
var _bt: Object = null


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_lan_connected)
	multiplayer.connection_failed.connect(func(): connect_failed.emit("Could not reach the host"))
	multiplayer.peer_connected.connect(_on_lan_peer_connected)
	multiplayer.peer_disconnected.connect(_on_lan_peer_left)
	multiplayer.server_disconnected.connect(_lost)
	if Engine.has_singleton(BT_SINGLETON):
		_bt = Engine.get_singleton(BT_SINGLETON)
		_bt.connect("bt_connected", _on_bt_connected)
		_bt.connect("bt_disconnected", _lost)
		_bt.connect("bt_message", _on_bt_message)
		_bt.connect("bt_error", func(e): connect_failed.emit(str(e)))


func _process(delta: float) -> void:
	if _udp_send != null:
		_broadcast_timer += delta
		if _broadcast_timer >= 1.0:
			_broadcast_timer = 0.0
			var pkt := JSON.stringify({"game": "dtdgy-chess", "name": player_name, "port": PORT, "live": player_peer != 0})
			_udp_send.put_packet(pkt.to_utf8_buffer())
	if _udp_listen != null:
		while _udp_listen.get_available_packet_count() > 0:
			var ip := _udp_listen.get_packet_ip()
			var txt := _udp_listen.get_packet().get_string_from_utf8()
			var d = JSON.parse_string(txt)
			if d is Dictionary and d.get("game", "") == "dtdgy-chess":
				found_hosts[ip] = {"name": str(d.get("name", "?")), "seen": Time.get_ticks_msec() / 1000.0, "live": bool(d.get("live", false))}
				hosts_changed.emit()
		var now := Time.get_ticks_msec() / 1000.0
		var stale: Array = []
		for ip in found_hosts:
			if now - float(found_hosts[ip]["seen"]) > 4.0:
				stale.append(ip)
		if not stale.is_empty():
			for ip in stale:
				found_hosts.erase(ip)
			hosts_changed.emit()


# ---------------------------------------------------------------- LAN

static func local_ips() -> PackedStringArray:
	var res := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			res.append(a)
	return res


func host_lan() -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 12)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.LAN
	is_host = true
	player_peer = 0
	spec_peers.clear()
	_udp_send = PacketPeerUDP.new()
	_udp_send.set_broadcast_enabled(true)
	_udp_send.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	return OK


func join_lan(ip: String) -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip.strip_edges(), PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.LAN
	is_host = false
	return OK


func start_discovery() -> void:
	stop_discovery()
	_udp_listen = PacketPeerUDP.new()
	_udp_listen.set_broadcast_enabled(true)
	if _udp_listen.bind(DISCOVERY_PORT) != OK:
		_udp_listen = null


func stop_discovery() -> void:
	if _udp_listen != null:
		_udp_listen.close()
		_udp_listen = null
	found_hosts.clear()


func _on_lan_peer_connected(id: int) -> void:
	# Host side: the first peer is the opponent; later ones may ask to watch.
	# Advertising continues so spectators can find the game.
	if is_host and player_peer == 0:
		player_peer = id
		connected.emit()


func _on_lan_peer_left(id: int) -> void:
	if id == player_peer:
		player_peer = 0
		_lost()
	else:
		spec_peers.erase(id)


func add_spectator(id: int) -> void:
	if id != player_peer and not spec_peers.has(id):
		spec_peers.append(id)


func send_to(id: int, d: Dictionary) -> void:
	if mode == Mode.LAN and multiplayer.multiplayer_peer != null:
		_rpc_msg.rpc_id(id, JSON.stringify(d))


func send_spec(d: Dictionary) -> void:
	for id in spec_peers:
		send_to(id, d)


func _on_lan_connected() -> void:
	# Guest side.
	connected.emit()


func _stop_broadcast() -> void:
	if _udp_send != null:
		_udp_send.close()
		_udp_send = null


@rpc("any_peer", "call_remote", "reliable")
func _rpc_msg(json: String) -> void:
	_deliver(json, multiplayer.get_remote_sender_id())


# ---------------------------------------------------------------- Bluetooth

func bluetooth_available() -> bool:
	return _bt != null and bool(_bt.call("is_supported"))


## Path of the Stockfish binary bundled in the Android APK ("" elsewhere).
func engine_path() -> String:
	if _bt == null:
		return ""
	return str(_bt.call("engine_path"))


func bluetooth_plugin_loaded() -> bool:
	return _bt != null


func bluetooth_request_enable() -> void:
	if _bt != null:
		_bt.call("request_enable")


## Array of "Name|AA:BB:CC:DD:EE:FF" strings of already paired devices.
func bluetooth_paired_devices() -> Array:
	if _bt == null:
		return []
	return Array(_bt.call("list_paired"))


func host_bluetooth() -> Error:
	if not bluetooth_available():
		return ERR_UNAVAILABLE
	close()
	mode = Mode.BLUETOOTH
	is_host = true
	_bt.call("start_host")
	return OK


func join_bluetooth(address: String) -> Error:
	if not bluetooth_available():
		return ERR_UNAVAILABLE
	close()
	mode = Mode.BLUETOOTH
	is_host = false
	_bt.call("connect_to", address)
	return OK


func _on_bt_connected(_name: String) -> void:
	connected.emit()


func _on_bt_message(json: String) -> void:
	_deliver(json)


# ---------------------------------------------------------------- common

func send(d: Dictionary) -> void:
	var json := JSON.stringify(d)
	match mode:
		Mode.LAN:
			if multiplayer.multiplayer_peer != null and multiplayer.get_peers().size() > 0:
				if is_host:
					if player_peer != 0:
						_rpc_msg.rpc_id(player_peer, json)
				else:
					_rpc_msg.rpc(json)
		Mode.BLUETOOTH:
			if _bt != null:
				_bt.call("send", json)


func _deliver(json: String, from: int = 0) -> void:
	var d = JSON.parse_string(json)
	if d is Dictionary:
		d["_from"] = from
		message.emit(d)


func _lost() -> void:
	if mode != Mode.NONE:
		disconnected.emit()


func close() -> void:
	var old := mode
	mode = Mode.NONE  # set first so disconnect callbacks stay silent
	is_host = false
	player_peer = 0
	spec_peers.clear()
	_stop_broadcast()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	if _bt != null and old == Mode.BLUETOOTH:
		_bt.call("stop")
