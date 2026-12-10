extends RefCounted
class_name MatchRules

static func split_team_gold(total_gold: int, member_ids: Array) -> Dictionary:
	var result: Dictionary = {}
	if member_ids.is_empty():
		return result
	var sorted_ids := member_ids.duplicate()
	sorted_ids.sort()
	var base_share := int(floor(float(total_gold) / float(sorted_ids.size())))
	var remainder := total_gold - base_share * sorted_ids.size()
	for player_id in sorted_ids:
		var share := base_share
		if remainder > 0:
			share += 1
			remainder -= 1
		result[int(player_id)] = share
	return result
