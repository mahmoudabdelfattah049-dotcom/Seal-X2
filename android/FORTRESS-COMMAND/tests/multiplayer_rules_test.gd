extends SceneTree

const MatchRules = preload("res://scripts/match_rules.gd")

func _initialize() -> void:
	var solo := MatchRules.split_team_gold(900, [1])
	assert(solo[1] == 900)
	var duo := MatchRules.split_team_gold(900, [1, 2])
	assert(duo[1] == 450 and duo[2] == 450)
	var uneven_duo := MatchRules.split_team_gold(901, [1, 2])
	assert(uneven_duo[1] + uneven_duo[2] == 901)
	assert(abs(uneven_duo[1] - uneven_duo[2]) == 1)
	var trio := MatchRules.split_team_gold(1000, [3, 1, 2])
	assert(trio[1] + trio[2] + trio[3] == 1000)
	assert(trio[1] >= trio[2] and trio[2] >= trio[3])
	var empty := MatchRules.split_team_gold(900, [])
	assert(empty.is_empty())
	print("MULTIPLAYER RULES TESTS PASSED")
	quit()
