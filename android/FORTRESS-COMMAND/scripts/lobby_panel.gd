extends PanelContainer

signal host_requested(player_name: String)
signal join_requested(host_ip: String, player_name: String)
signal start_requested()
signal profile_changed(player_name: String, team_id: int)
signal settings_changed(mode: String, starting_gold: int)
signal close_requested()
signal leave_requested()

var name_input: LineEdit
var ip_input: LineEdit
var team_option: OptionButton
var mode_option: OptionButton
var gold_input: SpinBox
var status_label: Label
var addresses_label: Label
var players_label: Label
var host_button: Button
var join_button: Button
var start_button: Button
var apply_button: Button
var leave_button: Button

func _ready() -> void:
	_build()

func _build() -> void:
	custom_minimum_size = Vector2(400, 330)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 9)
	scroll.add_child(outer)
	var title := Label.new()
	title.text = "LOCAL HOTSPOT MATCH"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	outer.add_child(title)
	var help := Label.new()
	help.text = "Host turns on a phone hotspot. Everyone joins the same Wi-Fi."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(help)
	name_input = LineEdit.new()
	name_input.placeholder_text = "Commander name"
	name_input.text = "Commander"
	outer.add_child(name_input)
	var team_row := HBoxContainer.new()
	outer.add_child(team_row)
	var team_label := Label.new()
	team_label.text = "Your team"
	team_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	team_row.add_child(team_label)
	team_option = OptionButton.new()
	for team_id in range(1, 5):
		team_option.add_item("Team %d" % team_id, team_id)
	team_option.item_selected.connect(_on_team_selected)
	team_row.add_child(team_option)
	var mode_row := HBoxContainer.new()
	outer.add_child(mode_row)
	var mode_label := Label.new()
	mode_label.text = "Match type"
	mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(mode_label)
	mode_option = OptionButton.new()
	mode_option.add_item("Vs Computer", 0)
	mode_option.add_item("Player vs Player", 1)
	mode_option.item_selected.connect(_on_mode_selected)
	mode_row.add_child(mode_option)
	var gold_row := HBoxContainer.new()
	outer.add_child(gold_row)
	var gold_label := Label.new()
	gold_label.text = "Starting gold per team"
	gold_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gold_row.add_child(gold_label)
	gold_input = SpinBox.new()
	gold_input.min_value = 500
	gold_input.max_value = 20000
	gold_input.step = 100
	gold_input.value = 900
	gold_input.custom_minimum_size.x = 120
	gold_input.value_changed.connect(_on_gold_changed)
	gold_row.add_child(gold_input)
	apply_button = Button.new()
	apply_button.text = "APPLY NAME & TEAM"
	apply_button.pressed.connect(_apply_profile)
	outer.add_child(apply_button)
	var ip_row := HBoxContainer.new()
	outer.add_child(ip_row)
	ip_input = LineEdit.new()
	ip_input.placeholder_text = "Host IPv4 address (e.g. 192.168.43.1)"
	ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(ip_input)
	join_button = Button.new()
	join_button.text = "JOIN"
	join_button.pressed.connect(_join)
	ip_row.add_child(join_button)
	host_button = Button.new()
	host_button.text = "CREATE HOTSPOT ROOM"
	host_button.pressed.connect(_host)
	outer.add_child(host_button)
	addresses_label = Label.new()
	addresses_label.text = "Host address will appear here after creating a room."
	addresses_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(addresses_label)
	players_label = Label.new()
	players_label.text = "Players: waiting for room..."
	players_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(players_label)
	status_label = Label.new()
	status_label.text = "Up to 4 phones • Wi-Fi hotspot • no internet required"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(status_label)
	var footer := HBoxContainer.new()
	outer.add_child(footer)
	start_button = Button.new()
	start_button.text = "START MATCH"
	start_button.disabled = true
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.pressed.connect(func(): start_requested.emit())
	footer.add_child(start_button)
	leave_button = Button.new()
	leave_button.text = "LEAVE ROOM"
	leave_button.visible = false
	leave_button.pressed.connect(func(): leave_requested.emit())
	footer.add_child(leave_button)
	var close_button := Button.new()
	close_button.text = "CLOSE"
	close_button.pressed.connect(func(): close_requested.emit())
	footer.add_child(close_button)

func _host() -> void:
	host_requested.emit(name_input.text.strip_edges())

func _join() -> void:
	join_requested.emit(ip_input.text.strip_edges(), name_input.text.strip_edges())

func _apply_profile() -> void:
	profile_changed.emit(name_input.text.strip_edges(), team_option.get_selected_id())

func _on_team_selected(_index: int) -> void:
	_apply_profile()

func _on_mode_selected(_index: int) -> void:
	settings_changed.emit("AI" if mode_option.get_selected_id() == 0 else "PVP", int(gold_input.value))

func _on_gold_changed(_value: float) -> void:
	settings_changed.emit("AI" if mode_option.get_selected_id() == 0 else "PVP", int(gold_input.value))

func set_status(message: String) -> void:
	status_label.text = message

func set_host_addresses(addresses: PackedStringArray) -> void:
	if addresses.is_empty():
		addresses_label.text = "No local IPv4 address detected. Check hotspot settings."
	else:
		addresses_label.text = "HOST IP: " + "   ".join(addresses) + "\nPort: 24567"

func set_lobby(snapshot: Dictionary) -> void:
	var mode_text := "Vs Computer" if str(snapshot.get("mode", "PVP")) == "AI" else "Player vs Player"
	var lines := ["ROOM • %s • TEAM GOLD %d" % [mode_text, int(snapshot.get("starting_gold", 900))]]
	var roster: Array = snapshot.get("players", [])
	for player in roster:
		lines.append("%s  |  Team %d%s" % [str(player.get("name", "Player")), int(player.get("team", 1)), " (HOST)" if int(player.get("id", 0)) == 1 else ""])
	players_label.text = "\n".join(lines)
	if not start_button.visible:
		mode_option.select(0 if str(snapshot.get("mode", "PVP")) == "AI" else 1)
		gold_input.value = int(snapshot.get("starting_gold", 900))

func set_host_controls(enabled: bool) -> void:
	mode_option.disabled = not enabled
	gold_input.editable = enabled
	start_button.visible = enabled
	host_button.disabled = enabled
	join_button.disabled = enabled
	apply_button.disabled = false
	start_button.disabled = not enabled

func get_selected_team() -> int:
	return team_option.get_selected_id()

func set_room_active(active: bool) -> void:
	leave_button.visible = active
	host_button.disabled = active
	join_button.disabled = active
