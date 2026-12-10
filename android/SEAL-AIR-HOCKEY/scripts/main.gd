extends Control

const Arena = preload("res://scripts/arena.gd")
const ReplayViewer = preload("res://scripts/replay.gd")
const SAVE_PATH := "user://seal_air_hockey.cfg"

var selected_mode := "Classic Match"
var play_style := "Clean Play"
var opponent := "Computer"
var difficulty := "Professional"
var team_format := "2v2"
var target_score := 7
var sound_enabled := true
var haptics_enabled := true
var visual_theme := "Royal Gold"
var puck_skin := "Pearl"
var paddle_skin := "Classic"
var control_sensitivity := 1.0
var live_sensitivity := true
var stats := {"matches": 0, "wins": 0, "losses": 0, "goals_for": 0, "goals_against": 0, "best_streak": 0, "streak": 0, "cups": 0}
var tournament_round := 0
var tournament_wins := 0
var active_tournament := false
var network_lobby_visible := false
var network_status := "No room connected."
var ip_input: LineEdit
var last_replay: Array = []
var last_result_winner := "RED"
var last_result_for := 0
var last_result_against := 0

var gold := Color("#C7A56A")
var cream := Color("#E8E1D4")
var muted := Color("#A49B8D")
var panel := Color("#17191B")
var bg := Color("#090B0D")

func _ready() -> void:
	_load_data()
	NetworkManager.room_status_changed.connect(_on_network_status_changed)
	NetworkManager.roster_changed.connect(_on_network_roster_changed)
	NetworkManager.room_config_received.connect(_on_network_config_received)
	NetworkManager.match_start_received.connect(_on_network_match_start)
	show_home()

func _load_data() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	sound_enabled = cfg.get_value("settings", "sound", true)
	haptics_enabled = cfg.get_value("settings", "haptics", true)
	visual_theme = cfg.get_value("settings", "visual_theme", "Royal Gold")
	puck_skin = cfg.get_value("settings", "puck_skin", "Pearl")
	paddle_skin = cfg.get_value("settings", "paddle_skin", "Classic")
	control_sensitivity = cfg.get_value("settings", "control_sensitivity", 1.0)
	live_sensitivity = cfg.get_value("settings", "live_sensitivity", true)
	difficulty = cfg.get_value("settings", "difficulty", "Professional")
	for key in stats.keys():
		stats[key] = cfg.get_value("stats", key, stats[key])

func _save_data() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "sound", sound_enabled)
	cfg.set_value("settings", "haptics", haptics_enabled)
	cfg.set_value("settings", "visual_theme", visual_theme)
	cfg.set_value("settings", "puck_skin", puck_skin)
	cfg.set_value("settings", "paddle_skin", paddle_skin)
	cfg.set_value("settings", "control_sensitivity", control_sensitivity)
	cfg.set_value("settings", "live_sensitivity", live_sensitivity)
	cfg.set_value("settings", "difficulty", difficulty)
	for key in stats.keys():
		cfg.set_value("stats", key, stats[key])
	cfg.save(SAVE_PATH)

func _clear() -> void:
	for child in get_children():
		child.queue_free()

