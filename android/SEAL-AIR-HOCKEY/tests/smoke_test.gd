extends SceneTree

const Arena = preload("res://scripts/arena.gd")

func _initialize() -> void:
	var watchdog := create_timer(60.0)
	watchdog.timeout.connect(_on_watchdog_timeout)
	call_deferred("_run_tests")

func _on_watchdog_timeout() -> void:
	push_error("SMOKE TEST TIMED OUT")
	quit(1)

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error("SMOKE TEST FAILED: " + message)
		quit(1)
		return false
	return true

func _run_tests() -> void:
	var arena = Arena.new()
	arena.mode_name = "Team Battle"
	arena.play_style = "Challenge Play"
	arena.opponent = "Same Phone"
	arena.team_format = "2v2"
	root.add_child(arena)

	if not _check(arena.red_paddles.size() == 2, "2v2 must create two red strikers"):
		return
	if not _check(arena.blue_paddles.size() == 2, "2v2 must create two blue strikers"):
		return
	if not _check(arena.bonus_pucks.size() == 1, "Challenge Play must create a second puck"):
		return
	if not _check(arena.obstacles.size() == 4, "Challenge Play must create arena barriers"):
		return

	var red_slot: Vector2i = arena._choose_paddle(arena.red_paddles[0])
	var blue_slot: Vector2i = arena._choose_paddle(arena.blue_paddles[0])
	if not _check(red_slot == Vector2i(1, 0), "Lower half must control red striker"):
		return
	if not _check(blue_slot == Vector2i(0, 0), "Upper half must control blue striker"):
		return
	arena.finger_to_paddle[10] = red_slot
	var second_red_slot: Vector2i = arena._choose_paddle(arena.red_paddles[0])
	if not _check(second_red_slot == Vector2i(1, 1), "Second simultaneous red touch must receive the other striker"):
		return
	arena.finger_to_paddle[11] = blue_slot
	var second_blue_slot: Vector2i = arena._choose_paddle(arena.blue_paddles[0])
	if not _check(second_blue_slot == Vector2i(0, 1), "Second simultaneous blue touch must receive the other striker"):
		return
	arena.finger_to_paddle.clear()

	if not _check(arena.PADDLE_RADIUS == 84.0, "Striker radius must use the second size increase"):
		return
	if not _check(arena.PUCK_RADIUS == 19.0, "Puck radius must be enlarged"):
		return
	var old_position: Vector2 = arena.red_paddles[0]
	var requested_position := Vector2(240.0, arena.board_rect.get_center().y + 90.0)
	arena._set_paddle_target(1, 0, requested_position)
	if not _check(arena.red_paddles[0] == arena.red_targets[0], "Live sensitivity must move the striker immediately"):
		return
	if not _check(arena.red_paddles[0] != old_position, "Live sensitivity must update the visible striker position"):
		return

	var striker: Vector2 = arena.red_paddles[0]
	arena.puck = striker + Vector2(50.0, 0.0)
	arena.puck_velocity = Vector2(-120.0, 0.0)
	arena._collide_paddle(striker, 1, Vector2.ZERO)
	if not _check(arena.puck_velocity.x > 0.0, "An approaching puck must bounce away from the striker"):
		return
	if not _check(arena.puck.distance_to(striker) >= arena.PADDLE_RADIUS + arena.PUCK_RADIUS, "Collision resolution must separate overlapping puck and striker"):
		return
	var slow_hit_speed := arena.puck_velocity.length()
	arena.puck = striker + Vector2(50.0, 0.0)
	arena.puck_velocity = Vector2(-120.0, 0.0)
	arena._collide_paddle(striker, 1, Vector2(-650.0, 0.0))
	if not _check(arena.puck_velocity.length() > slow_hit_speed, "A faster striker hit must create a faster puck"):
		return
	var bounced_velocity: Vector2 = arena.puck_velocity
	arena._collide_paddle(striker, 1, Vector2.ZERO)
	if not _check(arena.puck_velocity.is_equal_approx(bounced_velocity), "A separated puck must not receive repeated collision impulses"):
		return

	arena._capture_replay(0.081)
	if not _check(arena.replay_frames.size() == 1, "Replay capture must store a frame"):
		return

	arena.opponent = "Computer"
	arena.mode_name = "Classic Match"
	arena.difficulty = "Impossible"
	arena.puck = Vector2(arena.board_rect.get_center().x + 90.0, arena.board_rect.position.y + 250.0)
	arena.puck_velocity = Vector2(220.0, -420.0)
	arena._update_ai(0.016)
	if not _check(arena.blue_targets[0].x >= arena.board_rect.position.x + arena.PADDLE_RADIUS, "Impossible AI must predict and clamp its interception"):
		return
	if not _check(arena.ai_speed >= 1500.0, "Impossible AI must use the highest reaction speed"):
		return

	arena.team_format = "2v1"
	arena._setup_paddles()
	if not _check(arena.red_paddles.size() == 2, "2v1 must keep two red strikers"):
		return
	if not _check(arena.blue_paddles.size() == 1, "2v1 must create one blue striker"):
		return

	arena.target_score = 1
	arena.red_score = 1
	arena._on_goal()
	if not _check(arena.finished, "Match must finish at the selected target"):
		return

	arena.queue_free()
	print("SEAL AIR HOCKEY smoke tests passed.")
	quit(0)
