extends Control

signal back_requested
signal match_finished(winner: String, red: int, blue: int, replay: Array)

const GOLD := Color("#C7A56A")
const CREAM := Color("#E8E1D4")
const RED := Color("#B85D57")
const BLUE := Color("#6688A8")
const TABLE := Color("#111416")
const LINE := Color("#756346")
const PUCK_RADIUS := 19.0
const PADDLE_RADIUS := 84.0

var mode_name := "Classic Match"
var play_style := "Clean Play"
var opponent := "Computer"
var difficulty := "Professional"
var target_score := 7
var team_format := "2v2"
var practice_mode := false
var sound_enabled := true
var haptics_enabled := true
var visual_theme := "Royal Gold"
var puck_skin := "Pearl"
var paddle_skin := "Classic"
var control_sensitivity := 1.0
var live_sensitivity := true
var puck_player: AudioStreamPlayer
var goal_player: AudioStreamPlayer
var crowd_player: AudioStreamPlayer
var pause_button: Button

var puck := Vector2.ZERO
var puck_velocity := Vector2(180, 300)
var red_paddles: Array[Vector2] = []
var blue_paddles: Array[Vector2] = []
var red_targets: Array[Vector2] = []
var blue_targets: Array[Vector2] = []
var red_paddle_velocities: Array[Vector2] = []
var blue_paddle_velocities: Array[Vector2] = []
var red_score := 0
var blue_score := 0
var finished := false
var paused := false
var obstacles: Array[Rect2] = []
var bonus_pucks: Array[Vector2] = []
var bonus_velocities: Array[Vector2] = []
var event_cooldown := 18.0
var event_remaining := 0.0
var speed_surge_active := false
var board_rect := Rect2()
var finger_to_paddle: Dictionary = {}
var last_hit_team := 0
var rally_hits := 0
var elapsed := 0.0
var network_accumulator := 0.0
var network_state_received := false
var ai_speed := 500.0
var ai_decision_timer := 0.0
var ai_error_offset := 0.0
var replay_frames: Array[Dictionary] = []
var replay_accumulator := 0.0
var result_emitted := false
var rotate_view := false
var _rng := RandomNumberGenerator.new()

func _network_manager():
	return get_node_or_null("/root/NetworkManager")

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()
	if opponent == "Network":
		rotate_view = _network_manager().local_slot().x == 0
		_network_manager().remote_input_received.connect(_on_remote_input_received)
		_network_manager().match_state_received.connect(_on_network_state_received)
	_setup_audio()
	_setup_action_buttons()
	_setup_paddles()
	reset_round()
	if play_style == "Challenge Play":
		_setup_obstacles()
		_setup_bonus_puck()
	queue_redraw()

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
			return TABLE

func _puck_color() -> Color:
	match puck_skin:
		"Amber":
			return Color("#D8A64D")
		"Onyx":
			return Color("#8B98A5")
		_:
			return CREAM

func _setup_audio() -> void:
	puck_player = AudioStreamPlayer.new()
	goal_player = AudioStreamPlayer.new()
	crowd_player = AudioStreamPlayer.new()
	add_child(puck_player)
	add_child(goal_player)
	add_child(crowd_player)
	puck_player.volume_db = -9.0
	goal_player.volume_db = -4.0
	crowd_player.volume_db = -16.0
	puck_player.stream = _make_tone(420.0, 0.045, 0.32)
	goal_player.stream = _make_tone(660.0, 0.24, 0.52)
	crowd_player.stream = _make_crowd_sound()

func _make_tone(frequency: float, duration: float, volume: float) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * duration)
	var samples := PackedByteArray()
	samples.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(rate)
		var envelope := pow(1.0 - float(i) / float(frames), 2.0)
		var sample := int(sin(TAU * frequency * t) * envelope * volume * 32767.0)
		samples.encode_s16(i * 2, sample)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = samples
	return stream

func _make_crowd_sound() -> AudioStreamWAV:
	var rate := 22050
	var duration := 0.72
	var frames := int(rate * duration)
	var samples := PackedByteArray()
	samples.resize(frames * 2)
	var filtered_noise := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		filtered_noise = lerpf(filtered_noise, _rng.randf_range(-1.0, 1.0), 0.16)
		var voices := sin(TAU * 175.0 * t) * 0.18 + sin(TAU * 235.0 * t) * 0.12 + sin(TAU * 310.0 * t) * 0.08
		var envelope := sin(PI * float(i) / float(frames))
		var sample := int((filtered_noise * 0.34 + voices) * envelope * 0.42 * 32767.0)
		samples.encode_s16(i * 2, sample)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = samples
	return stream

