extends RefCounted

static func split_team_budget(roster: Array, budget: int) -> Array:
	var result: Array = roster.duplicate(true)
	var team_sizes: Dictionary = {}
	for player in result:
		var team_id := int(player.get("team", 1))
		team_sizes[team_id] = int(team_sizes.get(team_id, 0)) + 1
	for i in range(result.size()):
		var player: Dictionary = result[i]
		var divisor := maxi(1, int(team_sizes.get(int(player.get("team", 1)), 1)))
		player["starting_gold"] = int(floor(float(budget) / float(divisor)))
		player["mine_workers"] = 0
		result[i] = player
	return result
