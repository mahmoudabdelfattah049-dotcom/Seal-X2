extends Node

const MatchRules = preload("res://scripts/match_rules.gd")

signal connection_status_changed(message: String)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal packet_received(sender_id: int, packet: Dictionary)
signal lobby_updated(lobby: Dictionary)
signal match_started(config: Dictionary)
signal state_received(state: Dictionary)

const DEFAULT_PORT := 24567
const MAX_PLAYERS := 4
const MIN_STARTING_GOLD := 500
const MAX_STARTING_GOLD := 20000

var peer: ENetMultiplayerPeer
var is_host := false
var local_name := "Commander"
var local_team := 1
var lobby_mode := "PVP"
var starting_gold_per_team := 900
var players: Dictionary = {}
var match_running := false
var _signals_bound := false

func _ready() -> void:
	_bind_multiplayer_signals()

func _bind_multiplayer_signals() -> void:
	if _signals_bound:
		return
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)
	_signals_bound = true

func host_game(port: int = DEFAULT_PORT, max_players: int = MAX_PLAYERS, player_name: String = "Host") -> Error:
	close_session()
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_server(port, clampi(max_players, 2, MAX_PLAYERS) - 1)
	if result != OK:
		peer = null
		connection_status_changed.emit("Could not create hotspot room (%s)." % error_string(result))
		return result
	multiplayer.multiplayer_peer = peer
	is_host = true
	match_running = false
	local_name = _clean_name(player_name)
	local_team = 1
	players.clear()
	players[1] = _make_player(1, local_name, local_team, false)
	_publish_lobby()
	connection_status_changed.emit("Room created. Other phones can join using the host's hotspot IP.")
	return OK

func join_game(host_ip: String, port: int = DEFAULT_PORT, player_name: String = "Commander") -> Error:
	close_session()
	var address := host_ip.strip_edges()
	if address.is_empty() or not address.is_valid_ip_address():
		connection_status_changed.emit("Enter a valid IPv4 address from the host phone.")
		return ERR_INVALID_PARAMETER
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_client(address, port)
	if result != OK:
		peer = null
		connection_status_changed.emit("Could not join room (%s)." % error_string(result))
		return result
	multiplayer.multiplayer_peer = peer
	is_host = false
	match_running = false
	local_name = _clean_name(player_name)
	connection_status_changed.emit("Connecting to host hotspot...")
	return OK

func close_session() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	peer = null
	is_host = false
	match_running = false
	players.clear()

func set_local_profile(player_name: String, team_id: int) -> void:
	local_name = _clean_name(player_name)
	local_team = clampi(team_id, 1, MAX_PLAYERS)
	if is_host:
		players[1] = _make_player(1, local_name, local_team, false)
		_publish_lobby()
	elif multiplayer.multiplayer_peer != null:
		_receive_packet.rpc_id(1, {"type":"profile", "name":local_name, "team":local_team})

func configure_lobby(mode: String, team_gold: int) -> void:
	if not is_host or match_running:
		return
	lobby_mode = "AI" if mode == "AI" else "PVP"
	starting_gold_per_team = clampi(team_gold, MIN_STARTING_GOLD, MAX_STARTING_GOLD)
	_publish_lobby()

func start_match() -> Error:
	if not is_host or match_running:
		return ERR_UNAUTHORIZED
	if lobby_mode == "PVP" and players.size() < 2:
		connection_status_changed.emit("PvP needs at least two connected players.")
		return ERR_INVALID_PARAMETER
	if lobby_mode == "AI" and players.size() != 1:
		connection_status_changed.emit("Vs Computer is a solo room. Host alone, then start.")
		return ERR_INVALID_PARAMETER
	var roster: Array[Dictionary] = []
	for raw_id in players.keys():
		roster.append(players[raw_id].duplicate(true))
	if lobby_mode == "AI":
		var human_team := int(roster[0].team)
		var bot_team := 2 if human_team == 1 else 1 if human_team == 2 else 4 if human_team == 3 else 3
		roster.append(_make_player(-1, "CPU Commander", bot_team, true))
	var distinct_teams: Dictionary = {}
	for player in roster:
		distinct_teams[int(player.team)] = true
	if lobby_mode == "PVP" and distinct_teams.size() < 2:
		connection_status_changed.emit("Choose at least two different teams before starting.")
		return ERR_INVALID_PARAMETER
	var team_members: Dictionary = {}
	for player in roster:
		var team_id := int(player.team)
		if not team_members.has(team_id):
			team_members[team_id] = []
		team_members[team_id].append(int(player.id))
	var team_allocations: Dictionary = {}
	var allocations: Dictionary = {}
	for team_key in team_members.keys():
		team_allocations[int(team_key)] = starting_gold_per_team
		var team_shares: Dictionary = MatchRules.split_team_gold(starting_gold_per_team, team_members[team_key])
		for player_id in team_shares.keys():
			allocations[int(player_id)] = int(team_shares[player_id])
	for i in range(roster.size()):
		roster[i].starting_gold = int(allocations.get(int(roster[i].id), 0))
	var config := {"mode":lobby_mode, "players":roster, "team_gold":team_allocations, "port":DEFAULT_PORT}
	match_running = true
	match_started.emit(config)
	_broadcast_packet({"type":"match_started", "config":config})
	connection_status_changed.emit("Match started. Team funds were divided evenly among teammates.")
	return OK