func _play_puck_sound() -> void:
	if sound_enabled and is_instance_valid(puck_player):
		puck_player.play()

func _play_goal_sound() -> void:
	if sound_enabled and is_instance_valid(goal_player):
		goal_player.play()
		crowd_player.play()
	if haptics_enabled:
		Input.vibrate_handheld(75)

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

func _setup_action_buttons() -> void:
	var menu := Button.new()
	menu.text = "‹  MENU"
	menu.position = Vector2(16, 14)
	menu.custom_minimum_size = Vector2(112, 48)
	_style_action_button(menu)
	menu.pressed.connect(func(): back_requested.emit())
	add_child(menu)
	pause_button = Button.new()
	pause_button.text = "PAUSE"
	pause_button.anchor_left = 1.0
	pause_button.anchor_right = 1.0
	pause_button.offset_left = -112
	pause_button.offset_right = -16
	pause_button.offset_top = 14
	pause_button.offset_bottom = 62
	_style_action_button(pause_button)
	pause_button.pressed.connect(toggle_pause)
	pause_button.disabled = opponent == "Network" and not _network_manager().is_host
	add_child(pause_button)

func _setup_paddles() -> void:
	red_paddles.clear()
	blue_paddles.clear()
	red_targets.clear()
	blue_targets.clear()
	if mode_name == "Team Battle":
		for i in 2:
			var offset := -48.0 if i == 0 else 48.0
			red_paddles.append(Vector2(360 + offset, 0))
			red_targets.append(Vector2(360 + offset, 0))
		var blue_count := 2 if team_format == "2v2" else 1
		for i in blue_count:
			var offset := -48.0 if i == 0 else 48.0
			blue_paddles.append(Vector2(360 + offset, 0))
			blue_targets.append(Vector2(360 + offset, 0))
	else:
		red_paddles.append(Vector2.ZERO)
		red_targets.append(Vector2.ZERO)
		blue_paddles.append(Vector2.ZERO)
		blue_targets.append(Vector2.ZERO)
	red_paddle_velocities.resize(red_paddles.size())
	blue_paddle_velocities.resize(blue_paddles.size())
	for i in red_paddle_velocities.size():
		red_paddle_velocities[i] = Vector2.ZERO
	for i in blue_paddle_velocities.size():
		blue_paddle_velocities[i] = Vector2.ZERO

func _setup_obstacles() -> void:
	obstacles = [
		Rect2(0.20, 0.31, 0.16, 0.025),
		Rect2(0.64, 0.31, 0.16, 0.025),
		Rect2(0.20, 0.67, 0.16, 0.025),
		Rect2(0.64, 0.67, 0.16, 0.025)
	]

func _setup_bonus_puck() -> void:
	bonus_pucks.clear()
	bonus_velocities.clear()
	bonus_pucks.append(puck + Vector2(54, -28))
	bonus_velocities.append(Vector2(-puck_velocity.x + 130.0, -puck_velocity.y * 0.82))

func reset_round() -> void:
	var s := get_viewport_rect().size
	board_rect = Rect2(Vector2(22, 112), Vector2(s.x - 44, s.y - 148))
	var center := board_rect.get_center()
	puck = center
	for i in red_paddles.size():
		var xoff := -48.0 if i == 0 else 48.0
		red_paddles[i] = Vector2(center.x + xoff, board_rect.end.y - (115.0 if i == 0 else 175.0))
		red_targets[i] = red_paddles[i]
		red_paddle_velocities[i] = Vector2.ZERO
	for i in blue_paddles.size():
		var xoff := -48.0 if i == 0 else 48.0
		blue_paddles[i] = Vector2(center.x + xoff, board_rect.position.y + (115.0 if i == 0 else 175.0))
		blue_targets[i] = blue_paddles[i]
		blue_paddle_velocities[i] = Vector2.ZERO
	puck_velocity = Vector2(_rng.randf_range(-160, 160), 320.0 * (1 if _rng.randf() > 0.5 else -1))
	rally_hits = 0
	queue_redraw()

func _physics_process(delta: float) -> void:
	if finished or paused:
		return
	if opponent == "Network" and not _network_manager().is_host:
		_move_local_network_paddle(delta)
		queue_redraw()
		return
	elapsed += delta
	if play_style == "Challenge Play":
		_update_challenge_event(delta)
	_update_ai(delta)
	_move_paddles(delta)
	_update_puck(delta)
	_capture_replay(delta)
	if opponent == "Network":
		network_accumulator += delta
		if network_accumulator >= 0.05 or finished:
			network_accumulator = 0.0
			_send_network_state()
	if finished:
		_emit_match_result()
	queue_redraw()