func _label(text: String, size: int, color: Color, parent: Control, centered := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _button(text: String, parent: Control, callback: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", cream if not primary else Color("#111111"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = gold if primary else panel
	normal.border_color = gold
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(12)
	normal.content_margin_left = 16
	normal.content_margin_right = 16
	b.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#D7B77D") if primary else Color("#242629")
	b.add_theme_stylebox_override("hover", hover)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _spacer() -> Control:
	var s := Control.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return s

func _layout(title: String) -> VBoxContainer:
	_clear()
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	add_child(root)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	_label("SEAL", 15, gold, content, true)
	_label(title, 29, cream, content, true)
	_label("LUXURY EDITION  •  AIR HOCKEY", 11, muted, content, true)
	return content

func show_home() -> void:
	var c := _layout("AIR HOCKEY")
	c.add_child(_spacer())
	_label("Precision. Control. Competition.", 16, muted, c, true)
	c.add_child(_spacer())
	_button("PLAY", c, show_modes, true)
	_button("PRACTICE ARENA", c, show_practice)
	_button("TOURNAMENT", c, begin_tournament)
	_button("PLAYER PROFILE & STATS", c, show_stats)
	_button("HOW TO PLAY", c, show_help)
	_button("SETTINGS", c, show_settings)
	c.add_child(_spacer())
	_label("BLACK  •  GOLD  •  PURE COMPETITION", 10, muted, c, true)

func show_modes() -> void:
	var c := _layout("CHOOSE YOUR GAME")
	for mode in ["Classic Match", "Arena Mode", "Two Players", "Team Battle"]:
		_button(mode, c, _choose_mode.bind(mode))
	_button("BACK", c, show_home)

func _choose_mode(mode: String) -> void:
	selected_mode = mode
	active_tournament = false
	show_options()

func show_options() -> void:
	var c := _layout(selected_mode.to_upper())
	_label("PLAY STYLE", 13, gold, c)
	_button("CLEAN PLAY  —  PURE SKILL", c, func(): _set_style("Clean Play"), play_style == "Clean Play")
	_button("CHALLENGE PLAY  —  ARENA OBSTACLES", c, func(): _set_style("Challenge Play"), play_style == "Challenge Play")
	_label("OPPONENT", 13, gold, c)
	_button("COMPUTER", c, func(): _set_opponent("Computer"), opponent == "Computer")
	if selected_mode != "Team Battle":
		_button("SAME PHONE  •  1v1", c, func(): _set_opponent("Same Phone"), opponent == "Same Phone")
	else:
		_button("TEAM FORMAT: " + team_format, c, _cycle_team_format)
		_button("SAME PHONE TEAM CONTROL", c, func(): _set_opponent("Same Phone"), opponent == "Same Phone")
	_label("AI LEVEL: " + difficulty.to_upper(), 12, muted, c)
	_button("CHANGE AI LEVEL", c, _cycle_difficulty)
	_button("FIRST TO " + str(target_score) + " GOALS", c, _cycle_target)
	_button("START MATCH", c, start_match, true)
	_button("LOCAL WI-FI MULTIPLAYER", c, show_network_setup)
	_button("BACK", c, show_modes)

func _set_style(value: String) -> void:
	play_style = value
	show_options()

func _set_opponent(value: String) -> void:
	opponent = value
	show_options()

func _cycle_difficulty() -> void:
	var levels := ["Beginner", "Advanced", "Professional", "Legend", "Impossible"]
	difficulty = levels[(levels.find(difficulty) + 1) % levels.size()]
	show_options()

func _cycle_target() -> void:
	var targets := [5, 7, 9, 11]
	target_score = targets[(targets.find(target_score) + 1) % targets.size()]
	show_options()

func _cycle_team_format() -> void:
	team_format = "2v1" if team_format == "2v2" else "2v2"
	show_options()

func start_match() -> void:
	if opponent == "Network":
		start_network_match(NetworkManager.is_host)
		return
	var arena = Arena.new()
	arena.mode_name = selected_mode
	arena.play_style = play_style
	arena.opponent = opponent
	arena.difficulty = difficulty
	arena.target_score = target_score
	arena.team_format = team_format
	arena.sound_enabled = sound_enabled
	arena.haptics_enabled = haptics_enabled
	arena.visual_theme = visual_theme
	arena.puck_skin = puck_skin
	arena.paddle_skin = paddle_skin
	arena.control_sensitivity = control_sensitivity
	arena.live_sensitivity = live_sensitivity
	arena.back_requested.connect(_on_arena_back)
	arena.match_finished.connect(_on_match_finished)
	_clear()
	add_child(arena)

func _on_arena_back() -> void:
	if opponent == "Network":
		_exit_network_room()
	elif selected_mode == "Practice":
		show_practice()
	else:
		show_options()

func _on_match_finished(winner: String, red: int, blue: int, replay: Array) -> void:
	var local_team := 1
	if opponent == "Network":
		local_team = NetworkManager.local_slot().x
	var local_won := winner == ("RED" if local_team == 1 else "BLUE")
	var goals_for := red if local_team == 1 else blue
	var goals_against := blue if local_team == 1 else red
	last_replay = replay
	last_result_winner = "RED" if local_won else "BLUE"
	last_result_for = goals_for
	last_result_against = goals_against
	stats["matches"] += 1
	stats["goals_for"] += goals_for
	stats["goals_against"] += goals_against
	if local_won:
		stats["wins"] += 1
		stats["streak"] += 1
		stats["best_streak"] = maxi(stats["best_streak"], stats["streak"])
		if active_tournament:
			tournament_wins += 1
			tournament_round += 1
	else:
		stats["losses"] += 1
		stats["streak"] = 0
		if active_tournament:
			active_tournament = false
	_save_data()
	show_result("RED" if local_won else "BLUE", goals_for, goals_against)

func show_result(winner: String, red: int, blue: int) -> void:
	var c := _layout("MATCH RESULT")
	c.add_child(_spacer())
	_label("VICTORY" if winner == "RED" else "MATCH LOST", 32, gold if winner == "RED" else cream, c, true)
	_label("YOU  " + str(red) + "   —   " + str(blue) + "  OPPONENT", 20, cream, c, true)
	if active_tournament:
		if tournament_round >= 3:
			_label("TOURNAMENT CHAMPION", 19, gold, c, true)
			stats["cups"] += 1
			_save_data()
			active_tournament = false
			tournament_round = 0
		else:
			_label("TOURNAMENT PROGRESS: " + str(tournament_round) + " / 3 WINS", 14, muted, c, true)
	c.add_child(_spacer())
	if not last_replay.is_empty():
		_button("WATCH MATCH REPLAY", c, show_replay)
	if active_tournament:
		_button("NEXT TOURNAMENT MATCH", c, start_match, true)
	if opponent == "Network":
		if NetworkManager.is_host:
			_button("HOST REMATCH", c, func(): start_network_match(true), true)
		else:
			_label("Waiting for the host to start the next match.", 13, muted, c, true)
		_button("DISCONNECT & MAIN MENU", c, _exit_network_room)
	else:
		_button("REMATCH", c, start_match)
		_button("MAIN MENU", c, show_home)

func show_replay() -> void:
	var viewer = ReplayViewer.new()
	viewer.frames = last_replay
	viewer.visual_theme = visual_theme
	viewer.puck_skin = puck_skin
	viewer.paddle_skin = paddle_skin
	viewer.back_requested.connect(_show_last_result)
	_clear()
	add_child(viewer)

func _show_last_result() -> void:
	show_result(last_result_winner, last_result_for, last_result_against)

func begin_tournament() -> void:
	active_tournament = true
	tournament_round = 0
	tournament_wins = 0
	selected_mode = "Tournament"
	play_style = "Clean Play"
	opponent = "Computer"
	show_tournament_intro()

func show_tournament_intro() -> void:
	var c := _layout("GOLD CUP")
	_label("Three consecutive matches. Win them all to claim the SEAL Gold Cup.", 16, cream, c, true)
	_label("Round " + str(tournament_round + 1) + " of 3", 14, muted, c, true)
	_button("START TOURNAMENT", c, start_match, true)
	_button("BACK", c, show_home)

func show_practice() -> void:
	var c := _layout("PRACTICE ARENA")
	_label("Train your control and puck timing without pressure. No score or match record is saved.", 15, cream, c)
	_button("FREE PRACTICE", c, func(): _start_practice(false), true)
	_button("CHALLENGE PRACTICE", c, func(): _start_practice(true))
	_button("BACK", c, show_home)

func _start_practice(challenge: bool) -> void:
	var arena = Arena.new()
	arena.mode_name = "Practice"
	arena.play_style = "Challenge Play" if challenge else "Clean Play"
	arena.opponent = "Same Phone"
	arena.practice_mode = true
	arena.target_score = 999
	arena.sound_enabled = sound_enabled
	arena.haptics_enabled = haptics_enabled
	arena.visual_theme = visual_theme
	arena.puck_skin = puck_skin
	arena.paddle_skin = paddle_skin
	arena.control_sensitivity = control_sensitivity
	arena.live_sensitivity = live_sensitivity
	arena.back_requested.connect(show_practice)
	_clear()
	add_child(arena)

func show_network_setup() -> void:
	network_lobby_visible = false
	var c := _layout("LOCAL WI-FI")
	_label("Connect every phone to the same hotspot. The host creates the room and shares the IP shown in the lobby; friends enter that IP to join. Internet access is not required.", 14, cream, c)
	_label("HOST ADDRESS", 12, gold, c)
	ip_input = LineEdit.new()
	ip_input.placeholder_text = "Host local IP, e.g. 192.168.43.1"
	ip_input.text = "192.168.43.1"
	ip_input.custom_minimum_size = Vector2(0, 50)
	c.add_child(ip_input)
	_button("CREATE ROOM", c, _create_network_room, true)
	_button("JOIN ROOM", c, _join_network_room)
	_label("Default room port: 24567", 12, muted, c, true)
	_button("BACK", c, show_options)

func _create_network_room() -> void:
	var max_clients := 1
	if selected_mode == "Team Battle":
		max_clients = 2 if team_format == "2v1" else 3
	var error := NetworkManager.host_room(24567, max_clients)
	if error == OK:
		opponent = "Network"
		NetworkManager.send_room_config(_current_network_config())
		show_network_lobby()

func _join_network_room() -> void:
	var address := "192.168.43.1"
	if is_instance_valid(ip_input) and not ip_input.text.strip_edges().is_empty():
		address = ip_input.text.strip_edges()
	var error := NetworkManager.join_room(address, 24567)
	if error == OK:
		opponent = "Network"
		show_network_lobby()

func _local_lan_ip() -> String:
	for address in IP.get_local_addresses():
		var value := str(address)
		if value.begins_with("192.168.") or value.begins_with("10.") or value.begins_with("172."):
			return value
	return "Check Wi-Fi details on this device"

func _current_network_config() -> Dictionary:
	return {
		"mode": selected_mode,
		"style": play_style,
		"team_format": team_format,
		"difficulty": difficulty,
		"target_score": target_score,
		"live_sensitivity": live_sensitivity,
		"control_sensitivity": control_sensitivity,
		"visual_theme": visual_theme,
		"puck_skin": puck_skin,
		"paddle_skin": paddle_skin,
		"sound_enabled": sound_enabled,
		"haptics_enabled": haptics_enabled
	}

func show_network_lobby() -> void:
	network_lobby_visible = true
	var c := _layout("ROOM LOBBY")
	_label(network_status, 13, gold, c, true)
	_label("CONNECTED PLAYERS", 12, muted, c)
	if NetworkManager.is_host:
		_label("HOST IP: " + _local_lan_ip(), 13, gold, c, true)
	for player_id in NetworkManager.connected_players.keys():
		_label(str(player_id) + "  •  " + str(NetworkManager.connected_players[player_id]), 14, cream, c)
	var needed := 2
	if selected_mode == "Team Battle":
		needed = 3 if team_format == "2v1" else 4
	_label("Players required: " + str(needed), 12, muted, c, true)
	if NetworkManager.is_host:
		var start_button := _button("START NETWORK MATCH", c, _host_start_network_match, true)
		start_button.disabled = NetworkManager.connected_players.size() < needed
	else:
		_label("Waiting for the host to start the match...", 14, cream, c, true)
	_button("LEAVE ROOM", c, _exit_network_room)

func _host_start_network_match() -> void:
	var needed := 2
	if selected_mode == "Team Battle":
		needed = 3 if team_format == "2v1" else 4
	if NetworkManager.connected_players.size() < needed:
		network_status = "Not enough players yet."
		show_network_lobby()
		return
	NetworkManager.send_room_config(_current_network_config())
	NetworkManager.start_remote_match()
	start_network_match(false)

func _on_network_status_changed(message: String) -> void:
	network_status = message
	if not network_lobby_visible and opponent == "Network" and (message.contains("host closed") or message.contains("Connection failed")):
		_exit_network_room()
		return
	if network_lobby_visible:
		show_network_lobby()

func _on_network_roster_changed(_players: Dictionary) -> void:
	if network_lobby_visible:
		show_network_lobby()

func _on_network_config_received(config: Dictionary) -> void:
	selected_mode = str(config.get("mode", "Classic Match"))
	play_style = str(config.get("style", "Clean Play"))
	team_format = str(config.get("team_format", "2v2"))
	difficulty = str(config.get("difficulty", "Professional"))
	target_score = int(config.get("target_score", 7))
	live_sensitivity = bool(config.get("live_sensitivity", true))
	control_sensitivity = float(config.get("control_sensitivity", 1.0))
	visual_theme = str(config.get("visual_theme", visual_theme))
	puck_skin = str(config.get("puck_skin", puck_skin))
	paddle_skin = str(config.get("paddle_skin", paddle_skin))
	sound_enabled = bool(config.get("sound_enabled", sound_enabled))
	haptics_enabled = bool(config.get("haptics_enabled", haptics_enabled))

func _on_network_match_start() -> void:
	if not NetworkManager.is_host:
		start_network_match(false)

func start_network_match(broadcast_start: bool) -> void:
	if broadcast_start:
		NetworkManager.send_room_config(_current_network_config())
		NetworkManager.start_remote_match()
	network_lobby_visible = false
	opponent = "Network"
	var arena = Arena.new()
	arena.mode_name = selected_mode
	arena.play_style = play_style
	arena.opponent = "Network"
	arena.difficulty = difficulty
	arena.target_score = target_score
	arena.team_format = team_format
	arena.sound_enabled = sound_enabled
	arena.haptics_enabled = haptics_enabled
	arena.visual_theme = visual_theme
	arena.puck_skin = puck_skin
	arena.paddle_skin = paddle_skin
	arena.control_sensitivity = control_sensitivity
	arena.live_sensitivity = live_sensitivity
	arena.back_requested.connect(_on_arena_back)
	arena.match_finished.connect(_on_match_finished)
	_clear()
	add_child(arena)

func _exit_network_room() -> void:
	network_lobby_visible = false
	NetworkManager.disconnect_room()
	opponent = "Computer"
	show_home()

func show_stats() -> void:
	var c := _layout("PLAYER PROFILE")
	var played: int = stats["matches"]
	var win_rate := 0.0 if played == 0 else float(stats["wins"]) * 100.0 / float(played)
	_label("SEAL PLAYER", 18, gold, c, true)
	_label("MATCHES PLAYED       " + str(stats["matches"]), 15, cream, c)
	_label("VICTORIES                    " + str(stats["wins"]), 15, cream, c)
	_label("DEFEATS                       " + str(stats["losses"]), 15, cream, c)
	_label("WIN RATE                     " + str(roundf(win_rate)) + "%", 15, cream, c)
	_label("GOALS SCORED             " + str(stats["goals_for"]), 15, cream, c)
	_label("GOALS CONCEDED       " + str(stats["goals_against"]), 15, cream, c)
	_label("BEST WIN STREAK         " + str(stats["best_streak"]), 15, cream, c)
	_label("GOLD CUPS WON           " + str(stats["cups"]), 15, cream, c)
	_label("ACHIEVEMENTS", 13, gold, c)
	_label(("UNLOCKED" if stats["wins"] >= 1 else "LOCKED") + "  •  FIRST VICTORY", 12, muted, c)
	_label(("UNLOCKED" if stats["wins"] >= 10 else "LOCKED") + "  •  TEN WINS", 12, muted, c)
	_label(("UNLOCKED" if stats["goals_for"] >= 50 else "LOCKED") + "  •  50 GOALS", 12, muted, c)
	_label(("UNLOCKED" if stats["best_streak"] >= 3 else "LOCKED") + "  •  THREE-MATCH STREAK", 12, muted, c)
	_button("BACK", c, show_home)

func show_help() -> void:
	var c := _layout("HOW TO PLAY")
	_label("Drag your striker to move it. Keep the puck away from your goal and send it into the opponent's goal.", 15, cream, c)
	_label("CLEAN PLAY is pure air hockey. CHALLENGE PLAY adds arena barriers, a second puck, and timed speed-surge events. In SAME PHONE mode, the lower half controls red and the upper half controls blue.", 14, muted, c)
	_label("TEAM BATTLE supports 2v2 or 2v1 on one device. On Wi-Fi, each phone controls one striker: three phones for 2v1 or four for 2v2. Blue-side phones rotate the table view.", 14, muted, c)
	_label("CHALLENGE PLAY adds a second puck and timed speed surges. Settings let you customize the table finish, striker and puck skins, control sensitivity, sound, and haptics.", 14, muted, c)
	_label("First player to the selected goal target wins.", 14, cream, c)
	_button("BACK", c, show_home)

func show_settings() -> void:
	var c := _layout("SETTINGS")
	_button("SOUND: " + ("ON" if sound_enabled else "OFF"), c, _toggle_sound)
	_button("HAPTICS: " + ("ON" if haptics_enabled else "OFF"), c, _toggle_haptics)
	_button("TABLE FINISH: " + visual_theme.to_upper(), c, _cycle_visual_theme)
	_button("PUCK SKIN: " + puck_skin.to_upper(), c, _cycle_puck_skin)
	_button("PADDLE SKIN: " + paddle_skin.to_upper(), c, _cycle_paddle_skin)
	_button("CONTROL SENSITIVITY: " + _sensitivity_name(), c, _cycle_control_sensitivity)
	_button("LIVE SENSITIVITY: " + ("ON" if live_sensitivity else "OFF"), c, _toggle_live_sensitivity)
	_label("LIVE ON moves the striker directly with your finger. OFF uses smooth movement.", 12, muted, c)
	_button("CHANGE AI LEVEL", c, _cycle_global_difficulty)
	_label("Settings and match statistics are saved on this device.", 13, muted, c)
	_button("BACK", c, show_home)

func _toggle_sound() -> void:
	sound_enabled = not sound_enabled
	_save_data()
	show_settings()

func _toggle_haptics() -> void:
	haptics_enabled = not haptics_enabled
	_save_data()
	show_settings()

func _sensitivity_name() -> String:
	if control_sensitivity < 0.9:
		return "LOW"
	if control_sensitivity > 1.1:
		return "HIGH"
	return "STANDARD"

func _cycle_control_sensitivity() -> void:
	var choices := [0.8, 1.0, 1.2]
	var current := choices.find(control_sensitivity)
	control_sensitivity = choices[(current + 1) % choices.size()]
	_save_data()
	show_settings()

func _toggle_live_sensitivity() -> void:
	live_sensitivity = not live_sensitivity
	_save_data()
	show_settings()

func _cycle_visual_theme() -> void:
	var choices := ["Royal Gold", "Platinum", "Copper"]
	visual_theme = choices[(choices.find(visual_theme) + 1) % choices.size()]
	_save_data()
	show_settings()

func _cycle_paddle_skin() -> void:
	var choices := ["Classic", "Double Ring", "Royal"]
	paddle_skin = choices[(choices.find(paddle_skin) + 1) % choices.size()]
	_save_data()
	show_settings()

func _cycle_puck_skin() -> void:
	var choices := ["Pearl", "Amber", "Onyx"]
	puck_skin = choices[(choices.find(puck_skin) + 1) % choices.size()]
	_save_data()
	show_settings()

func _cycle_global_difficulty() -> void:
	_cycle_difficulty()
	_save_data()
	show_settings()
