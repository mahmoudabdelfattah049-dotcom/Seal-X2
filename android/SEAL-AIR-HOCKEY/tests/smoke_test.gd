extends SceneTree

const Arena = preload("res://scripts/arena.gd")

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	var arena = Arena.new()
	arena.mode_name = "Team Battle"
	arena.play_style = "Challenge Play"
	arena.opponent = "Same Phone"
	arena.team_format = "2v2"
	root.add_child(arena)
	await process_frame

	assert(arena.red_paddles.size() == 2, "2v2 must create two red strikers")
	assert(arena.blue_paddles.size() == 2, "2v2 must create two blue strikers")
	assert(arena.bonus_pucks.size() == 1, "Challenge Play must create a second puck")
	assert(arena.obstacles.size() == 4, "Challenge Play must create arena barriers")

	var red_slot: Vector2i = arena._choose_paddle(arena.red_paddles[0])
	var blue_slot: Vector2i = arena._choose_paddle(arena.blue_paddles[0])
	assert(red_slot == Vector2i(1, 0), "Lower half must control red striker")
	assert(blue_slot == Vector2i(0, 0), "Upper half must control blue striker")

	arena._capture_replay(0.081)
	assert(arena.replay_frames.size() == 1, "Replay capture must store a frame")

	arena.team_format = "2v1"
	arena._setup_paddles()
	assert(arena.red_paddles.size() == 2, "2v1 must keep two red strikers")
	assert(arena.blue_paddles.size() == 1, "2v1 must create one blue striker")

	arena.target_score = 1
	arena.red_score = 1
	arena._on_goal()
	assert(arena.finished, "Match must finish at the selected target")

	arena.queue_free()
	print("SEAL AIR HOCKEY smoke tests passed.")
	quit(0)