func _update_ai(delta: float) -> void:
	if opponent != "Computer" and mode_name != "Tournament":
		return
	var speed := 280.0
	var error := 88.0
	match difficulty:
		"Beginner":
			speed = 280.0
			error = 88.0
		"Advanced":
			speed = 520.0
			error = 34.0
		"Professional":
			speed = 790.0
			error = 10.0
		"Legend":
			speed = 1120.0
			error = 1.5
		"Impossible":
			speed = 1550.0
			error = 0.0
	ai_speed = speed
	ai_decision_timer -= delta
	if ai_decision_timer <= 0.0:
		ai_decision_timer = 0.22 if difficulty == "Beginner" else 0.09
		ai_error_offset = _rng.randf_range(-error, error)
	var tracked_puck := puck
	var tracked_velocity := puck_velocity
	var threat_distance := absf(puck.y - board_rect.position.y)
	for i in bonus_pucks.size():
		if bonus_pucks[i].y < board_rect.get_center().y:
			var distance_to_goal := absf(bonus_pucks[i].y - board_rect.position.y)
			if distance_to_goal < threat_distance:
				tracked_puck = bonus_pucks[i]
				tracked_velocity = bonus_velocities[i]
				threat_distance = distance_to_goal
	var top_limit := board_rect.position.y + PADDLE_RADIUS
	var bottom_limit := board_rect.get_center().y - PADDLE_RADIUS
	var home_y := clampf(board_rect.position.y + PADDLE_RADIUS + 34.0, top_limit, bottom_limit)
	var target_x := tracked_puck.x
	var target_y := home_y
	if tracked_puck.y < board_rect.get_center().y and tracked_velocity.y < -25.0:
		var intercept_y := top_limit + PUCK_RADIUS + 2.0
		var time_to_intercept := maxf(0.0, (intercept_y - tracked_puck.y) / tracked_velocity.y)
		var projected_x := tracked_puck.x + tracked_velocity.x * time_to_intercept
		target_x = _predict_reflected_x(projected_x)
	elif tracked_puck.y < board_rect.get_center().y and tracked_velocity.y > 20.0:
		target_x = tracked_puck.x
		target_y = clampf(tracked_puck.y - PADDLE_RADIUS - PUCK_RADIUS - 3.0, top_limit, bottom_limit)
	elif tracked_puck.y < board_rect.get_center().y:
		target_x = tracked_puck.x
	for i in blue_targets.size():
		var x_offset := -PADDLE_RADIUS * 0.55 if i == 0 else PADDLE_RADIUS * 0.55
		var y_offset := 0.0 if i == 0 else PADDLE_RADIUS * 1.05
		blue_targets[i] = Vector2(
			clampf(target_x + x_offset + ai_error_offset, board_rect.position.x + PADDLE_RADIUS, board_rect.end.x - PADDLE_RADIUS),
			clampf(target_y + y_offset, top_limit, bottom_limit)
		)
	if mode_name == "Team Battle" and team_format == "2v1" and blue_targets.size() > 0:
		blue_targets[0] = Vector2(clampf(target_x + ai_error_offset, board_rect.position.x + PADDLE_RADIUS, board_rect.end.x - PADDLE_RADIUS), clampf(target_y, top_limit, bottom_limit))

func _predict_reflected_x(projected_x: float) -> float:
	var left := board_rect.position.x + PADDLE_RADIUS + PUCK_RADIUS
	var right := board_rect.end.x - PADDLE_RADIUS - PUCK_RADIUS
	var span := maxf(right - left, 1.0)
	var offset := fposmod(projected_x - left, span * 2.0)
	if offset > span:
		return right - (offset - span)
	return left + offset

