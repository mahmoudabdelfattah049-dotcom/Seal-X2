extends Node

signal connection_status_changed(message: String)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal packet_received(sender_id: int, packet: Dictionary)

const DEFAULT_PORT := 24567
const MAX_PLAYERS := 4

var peer: ENetMultiplayerPeer
var is_host := false

func host_game(port: int = DEFAULT_PORT, max_players: int = MAX_PLAYERS) -> Error:
	close_session()
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_server(port, max_players - 1)
	if result != OK:
		connection_status_changed.emit("Could not host room (%s)." % error_string(result))
		return result
	is_host = true
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	connection_status_changed.emit("Room created. Share the host phone's local IP.")
	return OK

func join_game(host_ip: String, port: int = DEFAULT_PORT) -> Error:
	close_session()
	if host_ip.strip_edges().is_empty():
		connection_status_changed.emit("Enter the host's local Wi-Fi IP address.")
		return ERR_INVALID_PARAMETER
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_client(host_ip.strip_edges(), port)
	if result != OK:
		connection_status_changed.emit("Could not join room (%s)." % error_string(result))
		return result
	is_host = false
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	connection_status_changed.emit("Connecting to host...")
	return OK

func send_packet(packet: Dictionary) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	_receive_packet.rpc_id(1, packet)

@rpc("any_peer", "call_remote", "reliable")
func _receive_packet(packet: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	packet_received.emit(sender, packet)

func close_session() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	peer = null
	is_host = false

func _on_peer_connected(id: int) -> void:
	peer_joined.emit(id)
	connection_status_changed.emit("Player %d joined." % id)

func _on_peer_disconnected(id: int) -> void:
	peer_left.emit(id)
	connection_status_changed.emit("Player %d left." % id)

func _on_connected() -> void:
	connection_status_changed.emit("Connected to host.")

func _on_connection_failed() -> void:
	connection_status_changed.emit("Connection failed. Check hotspot and host IP.")

func _on_server_disconnected() -> void:
	connection_status_changed.emit("Host disconnected.")
	close_session()
