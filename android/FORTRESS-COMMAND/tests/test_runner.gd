extends Node

const MatchRules = preload("res://scripts/match_rules.gd")
const MatchController = preload("res://scripts/lan_match_controller.gd")

func _ready() -> void:
	if not _test_economy_rules():
		get_tree().quit(1)
		return
	if not _test_battle_rules():
		get_tree().quit(1)
		return
	print("PASS: LAN economy, team budget split, walls, combat and snapshots")
	get_tree().quit(0)

func _test_economy_rules() -> bool:
	var roster: Array = [
		{"id":1, "name":"Host", "team":1},
		{"id":2, "name":"Player 2", "team":1},
		{"id":3, "name":"Player 3", "team":2}
	]
	var split: Array = MatchRules.split_team_budget(roster, 2400)
	if int(split[0].starting_gold) != 1200 or int(split[1].starting_gold) != 1200 or int(split[2].starting_gold) != 2400:
		push_error("Team starting gold was not divided evenly.")
		return false
	var game = MatchController.new()
	game.setup({"mode":"TEAMS", "players":split})
	if int(game.wallets["1"]) != 1200 or int(game.wallets["2"]) != 1200 or int(game.wallets["3"]) != 2400:
		push_error("Player wallets were not independent.")
		return false
	for i in range(12):
		if not game.command(1, {"type":"hire_worker"}):
			push_error("Worker hiring failed before the 12-worker cap.")
			return false
	if game.command(1, {"type":"hire_worker"}) or int(game.workers["1"]) != 12:
		push_error("Worker cap did not stop at 12.")
		return false
	if int(game.workers["2"]) != 0 or int(game.wallets["2"]) != 1200:
		push_error("One player's hiring affected a teammate.")
		return false
	return true

func _test_battle_rules() -> bool:
	var game = MatchController.new()
	game.setup({
		"mode":"DUEL",
		"players":[
			{"id":1, "name":"Host", "team":1, "starting_gold":2400},
			{"id":2, "name":"Guest", "team":2, "starting_gold":2400}
		]
	})
	if not game.command(1, {"type":"build", "building":"wall", "cell":Vector2i(5, 6)}):
		push_error("Team 1 wall placement failed.")
		return false
	if not game.command(2, {"type":"build", "building":"wall", "cell":Vector2i(6, 1)}):
		push_error("Team 2 wall placement failed.")
		return false
	if not game.command(1, {"type":"upgrade_wall"}) or int(game.team_wall_level["1"]) != 2:
		push_error("Shared team wall upgrade failed.")
		return false
	if not game.command(1, {"type":"deploy_unit", "unit":"recruit", "cell":Vector2i(4, 1)}):
		push_error("Team 1 unit deployment failed.")
		return false
	if not game.command(2, {"type":"deploy_unit", "unit":"recruit", "cell":Vector2i(7, 6)}):
		push_error("Team 2 unit deployment failed.")
		return false
	for i in range(60):
		game.tick(0.5)
	var enemy_wall_damaged := false
	for building in game.structures:
		if building.kind == "wall" and int(building.team_id) == 2:
			enemy_wall_damaged = float(building.hp) < float(building.max_hp)
			break
	if not enemy_wall_damaged:
		push_error("Units did not damage the opposing wall.")
		return false
	var replica = MatchController.new()
	replica.setup({"mode":"DUEL", "players":[]})
	replica.load_snapshot(game.get_snapshot())
	if replica.units.size() != game.units.size() or replica.team_base_hp != game.team_base_hp:
		push_error("Host snapshot could not be restored.")
		return false
	return true