func _move_local_network_paddle(delta: float) -> void:
	var slot: Vector2i = _network_manager().local_slot()
	var safe_delta := maxf(delta, 0.0001)
	if slot.x == 1 and slot.y >= 0 and slot.y < red_paddles.size():
		var previous := red_paddles[slot.y]
		if live_sensitivity:
			red_paddles[slot.y] = red_targets[slot.y]
		else:
			red_paddles[slot.y] = red_paddles[slot.y].move_toward(red_targets[slot.y], 1100.0 * control_sensitivity * delta)
		var measured := (red_paddles[slot.y] - previous) / safe_delta
		if measured.length_squared() > 1.0:
			red_paddle_velocities[slot.y] = measured.limit_length(2400.0)
		else:
			red_paddle_velocities[slot.y] = red_paddle_velocities[slot.y].move_toward(Vector2.ZERO, 3600.0 * delta)
	elif slot.x == 0 and slot.y >= 0 and slot.y < blue_paddles.size():
		var previous := blue_paddles[slot.y]
		if live_sensitivity:
			blue_paddles[slot.y] = blue_targets[slot.y]
		else:
			blue_paddles[slot.y] = blue_paddles[slot.y].move_toward(blue_targets[slot.y], 1100.0 * control_sensitivity * delta)
		var measured := (blue_paddles[slot.y] - previous) / safe_delta
		if measured.length_squared() > 1.0:
			blue_paddle_velocities[slot.y] = measured.limit_length(2400.0)
		else:
			blue_paddle_velocities[slot.y] = blue_paddle_velocities[slot.y].move_toward(Vector2.ZERO, 3600.0 * delta)

func _move_paddles(delta: float) -> void:
	var safe_delta := maxf(delta, 0.0001)
	for i in red_paddles.size():
		var previous := red_paddles[i]
		if live_sensitivity:
			red_paddles[i] = red_targets[i]
		else:
			red_paddles[i] = red_paddles[i].move_toward(red_targets[i], 1100.0 * control_sensitivity * delta)
		var measured_velocity := (red_paddles[i] - previous) / safe_delta
		if measured_velocity.length_squared() > 1.0:
			red_paddle_velocities[i] = measured_velocity.limit_length(2400.0)
		else:
			red_paddle_velocities[i] = red_paddle_velocities[i].move_toward(Vector2.ZERO, 3600.0 * delta)
	var blue_speed := ai_speed if opponent == "Computer" or mode_name == "Tournament" else 1100.0 * control_sensitivity
	for i in blue_paddles.size():
		var previous := blue_paddles[i]
		if live_sensitivity and opponent != "Computer" and mode_name != "Tournament":
			blue_paddles[i] = blue_targets[i]
		else:
			blue_paddles[i] = blue_paddles[i].move_toward(blue_targets[i], blue_speed * delta)
		var measured_velocity := (blue_paddles[i] - previous) / safe_delta
		if measured_velocity.length_squared() > 1.0:
			blue_paddle_velocities[i] = measured_velocity.limit_length(2400.0)
		else:
			blue_paddle_velocities[i] = blue_paddle_velocities[i].move_toward(Vector2.ZERO, 3600.0 * delta)

func _update_puck(delta: float) -> void:
	var required_steps := ceili(puck_velocity.length() * delta / maxf(PUCK_RADIUS * 0.45, 1.0))
	var steps := clampi(required_steps, 1, 14)
	var step_delta := delta / float(steps)
	for step in steps:
		_update_puck_substep(step_delta)
		if finished:
			break

func _update_puck_substep(delta: float) -> void:
	puck += puck_velocity * delta
	puck_velocity = puck_velocity.move_toward(Vector2.ZERO, 0.35 * delta)
	puck_velocity = puck_velocity.limit_length(1900.0)
	var r := PUCK_RADIUS
	if puck.x < board_rect.position.x + r or puck.x > board_rect.end.x - r:
		puck_velocity.x *= -1.0
		_play_puck_sound()
		puck.x = clampf(puck.x, board_rect.position.x + r, board_rect.end.x - r)
	_check_goal_or_wall()
	for i in red_paddles.size():
		_collide_paddle(red_paddles[i], 1, red_paddle_velocities[i])
	for i in blue_paddles.size():
		_collide_paddle(blue_paddles[i], -1, blue_paddle_velocities[i])
	if play_style == "Challenge Play":
		for obstacle in obstacles:
			var rect := Rect2(board_rect.position + obstacle.position * board_rect.size, obstacle.size * board_rect.size)
			var expanded := rect.grow(PUCK_RADIUS)
			if expanded.has_point(puck):
				var from_center := puck - rect.get_center()
				if absf(from_center.x) > absf(from_center.y):
					puck_velocity.x = absf(puck_velocity.x) * signf(from_center.x)
					puck.x = rect.get_center().x + signf(from_center.x) * (rect.size.x * 0.5 + r + 1)
				else:
					puck_velocity.y = absf(puck_velocity.y) * signf(from_center.y)
					puck.y = rect.get_center().y + signf(from_center.y) * (rect.size.y * 0.5 + r + 1)
				puck_velocity *= 1.04
		_update_bonus_pucks(delta)

