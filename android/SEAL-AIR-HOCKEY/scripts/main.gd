extends Control

const Arena = preload("res://scripts/arena.gd")

var selected_mode := "Classic Match"
var play_style := "Clean Play"
var opponent := "Computer"

var gold := Color("#C7A56A")
var cream := Color("#E8E1D4")
var muted := Color("#A49B8D")
var panel := Color("#17191B")
var bg := Color("#090B0D")

func _ready() -> void:
	show_home()

func _clear() -> void:
	for child in get_children():
		child.queue_free()

func _label(text: String, size: int, color: Color, parent: Control, centered := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _button(text: String, parent: Control, callback: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 58)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", cream if not primary else Color("#111111"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = gold if primary else panel
	normal.border_color = gold if not primary else gold
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(12)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	b.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate()
	hover.bg_color = Color("#D7B77D") if primary else Color("#242629")
	b.add_theme_stylebox_override("hover", hover)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _layout(title: String) -> VBoxContainer:
	_clear()
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 16)
	root.add_theme_stylebox_override("panel", StyleBoxFlat.new())
	add_child(root)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 30)
	root.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 15)
	margin.add_child(content)
	_label("SEAL", 17, gold, content, true)
	_label(title, 32, cream, content, true)
	_label("LUXURY EDITION  •  AIR HOCKEY", 12, muted, content, true)
	return content

func show_home() -> void:
	var c := _layout("AIR HOCKEY")
	c.add_child(_spacer())
	_label("Precision. Control. Competition.", 16, muted, c, true)
	c.add_child(_spacer())
	_button("PLAY", c, show_modes, true)
	_button("HOW TO PLAY", c, show_help)
	_button("SETTINGS", c, show_settings)
	c.add_child(_spacer())
	_label("BLACK  •  GOLD  •  PURE COMPETITION", 11, muted, c, true)

func _spacer() -> Control:
	var s := Control.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return s

func show_modes() -> void:
	var c := _layout("CHOOSE YOUR GAME")
	for mode in ["Classic Match", "Arena Mode", "Two Players", "Tournament"]:
		_button(mode, c, func(): _choose_mode(mode))
	_button("TEAM BATTLE  •  2v1 / 2v2", c, func(): _choose_mode("Team Battle"))
	_button("BACK", c, show_home)

func _choose_mode(mode: String) -> void:
	selected_mode = mode
	show_options()

func show_options() -> void:
	var c := _layout(selected_mode.to_upper())
	_label("PLAY STYLE", 14, gold, c)
	_button("CLEAN PLAY  —  no power-ups or extra pucks", c, func(): _set_style("Clean Play"), play_style == "Clean Play")
	_button("CHALLENGE PLAY  —  obstacles and special events", c, func(): _set_style("Challenge Play"), play_style == "Challenge Play")
	_label("OPPONENT", 14, gold, c)
	_button("COMPUTER", c, func(): _set_opponent("Computer"), opponent == "Computer")
	_button("REAL PLAYERS  •  LOCAL WI-FI", c, func(): _set_opponent("Local Wi-Fi"), opponent == "Local Wi-Fi")
	_button("SAME PHONE  •  1v1", c, func(): _set_opponent("Same Phone"), opponent == "Same Phone")
	_button("START MATCH", c, start_match, true)
	_button("BACK", c, show_modes)

func _set_style(value: String) -> void:
	play_style = value
	show_options()

func _set_opponent(value: String) -> void:
	opponent = value
	show_options()

func start_match() -> void:
	if opponent == "Local Wi-Fi":
		show_lan_info()
		return
	var arena = Arena.new()
	arena.mode_name = selected_mode
	arena.play_style = play_style
	arena.opponent = opponent
	arena.back_requested.connect(show_options)
	arena.match_finished.connect(_on_match_finished)
	_clear()
	add_child(arena)

func _on_match_finished(_winner: String) -> void:
	show_options()

func show_lan_info() -> void:
	var c := _layout("LOCAL WI-FI")
	_label("LOCAL MULTIPLAYER SETUP", 15, gold, c)
	_label("Connect every phone to the same hotspot. The host starts the room; other players join using the host's local IP address.", 15, cream, c)
	_label("LAN room discovery and synchronized team controls are part of the multiplayer build stage. This prototype keeps the local match modes playable while that layer is completed.", 13, muted, c)
	_button("BACK", c, show_options)

func show_help() -> void:
	var c := _layout("HOW TO PLAY")
	_label("Drag your striker inside your half of the table. Hit the puck into the opponent's goal. First to 7 goals wins.", 16, cream, c)
	_label("CLEAN PLAY removes special obstacles and extra puck modifiers. CHALLENGE PLAY adds arena obstacles.", 14, muted, c)
	_button("BACK", c, show_home)

func show_settings() -> void:
	var c := _layout("SETTINGS")
	_label("Luxury black-and-gold theme • Haptic feedback and audio controls are planned for the next build.", 15, cream, c)
	_button("BACK", c, show_home)
