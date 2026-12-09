extends Control

signal back_requested
signal match_finished(winner: String)

var mode_name := "Classic Match"
var play_style := "Clean Play"
var opponent := "Computer"

const GOLD := Color("#C7A56A")
const CREAM := Color("#E8E1D4")
const RED := Color("#B85D57")
const BLUE := Color("#6688A8")
const TABLE := Color("#111416")
const LINE := Color("#756346")

var puck := Vector2.ZERO
var puck_velocity := Vector2(210, 330)
var red_paddle := Vector2.ZERO
var blue_paddle := Vector2.ZERO
var red_target := Vector2.ZERO
var blue_target := Vector2.ZERO
var red_score := 0
var blue_score := 0
var dragging := -1
var finished := false
var obstacles: Array[Rect2] = []
var board_rect := Rect2()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := Button.new()
	back.text = "‹  MENU"
	back.position = Vector2(18, 16)
	back.custom_minimum_size = Vector2(110, 46)
	back.add_theme_color_override("font_color", GOLD)
	back.pressed.connect(func(): back_requested.emit())
	add_child(back)
	reset_round()
	if play_style == "Challenge Play":
		obstacles = [Rect2(0.43, 0.38, 0.14, 0.025), Rect2(0.43, 0.59, 0.14, 0.025)]
	queue_redraw()

func reset_round() -> void:
	var s := get_viewport_rect().size
	board_rect = Rect2(Vector2(22, 92), Vector2(s.x - 44, s.y - 124))
	var center := board_rect.get_center()
	puck = center
	red_paddle = Vector2(center.x, board_rect.end.y - 125)
	blue_paddle = Vector2(center.x, board_rect.position.y + 125)
	red_target = red_paddle
	blue_target = blue_paddle
	puck_velocity = Vector2(180, 300) * (1 if randf() > 0.5 else -1)

func _process(delta: float) -> void:
	if finished:
		return
	var bounds := board_rect
	if opponent == "Computer" or (mode_name == "Tournament" and opponent != "Same Phone"):
		var ai_target := puck + Vector2(0, -55)
		blue_paddle = blue_paddle.move_toward(Vector2(clampf(ai_target.x, bounds.position.x + 42, bounds.end.x - 42), clampf(ai_target.y, bounds.position.y + 55, bounds.position.y + bounds.size.y * 0.43)), 470 * delta)
	elif opponent == "Same Phone":
		blue_paddle = blue_paddle.move_toward(blue_target, 650 * delta)
	red_paddle = red_paddle.move_toward(red_target, 720 * delta)
	puck += puck_velocity * delta
	puck_velocity = puck_velocity.move_toward(Vector2.ZERO, 8.0 * delta)
	puck_velocity = puck_velocity.limit_length(1050)
	var r := 13.0
	if puck.x < bounds.position.x + r or puck.x > bounds.end.x - r:
		puck_velocity.x *= -1
		puck.x = clampf(puck.x, bounds.position.x + r, bounds.end.x - r)
	if puck.y < bounds.position.y + r:
		if absf(puck.x - bounds.get_center().x) < 72:
			red_score += 1
			_score_check()
			_reset_puck(1)
		else:
			puck_velocity.y = absf(puck_velocity.y)
	if puck.y > bounds.end.y - r:
		if absf(puck.x - bounds.get_center().x) < 72:
			blue_score += 1
			_score_check()
			_reset_puck(-1)
		else:
			puck_velocity.y = -absf(puck_velocity.y)
	_collide_paddle(red_paddle)
	_collide_paddle(blue_paddle)
	if play_style == "Challenge Play":
		for obstacle in obstacles:
			var rect := Rect2(bounds.position + obstacle.position * bounds.size, obstacle.size * bounds.size)
			if rect.has_point(puck):
				puck_velocity.y *= -1.12
				puck_velocity.x += randf_range(-70, 70)
	queue_redraw()

func _collide_paddle(p: Vector2) -> void:
	var difference := puck - p
	if difference.length() < 38:
		var normal := difference.normalized()
		if normal == Vector2.ZERO:
			normal = Vector2.UP
		puck_velocity = puck_velocity.bounce(normal) + normal * 115
		puck = p + normal * 39

func _reset_puck(direction: int) -> void:
	puck = board_rect.get_center()
	puck_velocity = Vector2(randf_range(-170, 170), 300.0 * direction)

func _score_check() -> void:
	if red_score >= 7 or blue_score >= 7:
		finished = true
		match_finished.emit("RED" if red_score > blue_score else "BLUE")

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			dragging = 0 if event.position.y > board_rect.get_center().y else 1
			_update_target(event.position)
		else:
			dragging = -1
	elif event is InputEventScreenDrag:
		_update_target(event.position)
	elif event is InputEventMouseButton and event.pressed:
		dragging = 0 if event.position.y > board_rect.get_center().y else 1
		_update_target(event.position)
	elif event is InputEventMouseMotion and dragging != -1:
		_update_target(event.position)

func _update_target(pos: Vector2) -> void:
	if dragging == 0:
		red_target = Vector2(clampf(pos.x, board_rect.position.x + 38, board_rect.end.x - 38), clampf(pos.y, board_rect.get_center().y + 18, board_rect.end.y - 38))
	elif dragging == 1 and opponent == "Same Phone":
		blue_target = Vector2(clampf(pos.x, board_rect.position.x + 38, board_rect.end.x - 38), clampf(pos.y, board_rect.position.y + 38, board_rect.get_center().y - 18))

func _draw() -> void:
	var s := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, s), Color("#090B0D"))
	draw_string(ThemeDB.fallback_font, Vector2(22, 78), mode_name.to_upper() + "  •  " + play_style.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)
	draw_string(ThemeDB.fallback_font, Vector2(s.x - 150, 78), str(blue_score) + "  —  " + str(red_score), HORIZONTAL_ALIGNMENT_RIGHT, 130, 23, CREAM)
	draw_rect(board_rect, TABLE, true, 18)
	draw_rect(board_rect, GOLD, false, 3)
	var mid := board_rect.get_center()
	draw_line(Vector2(board_rect.position.x, mid.y), Vector2(board_rect.end.x, mid.y), LINE, 2)
	draw_arc(mid, 55, 0, TAU, 64, LINE, 2)
	draw_rect(Rect2(Vector2(mid.x - 75, board_rect.position.y - 2), Vector2(150, 8)), BLUE, true)
	draw_rect(Rect2(Vector2(mid.x - 75, board_rect.end.y - 6), Vector2(150, 8)), RED, true)
	if play_style == "Challenge Play":
		for obstacle in obstacles:
			var rect := Rect2(board_rect.position + obstacle.position * board_rect.size, obstacle.size * board_rect.size)
			draw_rect(rect, Color("#3B3429"), true, 6)
			draw_rect(rect, GOLD, false, 2)
	_draw_paddle(blue_paddle, BLUE)
	_draw_paddle(red_paddle, RED)
	draw_circle(puck, 14, CREAM)
	draw_circle(puck, 9, Color("#B6A78F"))
	if finished:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.68))
		draw_string(ThemeDB.fallback_font, Vector2(0, mid.y), "MATCH FINISHED", HORIZONTAL_ALIGNMENT_CENTER, s.x, 30, GOLD)

func _draw_paddle(pos: Vector2, color: Color) -> void:
	draw_circle(pos, 27, color.darkened(0.35))
	draw_circle(pos, 22, color)
	draw_circle(pos, 8, Color("#E8E1D4"))