func _update_challenge_event(delta: float) -> void:
	if event_remaining > 0.0:
		event_remaining = maxf(0.0, event_remaining - delta)
		if event_remaining == 0.0 and speed_surge_active:
			puck_velocity *= 0.76
			for i in bonus_velocities.size():
				bonus_velocities[i] *= 0.85
			speed_surge_active = false
		return
	event_cooldown -= delta
	if event_cooldown <= 0.0:
		event_remaining = 4.0
		event_cooldown = 22.0
		speed_surge_active = true
		puck_velocity *= 1.32
		for i in bonus_velocities.size():
			bonus_velocities[i] *= 1.18

func _update_bonus_pucks(delta: float) -> void:
	for i in bonus_pucks.size():
		var bonus_position := bonus_pucks[i] + bonus_velocities[i] * delta
		bonus_velocities[i] = bonus_velocities[i].move_toward(Vector2.ZERO, 1.0 * delta).limit_length(1100.0)
		if bonus_position.x < board_rect.position.x + PUCK_RADIUS or bonus_position.x > board_rect.end.x - PUCK_RADIUS:
			bonus_velocities[i].x *= -1.0
			bonus_position.x = clampf(bonus_position.x, board_rect.position.x + PUCK_RADIUS, board_rect.end.x - PUCK_RADIUS)
		var center_x := board_rect.get_center().x
		if bonus_position.y < board_rect.position.y + PUCK_RADIUS:
			if absf(bonus_position.x - center_x) < 76.0:
				red_score += 1
				_play_goal_sound()
				_on_goal()
				bonus_position = board_rect.get_center() + Vector2(40, 0)
				bonus_velocities[i] = Vector2(_rng.randf_range(-170, 170), 340)
			else:
				bonus_velocities[i].y = absf(bonus_velocities[i].y)
				bonus_position.y = board_rect.position.y + PUCK_RADIUS
		elif bonus_position.y > board_rect.end.y - PUCK_RADIUS:
			if absf(bonus_position.x - center_x) < 76.0:
				blue_score += 1
				_play_goal_sound()
				_on_goal()
				bonus_position = board_rect.get_center() + Vector2(-40, 0)
				bonus_velocities[i] = Vector2(_rng.randf_range(-170, 170), -340)
			else:
				bonus_velocities[i].y = -absf(bonus_velocities[i].y)
				bonus_position.y = board_rect.end.y - PUCK_RADIUS
		for paddle in red_paddles:
			bonus_position = _collide_bonus_puck(i, paddle, 1, bonus_position)
		for paddle in blue_paddles:
			bonus_position = _collide_bonus_puck(i, paddle, -1, bonus_position)
		if play_style == "Challenge Play":
			for obstacle in obstacles:
				var rect := Rect2(board_rect.position + obstacle.position * board_rect.size, obstacle.size * board_rect.size)
				if rect.grow(PUCK_RADIUS).has_point(bonus_position):
					var offset := bonus_position - rect.get_center()
					if absf(offset.x) > absf(offset.y):
						bonus_velocities[i].x *= -1.0
						bonus_position.x = rect.get_center().x + signf(offset.x) * (rect.size.x * 0.5 + PUCK_RADIUS + 1.0)
					else:
						bonus_velocities[i].y *= -1.0
						bonus_position.y = rect.get_center().y + signf(offset.y) * (rect.size.y * 0.5 + PUCK_RADIUS + 1.0)
		bonus_pucks[i] = bonus_position

func _collide_bonus_puck(index: int, paddle: Vector2, team: int, puck_position: Vector2) -> Vector2:
	var difference := puck_position - paddle
	if difference.length() < PADDLE_RADIUS + PUCK_RADIUS:
		var normal := difference.normalized()
		if normal.length_squared() < 0.01:
			normal = Vector2.UP if team == 1 else Vector2.DOWN
		if bonus_velocities[index].dot(normal) < 0.0:
			bonus_velocities[index] = (bonus_velocities[index].bounce(normal) + normal * 70.0).limit_length(1100.0)
			_play_puck_sound()
		puck_position = paddle + normal * (PADDLE_RADIUS + PUCK_RADIUS + 0.75)
	return puck_position

func _check_goal_or_wall() -> void:
	var center_x := board_rect.get_center().x
	if puck.y < board_rect.position.y + PUCK_RADIUS:
		if absf(puck.x - center_x) < 76:
			red_score += 1
			_play_goal_sound()
			_on_goal()
			_reset_puck(1)
		else:
			puck_velocity.y = absf(puck_velocity.y)
			puck.y = board_rect.position.y + PUCK_RADIUS
	elif puck.y > board_rect.end.y - PUCK_RADIUS:
		if absf(puck.x - center_x) < 76:
			blue_score += 1
			_play_goal_sound()
			_on_goal()
			_reset_puck(-1)
		else:
			puck_velocity.y = -absf(puck_velocity.y)
			puck.y = board_rect.end.y - PUCK_RADIUS

