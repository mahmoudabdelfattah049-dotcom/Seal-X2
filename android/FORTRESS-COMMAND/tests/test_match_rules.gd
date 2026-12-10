extends SceneTree

const MatchController = preload("res://scripts/lan_match_controller.gd")

func _initialize() -> void:
	var match_game = MatchController.new()
	match_game.setup({
		"mode":"DUEL",
		"players":[
			{"id":1, "name":"Host", "team":1, "starting_gold":2400},
			{"id":2, "name":"Guest", "team":2, "starting_gold":2400}
		]
	})
	if not match_game.command(1, {"type":"build", "building":"wall", "cell":Vector2i(5, 6)}):
		_fail("Team 1 wall placement failed.")
		return
	if not match_game.command(2, {"type":"build", "building":"wall", "cell":Vector2i(6, 1)}):
		_fail("Team 2 wall placement failed.")
		return
	if not match_game.command(1, {"type":"upgrade_wall"}):
		_fail("Team wall upgrade failed.")
		return
	if int(match_game.team_wall_level["1"]) != 2:
		_fail("Team wall level was not shared.")
		return
	if not match_game.command(1, {"type":"deploy_unit", "unit":"recruit", "cell":Vector2i(4, 1)}):
		_fail("Team 1 tank deployment failed.")
		return
	if not match_game.command(2, {"type":"deploy_unit", "unit":"tank", "cell":Vector2i(7, 6)}):
		_fail("Team 2 tank deployment failed.")
		return
	for i in range(60):
		match_game.tick(0.5)
	var enemy_wall_engaged := true
	for building in match_game.structures:
		if building.kind == "wall" and int(building.team_id) == 2:
			enemy_wall_engaged = float(building.hp) < float(building.max_hp)
			break
	if not enemy_wall_engaged:
		_fail("Units did not engage the opposing wall.")
		return
	var snapshot: Dictionary = match_game.get_snapshot()
	var replica = MatchController.new()
	replica.setup({"mode":"DUEL", "players":[]})
	replica.load_snapshot(snapshot)
	if replica.units.size() != match_game.units.size() or replica.team_base_hp != match_game.team_base_hp:
		_fail("Match snapshot replication failed.")
		return
	print("PASS: shared team walls, upgrades, unit deployment, wall combat and snapshots")
	quit(0)

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
