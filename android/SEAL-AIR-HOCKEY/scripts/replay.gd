extends Control

signal back_requested

const GOLD := Color("#C7A56A")
const CREAM := Color("#E8E1D4")
const RED := Color("#B85D57")
const BLUE := Color("#6688A8")

var frames: Array = []
var frame_index := 0
var frame_clock := 0.0
var frame_duration := 0.08
var playing := true
var board_rect := Rect2()
var visual_theme := "Royal Gold"
var puck_skin := "Pearl"
var paddle_skin := "Classic"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board_rect = Rect2(Vector2(22, 112), Vector2(get_viewport_rect().size.x - 44, get_viewport_rect().size.y - 148))
	var back := Button.new()
	back.text = "‹  BACK"
	back.position = Vector2(16, 14)
	back.custom_minimum_size = Vector2(112, 48)
	_style_action_button(back)
	back.pressed.connect(func(): back_requested.emit())
	add_child(back)
	var toggle := Button.new()
	toggle.text = "PAUSE"
	toggle.anchor_left = 1.0
	toggle.anchor_right = 1.0
	toggle.offset_left = -112
	toggle.offset_right = -16
	toggle.offset_top = 14
	toggle.offset_bottom = 62
	_style_action_button(toggle)
	toggle.pressed.connect(func():
		playing = not playing
		toggle.text = "PAUSE" if playing else "PLAY"
	)
	add_child(toggle)
	queue_redraw()

func _process(delta: float) -> void:
	if not playing or frames.is_empty():
		return
	frame_clock += delta
	while frame_clock >= frame_duration:
		frame_clock -= frame_duration
		frame_index = (frame_index + 1) % frames.size()
	queue_redraw()

func _style_action_button(button: Button) -> void:
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", CREAM)
	button.add_theme_color_override("font_hover_color", CREAM)
	button.add_theme_color_override("font_pressed_color", Color("#111111"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#17191B")
	normal.border_color = GOLD
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#29251D")
	button.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = GOLD
	button.add_theme_stylebox_override("pressed", pressed)

func _accent_color() -> Color:
	match visual_theme:
		"Platinum":
			return Color("#BFC7D2")
		"Copper":
			return Color("#C78358")
		_:
			return GOLD

func _table_color() -> Color:
	match visual_theme:
		"Platinum":
			return Color("#12171D")
		"Copper":
			return Color("#191310")
		_:
			return Color("#111416")

func _puck_color() -> Color:
	match puck_skin:
		"Amber":
			return Color("#D8A64D")
		"Onyx":
			return Color("#8B98A5")
		_:
			return CREAM

func _draw() -> void:
	var accent := _accent_color()
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color("#090B0D"))
	draw_string(ThemeDB.fallback_font, Vector2(0, 86), "MATCH REPLAY", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, accent)
	draw_rect(board_rect, _table_color(), true)
	draw_rect(board_rect, accent, false, 3)
	var mid := board_rect.get_center()
	draw_line(Vector2(board_rect.position.x, mid.y), Vector2(board_rect.end.x, mid.y), Color("#756346"), 2)
	draw_arc(mid, 55, 0, TAU, 64, Color("#756346"), 2)
	if frames.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(0, mid.y), "NO REPLAY DATA", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, CREAM)
		return
	var frame: Dictionary = frames[frame_index]
	var red_list: Array = frame.get("red_paddles", [])
	var blue_list: Array = frame.get("blue_paddles", [])
	for paddle_position in blue_list:
		_draw_paddle(paddle_position, BLUE)
	for paddle_position in red_list:
		_draw_paddle(paddle_position, RED)
	for bonus_position in frame.get("bonus_pucks", []):
		draw_circle(bonus_position, 14, _puck_color().darkened(0.12))
		draw_circle(bonus_position, 7, CREAM)
	var puck: Vector2 = frame.get("puck", mid)
	draw_circle(puck, 14, _puck_color())
	draw_circle(puck, 8, _puck_color().lightened(0.18))
	draw_string(ThemeDB.fallback_font, Vector2(0, size.y - 32), "FRAME " + str(frame_index + 1) + " / " + str(frames.size()), HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, accent)

func _draw_paddle(paddle_position: Vector2, color: Color) -> void:
	draw_circle(paddle_position, 27, color.darkened(0.35))
	draw_circle(paddle_position, 22, color)
	if paddle_skin == "Double Ring":
		draw_arc(paddle_position, 19, 0, TAU, 48, _accent_color(), 2)
		draw_arc(paddle_position, 13, 0, TAU, 48, CREAM, 1)
	elif paddle_skin == "Royal":
		draw_circle(paddle_position, 13, _accent_color())
		draw_circle(paddle_position, 7, CREAM)
	else:
		draw_circle(paddle_position, 8, CREAM)