func _on_goal() -> void:
	if red_score >= target_score or blue_score >= target_score:
		finished = true

func _collide_paddle(p: Vector2, team: int, paddle_velocity: Vector2 = Vector2.ZERO) -> void:
	var difference := puck - p
	var min_distance := PADDLE_RADIUS + PUCK_RADIUS
	var distance_squared := difference.length_squared()
	if distance_squared >= min_distance * min_distance:
		return
	var normal := difference / sqrt(maxf(distance_squared, 0.0001))
	if distance_squared < 0.0001:
		normal = Vector2.UP if team == 1 else Vector2.DOWN
	var relative_velocity := puck_velocity - paddle_velocity
	if relative_velocity.dot(normal) < 0.0:
		var impact_speed := maxf(0.0, -relative_velocity.dot(normal))
		var reflected := relative_velocity.bounce(normal)
		var strike_boost := 85.0 + impact_speed * 0.48
		puck_velocity = (reflected + paddle_velocity * 0.94 + normal * strike_boost).limit_length(1900.0)
		_play_puck_sound()
		last_hit_team = team
		rally_hits += 1
	puck = p + normal * (min_distance + 0.75)

func _reset_puck(direction: int) -> void:
	puck = board_rect.get_center()
	puck_velocity = Vector2(_rng.randf_range(-190, 190), 350.0 * direction)
	rally_hits = 0

func _gui_input(event: InputEvent) -> void:
	if finished or paused:
		return
	if event is InputEventScreenTouch:
		var game_pos := _to_game_position(event.position)
		if event.pressed:
			var slot := _choose_paddle(game_pos)
			if slot.x >= 0:
				finger_to_paddle[event.index] = slot
				_set_paddle_target(slot.x, slot.y, game_pos)
		else:
			finger_to_paddle.erase(event.index)
	elif event is InputEventScreenDrag:
		var game_pos := _to_game_position(event.position)
		if finger_to_paddle.has(event.index):
			var slot: Vector2i = finger_to_paddle[event.index]
			_set_paddle_target(slot.x, slot.y, game_pos)
	elif event is InputEventMouseButton:
		var game_pos := _to_game_position(event.position)
		if event.pressed:
			var slot := _choose_paddle(game_pos)
			if slot.x >= 0:
				finger_to_paddle[-1] = slot
				_set_paddle_target(slot.x, slot.y, game_pos)
		else:
			finger_to_paddle.erase(-1)
	elif event is InputEventMouseMotion and finger_to_paddle.has(-1):
		var game_pos := _to_game_position(event.position)
		var slot: Vector2i = finger_to_paddle[-1]
		_set_paddle_target(slot.x, slot.y, game_pos)

func _to_game_position(pos: Vector2) -> Vector2:
	if rotate_view:
		var size := get_viewport_rect().size
		return Vector2(size.x - pos.x, size.y - pos.y)
	return pos

func _choose_paddle(pos: Vector2) -> Vector2i:
	var center_y := board_rect.get_center().y
	if opponent == "Network":
		var slot: Vector2i = _network_manager().local_slot()
		if slot.x == 1 and pos.y >= center_y:
			return slot
		if slot.x == 0 and pos.y < center_y:
			return slot
		return Vector2i(-1, -1)
	if mode_name == "Team Battle":
		var red_index := _nearest_paddle(pos, red_paddles, 1)
		if pos.y >= center_y and red_index >= 0:
			return Vector2i(1, red_index)
		if opponent == "Same Phone" and pos.y < center_y:
			var blue_index := _nearest_paddle(pos, blue_paddles, 0)
			return Vector2i(0, blue_index)
		return Vector2i(-1, -1)
	if pos.y >= center_y:
		return Vector2i(1, 0)
	if opponent == "Same Phone":
		return Vector2i(0, 0)
	return Vector2i(-1, -1)

func _nearest_paddle(pos: Vector2, paddles: Array[Vector2], team: int) -> int:
	var nearest := -1
	var best := INF
	for i in paddles.size():
		var occupied := false
		for assigned_slot in finger_to_paddle.values():
			if assigned_slot == Vector2i(team, i):
				occupied = true
				break
		if occupied:
			continue
		var d := pos.distance_squared_to(paddles[i])
		if d < best:
			best = d
			nearest = i
	return nearest

