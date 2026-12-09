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

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board_rect = Rect2(Vector2(22, 112), Vector2(get_viewport_rect().size.x - 44, get_viewport_rect().size.y - 148))
	var back := Button.new()
	back.text = "‹  BACK"
	back.position = Vector2(16, 14)
	back.custom_minimum_size = Vector2(112, 48)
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

func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color("#090B0D"))
	draw_string(ThemeDB.fallback_font, Vector2(0, 86), "MATCH REPLAY", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, GOLD)
	draw_rect(board_rect, Color("#111416"), true)
	draw_rect(board_rect, GOLD, false, 3)
	var mid := board_rect.get_center()
	draw_line(Vector2(board_rect.position.x, mid.y), Vector2(board_rect.end.x, mid.y), Color("#756346"), 2)
	draw_arc(mid, 55, 0, TAU, 64, Color("#756346"), 2)
	if frames.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(0, mid.y), "NO REPLAY DATA", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, CREAM)
		return
	var frame: Dictionary = frames[frame_index]
	var red_list: Array = frame.get("red_paddles", [])
	var blue_list: Array = frame.get("blue_paddles", [])
	for position in blue_list:
		_draw_paddle(position, BLUE)
	for position in red_list:
		_draw_paddle(position, RED)
	for bonus_position in frame.get("bonus_pucks", []):
		draw_circle(bonus_position, 14, Color("#D8B36A"))
		draw_circle(bonus_position, 7, Color("#F5E4BD"))
	var puck: Vector2 = frame.get("puck", mid)
	draw_circle(puck, 14, CREAM)
	draw_circle(puck, 8, Color("#B6A78F"))
	draw_string(ThemeDB.fallback_font, Vector2(0, size.y - 32), "FRAME " + str(frame_index + 1) + " / " + str(frames.size()), HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, GOLD)

func _draw_paddle(position: Vector2, color: Color) -> void:
	draw_circle(position, 27, color.darkened(0.35))
	draw_circle(position, 22, color)
	draw_circle(position, 8, CREAM)