func send_action(action: Dictionary) -> void:
	if multiplayer.multiplayer_peer == null or not match_running:
		return
	if is_host:
		packet_received.emit(1, {"type":"action", "action":action})
	else:
		_receive_packet.rpc_id(1, {"type":"action", "action":action})

func broadcast_state(state: Dictionary) -> void:
	if not is_host or not match_running:
		return
	state_received.emit(state)
	_broadcast_packet({"type":"state", "state":state})

func broadcast_event(event: Dictionary) -> void:
	if not is_host or not match_running:
		return
	_broadcast_packet({"type":"event", "event":event})

func get_lobby_snapshot() -> Dictionary:
	var roster: Array[Dictionary] = []
	for raw_id in players.keys():
		roster.append(players[raw_id].duplicate(true))
	roster.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) < int(b.id))
	return {"host":1, "mode":lobby_mode, "starting_gold":starting_gold_per_team, "players":roster, "max_players":MAX_PLAYERS}

func get_local_addresses() -> PackedStringArray:
	var result := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.contains(":") or address.begins_with("127.") or address.begins_with("169.254."):
			continue
		if not result.has(address):
			result.append(address)
	return result

func _make_player(id: int, player_name: String, team_id: int, is_ai: bool) -> Dictionary:
	return {"id":id, "name":_clean_name(player_name), "team":clampi(team_id, 1, MAX_PLAYERS), "is_ai":is_ai, "starting_gold":0}

func _clean_name(value: String) -> String:
	var cleaned := value.strip_edges()
	if cleaned.is_empty():
		cleaned = "Commander"
	return cleaned.substr(0, 18)

func _publish_lobby() -> void:
	var snapshot := get_lobby_snapshot()
	lobby_updated.emit(snapshot)
	_broadcast_packet({"type":"lobby", "lobby":snapshot})

func _broadcast_packet(packet: Dictionary) -> void:
	if not is_host or multiplayer.multiplayer_peer == null:
		return
	for peer_id in multiplayer.get_peers():
		_deliver_packet.rpc_id(int(peer_id), packet)

@rpc("any_peer", "call_remote", "reliable")
func _receive_packet(packet: Dictionary) -> void:
	if not is_host or multiplayer.multiplayer_peer == null:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1:
		return
	if not players.has(sender):
		if match_running or players.size() >= MAX_PLAYERS:
			return
		players[sender] = _make_player(sender, "Player %d" % sender, 2, false)
	var packet_type := str(packet.get("type", ""))
	if packet_type == "profile" and not match_running:
		var team_id := clampi(int(packet.get("team", 1)), 1, MAX_PLAYERS)
		players[sender] = _make_player(sender, str(packet.get("name", "Commander")), team_id, false)
		_publish_lobby()
	elif packet_type == "action" and match_running:
		packet_received.emit(sender, packet)
	elif packet_type == "ping":
		_deliver_packet.rpc_id(sender, {"type":"pong"})

@rpc("authority", "call_remote", "reliable")
func _deliver_packet(packet: Dictionary) -> void:
	var packet_type := str(packet.get("type", ""))
	if packet_type == "lobby":
		lobby_updated.emit(packet.get("lobby", {}))
	elif packet_type == "match_started":
		match_running = true
		match_started.emit(packet.get("config", {}))
	elif packet_type == "state":
		state_received.emit(packet.get("state", {}))
	elif packet_type == "event":
		packet_received.emit(1, packet.get("event", {}))
	elif packet_type == "pong":
		connection_status_changed.emit("Connected to host. Link is responding.")

func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	if match_running or players.size() >= MAX_PLAYERS:
		if multiplayer.multiplayer_peer != null:
			multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	players[id] = _make_player(id, "Player %d" % id, mini(2, id), false)
	peer_joined.emit(id)
	_publish_lobby()
	connection_status_changed.emit("Player %d joined the room." % id)

func _on_peer_disconnected(id: int) -> void:
	if is_host:
		players.erase(id)
		_publish_lobby()
	peer_left.emit(id)
	connection_status_changed.emit("Player %d disconnected." % id)

func _on_connected() -> void:
	connection_status_changed.emit("Connected. Selecting a team...")
	_receive_packet.rpc_id(1, {"type":"profile", "name":local_name, "team":local_team})
	_receive_packet.rpc_id(1, {"type":"ping"})

func _on_connection_failed() -> void:
	connection_status_changed.emit("Connection failed. Check the hotspot, IP address and that both phones are on the same Wi-Fi network.")
	close_session()

func _on_server_disconnected() -> void:
	close_session()
	connection_status_changed.emit("Host disconnected. The local match has ended.")
