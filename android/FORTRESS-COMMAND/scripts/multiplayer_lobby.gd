extends Control

signal match_start_requested(config: Dictionary)
signal lobby_closed

const Network = preload("res://scripts/network_manager.gd")
const PORT := 24567

var mode_option: OptionButton
var player_count: SpinBox
var team_gold: SpinBox
var join_ip: LineEdit
var team_option: OptionButton
var roster_label: Label
var address_label: Label
var status_label: Label
var start_button: Button
var host_button: Button
var join_button: Button
var copy_ip_button: Button
var settings_box: VBoxContainer
var is_room_host := false
var room_config: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	NetworkManager.connection_status_changed.connect(_on_status)
	NetworkManager.lobby_state_changed.connect(_on_lobby_state)
	NetworkManager.peer_joined.connect(_on_peer_changed)
	NetworkManager.peer_left.connect(_on_peer_changed)
	NetworkManager.action_requested.connect(_on_action_requested)
	NetworkManager.match_started.connect(_on_match_started)
	_refresh_roster()

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.025, 0.04, 0.05, 0.97)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 24
	scroll.offset_top = 18
	scroll.offset_right = -24
	scroll.offset_bottom = -18
	add_child(scroll)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(650, 0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _panel_style())
	scroll.add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	var title := Label.new()
	title.text = "LOCAL MULTIPLAYER • WI-FI HOTSPOT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 23)
	root.add_child(title)
	var info := Label.new()
	info.text = "Connect phones to the same hotspot. One phone hosts; others join using its local IP."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(info)

	settings_box = VBoxContainer.new()
	root.add_child(settings_box)
	settings_box.add_child(_make_label("HOST MATCH SETTINGS", 17))
	mode_option = OptionButton.new()
	mode_option.add_item("Skirmish vs Computer", 0)
	mode_option.add_item("Duel • 1 vs 1", 1)
	mode_option.add_item("Team Battle • 2 teams", 2)
	settings_box.add_child(_field_row("Match type", mode_option))
	player_count = SpinBox.new()
	player_count.min_value = 2
	player_count.max_value = 4
	player_count.step = 1
	player_count.value = 4
	settings_box.add_child(_field_row("Maximum human players", player_count))
	team_gold = SpinBox.new()
	team_gold.min_value = 500
	team_gold.max_value = 20000
	team_gold.step = 100
	team_gold.value = 2400
	settings_box.add_child(_field_row("Starting gold budget per team", team_gold))
	host_button = Button.new()
	host_button.text = "CREATE ROOM"
	host_button.pressed.connect(_on_host)
	settings_box.add_child(host_button)

	var join_row := HBoxContainer.new()
	join_ip = LineEdit.new()
	join_ip.placeholder_text = "Host local IP (e.g. 192.168.43.1)"
	join_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(join_ip)
	join_button = Button.new()
	join_button.text = "JOIN ROOM"
	join_button.pressed.connect(_on_join)
	join_row.add_child(join_button)
	root.add_child(join_row)

	address_label = _make_label("Host address: —", 15)
	root.add_child(address_label)
	copy_ip_button = Button.new()
	copy_ip_button.text = "COPY HOST IP"
	copy_ip_button.disabled = true
	copy_ip_button.pressed.connect(_copy_host_ip)
	root.add_child(copy_ip_button)
	var team_row := HBoxContainer.new()
	team_row.add_child(_make_label("Your team", 15))
	team_option = OptionButton.new()
	team_option.add_item("Team 1", 1)
	team_option.add_item("Team 2", 2)
	team_row.add_child(team_option)
	var team_button := Button.new()
	team_button.text = "SET TEAM"
	team_button.pressed.connect(_on_set_team)
	team_row.add_child(team_button)
	root.add_child(team_row)

	roster_label = _make_label("No room created or joined yet.", 15)
	roster_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(roster_label)
	start_button = Button.new()
	start_button.text = "START MATCH (HOST)"
	start_button.disabled = true
	start_button.pressed.connect(_on_start_match)
	root.add_child(start_button)
	status_label = _make_label("Ready. Host a room or join an existing one.", 14)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status_label)
	var close_button := Button.new()
	close_button.text = "CLOSE LOBBY"
	close_button.pressed.connect(_on_close)
	root.add_child(close_button)

func _field_row(caption: String, field: Control) -> Control:
	var row := HBoxContainer.new()
	var label := _make_label(caption, 14)
	label.custom_minimum_size.x = 235
	row.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	return row

func _make_label(value: String, size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	return label

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#14232b")
	style.border_color = Color("#38515d")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	return style

func _on_host() -> void:
	var result: Error = NetworkManager.host_game(PORT, int(player_count.value))
	if result != OK:
		return
	is_room_host = true
	room_config = {
		"mode": _selected_mode(),
		"max_players": int(player_count.value),
		"team_gold": int(team_gold.value),
		"port": PORT
	}
	NetworkManager.lobby_state = room_config.duplicate(true)
	NetworkManager.connected_players[1] = {"id": 1, "name": "Host", "team": 1, "ready": true}
	_publish_lobby()
	settings_box.visible = false
	host_button.disabled = true
	join_button.disabled = true
	address_label.text = "HOST IP: %s  •  PORT: %d" % [NetworkManager.get_local_ipv4(), PORT]
	copy_ip_button.disabled = false
	_refresh_roster()

func _on_join() -> void:
	var result: Error = NetworkManager.join_game(join_ip.text, PORT)
	if result == OK:
		is_room_host = false
		settings_box.visible = false
		host_button.disabled = true
		join_button.disabled = true
		status_label.text = "Joining room. Waiting for host settings..."

func _selected_mode() -> String:
	match mode_option.get_selected_id():
		0: return "VS_AI"
		1: return "DUEL"
		2: return "TEAMS"
	return "DUEL"

func _publish_lobby() -> void:
	var state := room_config.duplicate(true)
	var roster: Array = []
	for id in NetworkManager.connected_players.keys():
		roster.append(NetworkManager.connected_players[id].duplicate(true))
	roster.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) < int(b.id))
	state["players"] = roster
	state["host_id"] = 1
	state["started"] = false
	NetworkManager.set_lobby_state(state)
	_refresh_roster()

