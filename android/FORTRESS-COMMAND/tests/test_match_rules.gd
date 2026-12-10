extends SceneTree

const MatchRules = preload("res://scripts/match_rules.gd")

func _initialize() -> void:
	_assert_split(900, [1], {1: 900})
	_assert_split(900, [1, 2], {1: 450, 2: 450})
	_assert_split(900, [1, 2, 3], {1: 300, 2: 300, 3: 300})
	_assert_split(900, [1, 2, 3, 4], {1: 225, 2: 225, 3: 225, 4: 225})
	_assert_split(901, [2, 1], {1: 451, 2: 450})
	_assert_split(1000, [4, 2, 1], {1: 334, 2: 333, 4: 333})
	assert(MatchRules.split_team_gold(900, []).is_empty(), "Empty team must not receive money.")
	print("MATCH RULES TESTS PASSED")
	quit(0)

func _assert_split(total: int, members: Array, expected: Dictionary) -> void:
	var actual: Dictionary = MatchRules.split_team_gold(total, members)
	assert(actual == expected, "Unexpected team split: %s != %s" % [actual, expected])
	var sum := 0
	for value in actual.values():
		sum += int(value)
	assert(sum == total, "Team allocation must preserve every gold coin.")
	var shares: Array = actual.values()
	if shares.size() > 1:
		shares.sort()
		assert(int(shares[-1]) - int(shares[0]) <= 1, "Team shares must differ by at most one gold.")
