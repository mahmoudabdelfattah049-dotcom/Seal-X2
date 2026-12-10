extends SceneTree

const MatchRules = preload("res://scripts/match_rules.gd")
const MatchController = preload("res://scripts/lan_match_controller.gd")

func _initialize() -> void:
	var roster: Array = [
		{"id":1, "name":"Host", "team":1},
		{"id":2, "name":"Player 2", "team":1},
		{"id":3, "name":"Player 3", "team":2}
	]
	var split: Array = MatchRules.split_team_budget(roster, 2400)
	if int(split[0].starting_gold) != 1200 or int(split[1].starting_gold) != 1200 or int(split[2].starting_gold) != 2400:
		_fail("Starting team budget was not split evenly.")
		return
	var match_game = MatchController.new()
	match_game.setup({"mode":"TEAMS", "players":split})
	if int(match_game.wallets["1"]) != 1200 or int(match_game.wallets["2"]) != 1200 or int(match_game.wallets["3"]) != 2400:
		_fail("Player wallets were not initialized independently.")
		return
	for i in range(12):
		if not match_game.command(1, {"type":"hire_worker"}):
			_fail("Player 1 could not hire worker %d." % (i + 1))
			return
	if match_game.command(1, {"type":"hire_worker"}):
		_fail("Worker limit exceeded 12.")
		return
	if int(match_game.workers["1"]) != 12 or int(match_game.workers["2"]) != 0:
		_fail("Worker counts are not isolated per player.")
		return
	if int(match_game.wallets["2"]) != 1200:
		_fail("Hiring workers changed a teammate's wallet.")
		return
	print("PASS: team budget split, isolated wallets and 12-worker cap")
	quit(0)

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