func _on_set_team() -> void:
	var team_id := team_option.get_selected_id()
	if NetworkManager.multiplayer.multiplayer_peer == null:
		status_label.text = "Create or join a room first."
		return
	if NetworkManager.is_host:
		_apply_team_choice(1, team_id)
	else:
		NetworkManager.request_action({"type": "choose_team", "team": team_id})
		status_label.text = "Team choice sent to host."

func _apply_team_choice(player_id: int, team_id: int) -> void:
	if not NetworkManager.connected_players.has(player_id):
		return
	var player: Dictionary = NetworkManager.connected_players[player_id]
	player.team = clampi(team_id, 1, 2)
	NetworkManager.connected_players[player_id] = player
	_publish_lobby()

func _on_action_requested(sender_id: int, action: Dictionary) -> void:
	if not NetworkManager.is_host or str(action.get("type", "")) != "choose_team":
		return
	_apply_team_choice(sender_id, int(action.get("team", 2)))

static func split_team_budget(roster: Array, budget: int) -> Array:
	var result: Array = roster.duplicate(true)
	var team_sizes: Dictionary = {}
	for player in result:
		var team_id := int(player.get("team", 1))
		team_sizes[team_id] = int(team_sizes.get(team_id, 0)) + 1
	for i in range(result.size()):
		var player: Dictionary = result[i]
		var divisor := maxi(1, int(team_sizes.get(int(player.get("team", 1)), 1)))
		player["starting_gold"] = int(floor(float(budget) / float(divisor)))
		player["mine_workers"] = 0
		result[i] = player
	return result

func _on_start_match() -> void:
	if not NetworkManager.is_host:
		return
	var match_mode := str(room_config.get("mode", "DUEL"))
	var roster: Array = []
	for id in NetworkManager.connected_players.keys():
		roster.append(NetworkManager.connected_players[id].duplicate(true))
	roster.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) < int(b.id))
	if match_mode == "VS_AI":
		if roster.is_empty():
			return
		for i in range(roster.size()):
			roster[i].team = 1
		roster.append({"id": -1, "name": "Computer", "team": 2, "ready": true, "is_ai": true})
	elif roster.size() < 2:
		status_label.text = "At least two human players are required for this match type."
		return
	if match_mode == "DUEL":
		if roster.size() != 2:
			status_label.text = "Duel is exactly 1 vs 1. Set maximum human players to 2."
			return
		roster[0].team = 1
		roster[1].team = 2
	elif match_mode == "TEAMS":
		var has_team_one := false
		var has_team_two := false
		for i in range(roster.size()):
			roster[i].team = 1 if int(roster[i].team) <= 1 else 2
			has_team_one = has_team_one or int(roster[i].team) == 1
			has_team_two = has_team_two or int(roster[i].team) == 2
		if not has_team_one or not has_team_two:
			status_label.text = "Team Battle needs at least one player on each team."
			return
	roster = split_team_budget(roster, int(room_config.team_gold))
	var config := {
		"mode": match_mode,
		"team_gold_budget": int(room_config.team_gold),
		"players": roster,
		"max_players": int(room_config.max_players),
		"host_id": 1,
		"seed": Time.get_ticks_msec()
	}
	NetworkManager.broadcast_match_start(config)

func _on_match_started(config: Dictionary) -> void:
	match_start_requested.emit(config)
	queue_free()

func _on_lobby_state(state: Dictionary) -> void:
	if state.has("mode"):
		room_config = state.duplicate(true)
		address_label.text = "Connected to host • %s" % str(room_config.get("mode", "MATCH"))
		settings_box.visible = false
		start_button.disabled = true
		_refresh_roster()

func _on_peer_changed(_peer_id: int) -> void:
	if NetworkManager.is_host:
		_publish_lobby()
	else:
		_refresh_roster()

func _refresh_roster() -> void:
	var players: Array = []
	if NetworkManager.is_host:
		for id in NetworkManager.connected_players.keys():
			players.append(NetworkManager.connected_players[id])
	else:
		players = NetworkManager.lobby_state.get("players", [])
	var lines: Array[String] = ["ROOM PLAYERS (%d)" % players.size()]
	for player in players:
		lines.append("• %s  |  Team %d  |  ID %d" % [str(player.get("name", "Player")), int(player.get("team", 1)), int(player.get("id", 0))])
	roster_label.text = "\n".join(lines)
	start_button.disabled = not NetworkManager.is_host or players.is_empty()

func _on_status(message: String) -> void:
	status_label.text = message
	if NetworkManager.is_host:
		address_label.text = "HOST IP: %s  •  PORT: %d" % [NetworkManager.get_local_ipv4(), PORT]
		copy_ip_button.disabled = false
	_refresh_roster()

func _copy_host_ip() -> void:
	if not NetworkManager.is_host:
		return
	DisplayServer.clipboard_set(NetworkManager.get_local_ipv4())
	status_label.text = "Host IP copied. Share it with players on the same hotspot."

func _on_close() -> void:
	NetworkManager.close_session()
	lobby_closed.emit()
	queue_free()
