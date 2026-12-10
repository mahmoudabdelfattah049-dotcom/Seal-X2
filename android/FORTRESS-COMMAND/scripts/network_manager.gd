extends Node

signal connection_status_changed(message: String)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal packet_received(sender_id: int, packet: Dictionary)
signal lobby_state_changed(state: Dictionary)
signal match_started(config: Dictionary)
signal match_snapshot_received(snapshot: Dictionary)
signal action_requested(sender_id: int, action: Dictionary)
signal action_result_received(success: bool, message: String)

const DEFAULT_PORT := 24567
const MAX_PLAYERS := 4

var peer: ENetMultiplayerPeer
var is_host := false
var room_locked := false
var lobby_state: Dictionary = {}
var connected_players: Dictionary = {}
var last_error := ""

func host_game(port: int = DEFAULT_PORT, max_players: int = MAX_PLAYERS) -> Error:
	close_session()
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_server(port, clampi(max_players, 2, MAX_PLAYERS) - 1)
	if result != OK:
		last_error = "Could not host room (%s)." % error_string(result)
		connection_status_changed.emit(last_error)
		return result
	is_host = true
	room_locked = false
	multiplayer.multiplayer_peer = peer
	_connect_host_signals()
	connected_players = {1: {"id": 1, "name": "Host", "team": 1, "ready": true}}
	lobby_state = {"players": connected_players, "host_id": 1, "started": false}
	connection_status_changed.emit("Room created. Host IP: %s" % get_local_ipv4())
	return OK

func join_game(host_ip: String, port: int = DEFAULT_PORT) -> Error:
	close_session()
	if host_ip.strip_edges().is_empty():
		last_error = "Enter the host's local Wi-Fi IP address."
		connection_status_changed.emit(last_error)
		return ERR_INVALID_PARAMETER
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_client(host_ip.strip_edges(), port)
	if result != OK:
		last_error = "Could not join room (%s)." % error_string(result)
		connection_status_changed.emit(last_error)
		return result
	is_host = false
	multiplayer.multiplayer_peer = peer
	_connect_client_signals()
	connection_status_changed.emit("Connecting to host...")
	return OK

func _connect_host_signals() -> void:
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)

func _connect_client_signals() -> void:
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)

func get_local_ipv4() -> String:
	for address in IP.get_local_addresses():
		if address.contains(":") or address == "127.0.0.1" or address.begins_with("169.254."):
			continue
		if address.begins_with("192.168.") or address.begins_with("10.") or address.begins_with("172."):
			return address
	return "Check phone Wi-Fi details"

func set_lobby_state(state: Dictionary) -> void:
	if not is_host:
		return
	lobby_state = state.duplicate(true)
	_receive_lobby_state.rpc(lobby_state)
	lobby_state_changed.emit(lobby_state)

func broadcast_match_start(config: Dictionary) -> void:
	if not is_host:
		return
	room_locked = true
	_receive_match_start.rpc(config)
	match_started.emit(config)

func request_action(action: Dictionary) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	if is_host:
		action_requested.emit(1, action)
	else:
		_receive_action.rpc_id(1, action)

func broadcast_snapshot(snapshot: Dictionary) -> void:
	if not is_host:
		return
	_receive_snapshot.rpc(snapshot)

func send_action_result(peer_id: int, success: bool, message: String) -> void:
	if not is_host:
		return
	if peer_id == 1:
		action_result_received.emit(success, message)
	else:
		_receive_action_result.rpc_id(peer_id, success, message)

func send_packet(packet: Dictionary) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	if is_host:
		packet_received.emit(1, packet)
	else:
		_receive_packet.rpc_id(1, packet)

func close_session() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	peer = null
	is_host = false
	room_locked = false
	connected_players.clear()
	lobby_state.clear()

@rpc("any_peer", "call_remote", "reliable")
func _receive_packet(packet: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	packet_received.emit(sender, packet)

@rpc("any_peer", "call_remote", "reliable")
func _receive_action(action: Dictionary) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	action_requested.emit(sender, action)

@rpc("authority", "call_remote", "reliable")
func _receive_lobby_state(state: Dictionary) -> void:
	lobby_state = state.duplicate(true)
	lobby_state_changed.emit(lobby_state)

@rpc("authority", "call_remote", "reliable")
func _receive_match_start(config: Dictionary) -> void:
	match_started.emit(config)

@rpc("authority", "call_remote", "reliable")
func _receive_action_result(success: bool, message: String) -> void:
	action_result_received.emit(success, message)

@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_snapshot(snapshot: Dictionary) -> void:
	match_snapshot_received.emit(snapshot)

func _on_peer_connected(id: int) -> void:
	if room_locked:
		if multiplayer.multiplayer_peer != null:
			multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	connected_players[id] = {"id": id, "name": "Player %d" % id, "team": 2, "ready": false}
	peer_joined.emit(id)
	connection_status_changed.emit("Player %d connected." % id)

func _on_peer_disconnected(id: int) -> void:
	connected_players.erase(id)
	peer_left.emit(id)
	connection_status_changed.emit("Player %d left the room." % id)

func _on_connected() -> void:
	connection_status_changed.emit("Connected to host. Waiting for lobby data.")

func _on_connection_failed() -> void:
	connection_status_changed.emit("Connection failed. Check that both phones are on the same hotspot and verify the host IP.")

func _on_server_disconnected() -> void:
	connection_status_changed.emit("Host disconnected. Match ended.")
	close_session()