func _set_paddle_target(team: int, index: int, pos: Vector2) -> void:
	if opponent == "Network" and not _network_manager().is_host:
		_network_manager().send_paddle_input(team, index, pos)
	var safe_delta := maxf(get_physics_process_delta_time(), 0.016)
	if team == 1 and index >= 0 and index < red_targets.size():
		var target := Vector2(
			clampf(pos.x, board_rect.position.x + PADDLE_RADIUS, board_rect.end.x - PADDLE_RADIUS),
			clampf(pos.y, board_rect.get_center().y + PADDLE_RADIUS, board_rect.end.y - PADDLE_RADIUS)
		)
		red_targets[index] = target
		if live_sensitivity:
			red_paddle_velocities[index] = ((target - red_paddles[index]) / safe_delta).limit_length(2400.0)
			red_paddles[index] = target
	elif team == 0 and index >= 0 and index < blue_targets.size():
		var target := Vector2(
			clampf(pos.x, board_rect.position.x + PADDLE_RADIUS, board_rect.end.x - PADDLE_RADIUS),
			clampf(pos.y, board_rect.position.y + PADDLE_RADIUS, board_rect.get_center().y - PADDLE_RADIUS)
		)
		blue_targets[index] = target
		if live_sensitivity:
			blue_paddle_velocities[index] = ((target - blue_paddles[index]) / safe_delta).limit_length(2400.0)
			blue_paddles[index] = target
	queue_redraw()

func _capture_replay(delta: float) -> void:
	replay_accumulator += delta
	if replay_accumulator < 0.08:
		return
	replay_accumulator = 0.0
	var frame := {
		"puck": puck,
		"red_paddles": red_paddles.duplicate(),
		"blue_paddles": blue_paddles.duplicate(),
		"bonus_pucks": bonus_pucks.duplicate(),
		"bonus_velocities": bonus_velocities.duplicate(),
		"red_score": red_score,
		"blue_score": blue_score
	}
	replay_frames.append(frame)
	if replay_frames.size() > 1800:
		replay_frames.pop_front()

func _emit_match_result() -> void:
	if result_emitted:
		return
	result_emitted = true
	replay_frames.append({
		"puck": puck,
		"red_paddles": red_paddles.duplicate(),
		"blue_paddles": blue_paddles.duplicate(),
		"bonus_pucks": bonus_pucks.duplicate(),
		"bonus_velocities": bonus_velocities.duplicate(),
		"red_score": red_score,
		"blue_score": blue_score
	})
	match_finished.emit("RED" if red_score > blue_score else "BLUE", red_score, blue_score, replay_frames.duplicate(true))

func _on_remote_input_received(peer_id: int, team: int, paddle_index: int, input_position: Vector2) -> void:
	if opponent != "Network" or not _network_manager().is_host:
		return
	var slot: Vector2i = _network_manager().slot_for_peer(peer_id)
	if slot.x != team or slot.y != paddle_index:
		return
	_set_paddle_target(team, paddle_index, input_position)

func _send_network_state() -> void:
	if not _network_manager().is_host:
		return
	var state := {
		"puck": puck,
		"velocity": puck_velocity,
		"red_paddles": red_paddles,
		"blue_paddles": blue_paddles,
		"bonus_pucks": bonus_pucks,
		"bonus_velocities": bonus_velocities,
		"red_score": red_score,
		"blue_score": blue_score,
		"finished": finished
	}
	_network_manager().send_match_state(state)

func _on_network_state_received(state: Dictionary) -> void:
	if opponent != "Network" or _network_manager().is_host:
		return
	puck = state.get("puck", puck)
	puck_velocity = state.get("velocity", puck_velocity)
	var local_slot: Vector2i = _network_manager().local_slot()
	var local_paddle_position := Vector2.ZERO
	if local_slot.x == 1 and local_slot.y >= 0 and local_slot.y < red_paddles.size():
		local_paddle_position = red_paddles[local_slot.y]
	elif local_slot.x == 0 and local_slot.y >= 0 and local_slot.y < blue_paddles.size():
		local_paddle_position = blue_paddles[local_slot.y]
	var incoming_red: Array = state.get("red_paddles", [])
	red_paddles.clear()
	for i in incoming_red.size():
		red_paddles.append(local_paddle_position if local_slot.x == 1 and local_slot.y == i else incoming_red[i])
	var incoming_blue: Array = state.get("blue_paddles", [])
	blue_paddles.clear()
	for i in incoming_blue.size():
		blue_paddles.append(local_paddle_position if local_slot.x == 0 and local_slot.y == i else incoming_blue[i])
	bonus_pucks.clear()
	for value in state.get("bonus_pucks", []):
		bonus_pucks.append(value)
	bonus_velocities.clear()
	for value in state.get("bonus_velocities", []):
		bonus_velocities.append(value)
	red_score = int(state.get("red_score", red_score))
	blue_score = int(state.get("blue_score", blue_score))
	if bool(state.get("finished", false)) and not finished:
		finished = true
	_capture_replay(0.08)
	if finished:
		_emit_match_result()
	queue_redraw()

