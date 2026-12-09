extends Node

signal room_status_changed(message: String)
signal roster_changed(players: Dictionary)
signal remote_input_received(peer_id: int, team: int, paddle_index: int, position: Vector2)
signal match_state_received(state: Dictionary)
signal room_config_received(config: Dictionary)
signal match_start_received

const DEFAULT_PORT := 24567
var is_host := false
var connected_players: Dictionary = {}
var room_config: Dictionary = {}
var last_error := ""

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func host_room(port: int = DEFAULT_PORT, max_clients: int = 3) -> Error:
	disconnect_room()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, max_clients)
	if error != OK:
		last_error = "Could not open the room on port " + str(port) + "."
		room_status_changed.emit(last_error)
		return error
	multiplayer.multiplayer_peer = peer
	is_host = true
	connected_players = {1: "Host"}
	room_status_changed.emit("Room created. Waiting for players on port " + str(port) + ".")
	roster_changed.emit(connected_players)
	return OK

func join_room(address: String, port: int = DEFAULT_PORT) -> Error:
	disconnect_room()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address.strip_edges(), port)
	if error != OK:
		last_error = "Could not connect to " + address + ". Check the host address and hotspot."
		room_status_changed.emit(last_error)
		return error
	multiplayer.multiplayer_peer = peer
	is_host = false
	connected_players.clear()
	room_status_changed.emit("Connecting to host...")
	return OK

func disconnect_room() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	is_host = false
	connected_players.clear()
	roster_changed.emit(connected_players)

func _on_peer_connected(peer_id: int) -> void:
	if is_host:
		room_status_changed.emit("A player connected. Waiting for their name...")

func _on_peer_disconnected(peer_id: int) -> void:
	connected_players.erase(peer_id)
	if is_host:
		_send_roster()
	room_status_changed.emit("A player left the room.")
	roster_changed.emit(connected_players)

func _on_connected_to_server() -> void:
	room_status_changed.emit("Connected. Registering player...")
	register_player.rpc_id(1, "SEAL PLAYER")

func _on_connection_failed() -> void:
	room_status_changed.emit("Connection failed. Check that both devices use the same hotspot and address.")
	disconnect_room()

func _on_server_disconnected() -> void:
	room_status_changed.emit("The host closed the room.")
	disconnect_room()

@rpc("any_peer", "reliable")
func register_player(player_name: String) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	connected_players[sender] = player_name.left(18)
	_send_roster()
	room_status_changed.emit("Player joined. " + str(connected_players.size()) + " connected.")

func _send_roster() -> void:
	roster_changed.emit(connected_players)
	receive_roster.rpc(connected_players)

@rpc("authority", "reliable")
func receive_roster(roster: Dictionary) -> void:
	connected_players = roster
	roster_changed.emit(connected_players)
	room_status_changed.emit("Connected players: " + str(connected_players.size()))

func local_slot() -> Vector2i:
	var peer_id := multiplayer.get_unique_id()
	if peer_id == 1:
		return Vector2i(1, 0)
	var ordered_ids: Array = connected_players.keys()
	ordered_ids.sort()
	var position := ordered_ids.find(peer_id)
	if position < 1:
		position = 1
	if position == 1:
		return Vector2i(0, 0)
	if position == 2:
		return Vector2i(1, 1)
	return Vector2i(0, 1)

func slot_for_peer(peer_id: int) -> Vector2i:
	if peer_id == 1:
		return Vector2i(1, 0)
	var ordered_ids: Array = connected_players.keys()
	ordered_ids.sort()
	var position := ordered_ids.find(peer_id)
	if position < 1:
		return Vector2i(-1, -1)
	if position == 1:
		return Vector2i(0, 0)
	if position == 2:
		return Vector2i(1, 1)
	return Vector2i(0, 1)

func send_paddle_input(team: int, paddle_index: int, position: Vector2) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	if is_host:
		remote_input_received.emit(1, team, paddle_index, position)
	else:
		submit_paddle_input.rpc_id(1, team, paddle_index, position)

@rpc("any_peer", "unreliable")
func submit_paddle_input(team: int, paddle_index: int, position: Vector2) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	remote_input_received.emit(sender, team, paddle_index, position)

func send_match_state(state: Dictionary) -> void:
	if is_host and multiplayer.multiplayer_peer != null:
		receive_match_state.rpc(state)

@rpc("authority", "unreliable")
func receive_match_state(state: Dictionary) -> void:
	match_state_received.emit(state)

func send_room_config(config: Dictionary) -> void:
	if is_host:
		room_config = config
		receive_room_config.rpc(config)

@rpc("authority", "reliable")
func receive_room_config(config: Dictionary) -> void:
	room_config = config
	room_config_received.emit(config)

func start_remote_match() -> void:
	if is_host:
		remote_start_match.rpc()

@rpc("authority", "reliable")
func remote_start_match() -> void:
	match_start_received.emit()

func is_connected_to_room() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