func _draw() -> void:
	var s := get_viewport_rect().size
	var accent := _accent_color()
	draw_rect(Rect2(Vector2.ZERO, s), Color("#090B0D"))
	if rotate_view:
		draw_set_transform(Vector2(s.x, s.y), PI)
	draw_string(ThemeDB.fallback_font, Vector2(22, 76), mode_name.to_upper() + "  •  " + play_style.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, s.x - 44, 13, accent)
	draw_string(ThemeDB.fallback_font, Vector2(0, 105), str(blue_score) + "     —     " + str(red_score), HORIZONTAL_ALIGNMENT_CENTER, s.x, 25, CREAM)
	draw_rect(board_rect, _table_color(), true)
	draw_rect(board_rect, accent, false, 3)
	var mid := board_rect.get_center()
	draw_line(Vector2(board_rect.position.x, mid.y), Vector2(board_rect.end.x, mid.y), LINE, 2)
	draw_arc(mid, 55, 0, TAU, 64, LINE, 2)
	draw_rect(Rect2(Vector2(mid.x - 76, board_rect.position.y - 2), Vector2(152, 9)), BLUE, true)
	draw_rect(Rect2(Vector2(mid.x - 76, board_rect.end.y - 7), Vector2(152, 9)), RED, true)
	if play_style == "Challenge Play":
		for obstacle in obstacles:
			var rect := Rect2(board_rect.position + obstacle.position * board_rect.size, obstacle.size * board_rect.size)
			draw_rect(rect, Color("#3B3429"), true)
			draw_rect(rect, accent, false, 2)
	for p in blue_paddles:
		_draw_paddle(p, BLUE)
	for p in red_paddles:
		_draw_paddle(p, RED)
	for extra_puck in bonus_pucks:
		draw_circle(extra_puck, PUCK_RADIUS, _puck_color().darkened(0.12))
		draw_circle(extra_puck, 7, CREAM)
	draw_circle(puck, PUCK_RADIUS, _puck_color())
	draw_circle(puck, 8, _puck_color().lightened(0.18))
	if event_remaining > 0.0:
		draw_string(ThemeDB.fallback_font, Vector2(0, board_rect.end.y + 25), "SPEED SURGE  •  " + str(ceili(event_remaining)) + "s", HORIZONTAL_ALIGNMENT_CENTER, s.x, 14, accent)
	elif practice_mode:
		draw_string(ThemeDB.fallback_font, Vector2(0, board_rect.end.y + 25), "PRACTICE  •  DRAG YOUR STRIKER", HORIZONTAL_ALIGNMENT_CENTER, s.x, 14, GOLD)
	if paused or finished:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.72))
		draw_string(ThemeDB.fallback_font, Vector2(0, mid.y), "MATCH FINISHED" if finished else "PAUSED", HORIZONTAL_ALIGNMENT_CENTER, s.x, 30, accent)
	if rotate_view:
		draw_set_transform(Vector2.ZERO, 0.0)

func _draw_paddle(pos: Vector2, color: Color) -> void:
	draw_circle(pos + Vector2(0, 3), PADDLE_RADIUS + 1, Color(0, 0, 0, 0.45))
	draw_circle(pos, PADDLE_RADIUS, color.darkened(0.35))
	draw_circle(pos, PADDLE_RADIUS - 5, color)
	if paddle_skin == "Double Ring":
		draw_arc(pos, PADDLE_RADIUS - 8, 0, TAU, 48, _accent_color(), 2)
		draw_arc(pos, PADDLE_RADIUS - 14, 0, TAU, 48, CREAM, 1)
	elif paddle_skin == "Royal":
		draw_circle(pos, 13, _accent_color())
		draw_circle(pos, 7, CREAM)
	else:
		draw_circle(pos, 8, CREAM)

func toggle_pause() -> void:
	paused = not paused
	if is_instance_valid(pause_button):
		pause_button.text = "RESUME" if paused else "PAUSE"
	queue_redraw()
