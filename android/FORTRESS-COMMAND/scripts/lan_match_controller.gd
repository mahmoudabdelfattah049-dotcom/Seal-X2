extends RefCounted

const WORKER_COST := 100
const WORKER_RATE := 0.8
const MAX_WORKERS := 12
const BUILDINGS := {
	"tower": {"cost":180, "hp":360, "damage":28.0, "range":0.20, "rate":0.8, "build_time":18.0},
	"wall": {"cost":90, "hp":900, "damage":0.0, "range":0.0, "rate":1.0, "build_time":0.0},
	"barracks": {"cost":260, "hp":620, "damage":0.0, "range":0.0, "rate":1.0, "build_time":25.0},
	"fort": {"cost":450, "hp":1800, "damage":0.0, "range":0.0, "rate":1.0, "build_time":40.0},
	"cannon": {"cost":650, "hp":520, "damage":105.0, "range":0.26, "rate":2.2, "build_time":50.0}
}
const UNITS := {
	"recruit": {"name":"Recruit", "role":"Melee", "cost":90, "hp":105.0, "damage":13.0, "range":0.035, "rate":1.0, "speed":0.12, "armor":0.0},
	"swordsman": {"name":"Swordsman", "role":"Melee", "cost":165, "hp":210.0, "damage":29.0, "range":0.045, "rate":0.9, "speed":0.10, "armor":2.0},
	"guardian": {"name":"Shield Guard", "role":"Defender", "cost":210, "hp":390.0, "damage":15.0, "range":0.035, "rate":1.2, "speed":0.07, "armor":8.0},
	"archer": {"name":"Archer", "role":"Ranged", "cost":190, "hp":95.0, "damage":24.0, "range":0.15, "rate":1.25, "speed":0.08, "armor":0.0},
	"crossbow": {"name":"Crossbow", "role":"Ranged", "cost":285, "hp":125.0, "damage":43.0, "range":0.19, "rate":1.65, "speed":0.07, "armor":1.0},
	"scout_car": {"name":"Scout Car", "role":"Vehicle", "cost":390, "hp":310.0, "damage":34.0, "range":0.10, "rate":0.95, "speed":0.17, "armor":5.0},
	"tank": {"name":"Battle Tank", "role":"Heavy Vehicle", "cost":720, "hp":760.0, "damage":105.0, "range":0.13, "rate":2.0, "speed":0.065, "armor":18.0},
	"apc": {"name":"Armored Carrier", "role":"Support Vehicle", "cost":560, "hp":620.0, "damage":28.0, "range":0.09, "rate":1.0, "speed":0.08, "armor":15.0},
	"elite": {"name":"Elite Veteran", "role":"Elite", "cost":520, "hp":430.0, "damage":72.0, "range":0.09, "rate":0.85, "speed":0.09, "armor":10.0},
	"warden": {"name":"Boss Warden", "role":"Boss Unit", "cost":1350, "hp":1550.0, "damage":165.0, "range":0.13, "rate":2.1, "speed":0.045, "armor":32.0},
	"colossus": {"name":"Siege Colossus", "role":"Boss Vehicle", "cost":2250, "hp":2750.0, "damage":290.0, "range":0.18, "rate":3.0, "speed":0.028, "armor":48.0}
}

var config: Dictionary = {}
var players: Dictionary = {}
var wallets: Dictionary = {}
var workers: Dictionary = {}
var mine_alive: Dictionary = {}
var team_base_hp: Dictionary = {}
var team_wall_level: Dictionary = {}
var structures: Array[Dictionary] = []
var units: Array[Dictionary] = []
var next_entity_id := 1
var ai_clock := 0.0
var ended := false
var winner_team := 0
var elapsed := 0.0

func setup(match_config: Dictionary) -> void:
	config = match_config.duplicate(true)
	players.clear()
	wallets.clear()
	workers.clear()
	mine_alive.clear()
	team_base_hp.clear()
	team_wall_level.clear()
	structures.clear()
	units.clear()
	next_entity_id = 1
	ended = false
	winner_team = 0
	elapsed = 0.0
	var teammate_slots: Dictionary = {}
	for player_data in config.get("players", []):
		var player_id := int(player_data.get("id", 0))
		var key := str(player_id)
		var team_id := int(player_data.get("team", 1))
		players[key] = player_data.duplicate(true)
		wallets[key] = float(player_data.get("starting_gold", 0))
		workers[key] = 0
		mine_alive[key] = true
		team_base_hp[str(team_id)] = 2000.0
		team_wall_level[str(team_id)] = 1
		var slot := int(teammate_slots.get(str(team_id), 0))
		teammate_slots[str(team_id)] = slot + 1
		var mine_x := 2 + (slot % 2) if team_id == 1 else 9 - (slot % 2)
		var mine_y := 2 + (slot % 4)
		structures.append({
			"id": next_entity_id, "kind":"mine", "owner_id":player_id, "team_id":team_id,
			"cell":Vector2i(mine_x, mine_y), "lane":float(mine_y) / 8.0,
			"hp":900.0, "max_hp":900.0, "complete":true, "build_remaining":0.0
		})
		next_entity_id += 1
	if str(config.get("mode", "")) == "VS_AI":
		var ai_data: Dictionary = {}
		for player_data in config.get("players", []):
			if int(player_data.get("id", 0)) == -1:
				ai_data = player_data
		if not ai_data.is_empty():
			workers["-1"] = 0
			mine_alive["-1"] = true
			wallets["-1"] = float(ai_data.get("starting_gold", 0))

func command(player_id: int, action: Dictionary) -> bool:
	if ended or not players.has(str(player_id)):
		return false
	var player: Dictionary = players[str(player_id)]
	var team_id := int(player.get("team", 1))
	var wallet := float(wallets.get(str(player_id), 0.0))
	match str(action.get("type", "")):
		"hire_worker":
			if not bool(mine_alive.get(str(player_id), false)) or int(workers.get(str(player_id), 0)) >= MAX_WORKERS or wallet < WORKER_COST:
				return false
			wallet -= WORKER_COST
			workers[str(player_id)] = int(workers.get(str(player_id), 0)) + 1
		"upgrade_wall":
			var level := int(team_wall_level.get(str(team_id), 1))
			if level >= 25:
				return false
			var cost := int(round(180.0 * pow(float(level), 1.22)))
			if wallet < cost:
				return false
			wallet -= cost
			level += 1
			team_wall_level[str(team_id)] = level
			var hp_scale := 1.0 + 0.28 * float(level - 1)
			for i in range(structures.size()):
				var structure: Dictionary = structures[i]
				if structure.kind == "wall" and int(structure.team_id) == team_id:
					var old_max := maxf(1.0, float(structure.max_hp))
					var ratio := clampf(float(structure.hp) / old_max, 0.0, 1.0)
					structure.max_hp = 900.0 * hp_scale
					structure.hp = structure.max_hp * ratio
					structure.level = level
					structures[i] = structure
		"build":
			var kind := str(action.get("building", ""))
			var cell: Vector2i = action.get("cell", Vector2i.ZERO)
			if kind in ["wall_arrow", "wall_launcher"]:
				var weapon_cost := 120 if kind == "wall_arrow" else 300
				var wall_index := -1
				for i in range(structures.size()):
					if structures[i].kind == "wall" and int(structures[i].team_id) == team_id and structures[i].cell == cell:
						wall_index = i
						break
				if wall_index < 0 or wallet < weapon_cost:
					return false
				var wall: Dictionary = structures[wall_index]
				if not str(wall.get("weapon", "")).is_empty():
					return false
				wallet -= weapon_cost
				wall.weapon = kind
				wall.weapon_damage = 32.0 if kind == "wall_arrow" else 95.0
				wall.weapon_range = 0.20 if kind == "wall_arrow" else 0.27
				wall.weapon_rate = 0.9 if kind == "wall_arrow" else 2.0
				wall.weapon_cd = 0.0
				structures[wall_index] = wall
			else:
				if not BUILDINGS.has(kind):
					return false
				var data: Dictionary = BUILDINGS[kind]
				if wallet < int(data.cost) or _construction_count(player_id) >= 2:
					return false
				if not _valid_cell(cell, team_id, kind):
					return false
				wallet -= int(data.cost)
				var duration := float(data.build_time)
				var wall_scale := 1.0 + 0.28 * float(int(team_wall_level.get(str(team_id), 1)) - 1) if kind == "wall" else 1.0
				var hp := float(data.hp) * wall_scale
				structures.append({"id":next_entity_id, "kind":kind, "owner_id":player_id, "team_id":team_id, "cell":cell, "lane":float(cell.y) / 8.0, "hp":hp, "max_hp":hp, "level":int(team_wall_level.get(str(team_id), 1)), "complete":duration <= 0.0, "build_remaining":duration, "attack_cd":0.0})
				next_entity_id += 1
		"deploy_unit":
			var unit_key := str(action.get("unit", ""))
			if not UNITS.has(unit_key):
				return false
			var unit_data: Dictionary = UNITS[unit_key]
			var spawn_cell: Vector2i = action.get("cell", Vector2i.ZERO)
			if wallet < int(unit_data.cost) or not _valid_spawn(spawn_cell, team_id):
				return false
			wallet -= int(unit_data.cost)
			var progress := float(spawn_cell.x) / 12.0 if team_id == 1 else float(12 - spawn_cell.x) / 12.0
			units.append({
				"id":next_entity_id, "owner_id":player_id, "team_id":team_id, "key":unit_key,
				"name":unit_data.name, "role":unit_data.role, "hp":unit_data.hp, "max_hp":unit_data.hp,
				"damage":unit_data.damage, "range":unit_data.range, "rate":unit_data.rate,
				"speed":unit_data.speed, "armor":unit_data.armor, "progress":progress,
				"lane":float(spawn_cell.y) / 8.0, "cooldown":0.2, "stance":"attack", "is_lan_unit":true
			})
			next_entity_id += 1
		"stance":
			var stance := str(action.get("stance", "attack"))
			if stance not in ["attack", "defend"]:
				return false
			for i in range(units.size()):
				var unit: Dictionary = units[i]
				if int(unit.owner_id) == player_id:
					unit.stance = stance
					units[i] = unit
		_:
			return false
	wallets[str(player_id)] = wallet
	return true

func tick(delta: float) -> void:
	if ended:
		return
	elapsed += delta
	for key in wallets.keys():
		if bool(mine_alive.get(str(key), false)):
			wallets[key] = float(wallets[key]) + float(workers.get(key, 0)) * WORKER_RATE * delta
	for i in range(structures.size()):
		var structure: Dictionary = structures[i]
		if not bool(structure.get("complete", true)):
			structure.build_remaining = maxf(0.0, float(structure.build_remaining) - delta)
			if structure.build_remaining <= 0.0:
				structure.complete = true
			structures[i] = structure
	_simulate_units(delta)
	_simulate_defenses(delta)
	if str(config.get("mode", "")) == "VS_AI":
		_simulate_ai(delta)
	_check_victory()

func _simulate_units(delta: float) -> void:
	for i in range(units.size()):
		var unit: Dictionary = units[i]
		unit.cooldown = maxf(0.0, float(unit.cooldown) - delta)
		var team_id := int(unit.team_id)
		var world_x := _world_x(unit)
		var target_index := -1
		var best_distance := 999.0
		for j in range(units.size()):
			if j == i or int(units[j].team_id) == team_id or float(units[j].hp) <= 0.0:
				continue
			var distance := absf(world_x - _world_x(units[j])) + absf(float(unit.lane) - float(units[j].lane)) * 0.25
			if distance <= float(unit.range) + 0.035 and distance < best_distance:
				best_distance = distance
				target_index = j
		if target_index >= 0:
			if float(unit.cooldown) <= 0.0:
				var target: Dictionary = units[target_index]
				target.hp = float(target.hp) - maxf(1.0, float(unit.damage) - float(target.armor))
				if target.hp <= 0.0:
					var killer_owner := str(unit.owner_id)
					wallets[killer_owner] = float(wallets.get(killer_owner, 0.0)) + 15.0
				units[target_index] = target
				unit.cooldown = float(unit.rate)
			units[i] = unit
			continue
		var wall_index := _blocking_wall_index(team_id, world_x, float(unit.lane))
		if wall_index >= 0:
			if float(unit.cooldown) <= 0.0:
				var wall: Dictionary = structures[wall_index]
				wall.hp = float(wall.hp) - float(unit.damage)
				if wall.hp <= 0.0:
					structures.remove_at(wall_index)
				else:
					structures[wall_index] = wall
				unit.cooldown = float(unit.rate)
			units[i] = unit
			continue
		var target_structure := _nearest_enemy_structure(team_id, world_x, float(unit.lane))
		if target_structure >= 0:
			var structure: Dictionary = structures[target_structure]
			var structure_distance := absf(float(structure.cell.x) / 12.0 - world_x) + absf(float(structure.lane) - float(unit.lane)) * 0.25
			if structure_distance < 0.065:
				if float(unit.cooldown) <= 0.0:
					structure.hp = float(structure.hp) - float(unit.damage)
					if structure.hp <= 0.0:
						if structure.kind == "mine":
							mine_alive[str(structure.owner_id)] = false
							workers[str(structure.owner_id)] = 0
						structures.remove_at(target_structure)
					else:
						structures[target_structure] = structure
					unit.cooldown = float(unit.rate)
				units[i] = unit
				continue
		if str(unit.stance) == "attack":
			unit.progress = minf(0.96, float(unit.progress) + float(unit.speed) * delta)
		if float(unit.progress) >= 0.94 and float(unit.cooldown) <= 0.0:
			var enemy_team := 2 if team_id == 1 else 1
			team_base_hp[str(enemy_team)] = maxf(0.0, float(team_base_hp.get(str(enemy_team), 2000.0)) - _base_damage_after_walls(enemy_team, float(unit.damage)))
			unit.cooldown = float(unit.rate)
		units[i] = unit
	for i in range(units.size() - 1, -1, -1):
		if float(units[i].hp) <= 0.0:
			units.remove_at(i)

func _base_damage_after_walls(team_id: int, raw_damage: float) -> float:
	var wall_count := 0
	for building in structures:
		if building.kind == "wall" and int(building.team_id) == team_id:
			wall_count += 1
	var level := int(team_wall_level.get(str(team_id), 1))
	var reduction := minf(0.85, float(wall_count) * 0.08 + float(level - 1) * 0.01) if wall_count > 0 else 0.0
	return raw_damage * (1.0 - reduction)

func _nearest_enemy_structure(team_id: int, world_x: float, lane: float) -> int:
	var best_index := -1
	var best_distance := 0.12
	for i in range(structures.size()):
		var building: Dictionary = structures[i]
		if int(building.team_id) == team_id or not bool(building.get("complete", true)):
			continue
		var distance := absf(float(building.cell.x) / 12.0 - world_x) + absf(float(building.lane) - lane) * 0.25
		if distance < best_distance:
			best_distance = distance
			best_index = i
	return best_index

func _simulate_defenses(delta: float) -> void:
	for i in range(structures.size()):
		var building: Dictionary = structures[i]
		var kind := str(building.kind)
		var has_wall_weapon := kind == "wall" and not str(building.get("weapon", "")).is_empty()
		if not bool(building.get("complete", true)) or (not ["tower", "cannon"].has(kind) and not has_wall_weapon):
			continue
		building.attack_cd = maxf(0.0, float(building.get("attack_cd", building.get("weapon_cd", 0.0))) - delta)
		if float(building.attack_cd) > 0.0:
			structures[i] = building
			continue
		var building_x := float(building.cell.x) / 12.0
		var best_index := -1
		var best_distance := 999.0
		for j in range(units.size()):
			if int(units[j].team_id) == int(building.team_id):
				continue
			var distance := absf(building_x - _world_x(units[j])) + absf(float(building.lane) - float(units[j].lane)) * 0.25
			var attack_range := float(building.weapon_range) if has_wall_weapon else float(BUILDINGS[kind].range)
			if distance <= attack_range and distance < best_distance:
				best_distance = distance
				best_index = j
		if best_index >= 0:
			var target: Dictionary = units[best_index]
			var attack_damage := float(building.weapon_damage) if has_wall_weapon else float(BUILDINGS[kind].damage)
			target.hp = float(target.hp) - attack_damage
			if target.hp <= 0.0:
				units.remove_at(best_index)
			else:
				units[best_index] = target
			building.attack_cd = float(building.weapon_rate) if has_wall_weapon else float(BUILDINGS[kind].rate)
		structures[i] = building

func _simulate_ai(delta: float) -> void:
	ai_clock += delta
	if ai_clock < 7.0:
		return
	ai_clock = 0.0
	var ai_wallet := float(wallets.get("-1", 0.0))
	if bool(mine_alive.get("-1", false)) and int(workers.get("-1", 0)) < 12 and ai_wallet >= WORKER_COST:
		workers["-1"] = int(workers.get("-1", 0)) + 1
		wallets["-1"] = ai_wallet - WORKER_COST
		return
	var ai_wall_count := 0
	var ai_tower_count := 0
	for building in structures:
		if int(building.get("team_id", 0)) == 2:
			if building.kind == "wall":
				ai_wall_count += 1
			elif building.kind == "tower":
				ai_tower_count += 1
	if ai_wall_count < 3 and ai_wallet >= int(BUILDINGS.wall.cost):
		var wall_y := 2 + ai_wall_count * 2
		structures.append({"id":next_entity_id, "kind":"wall", "owner_id":-1, "team_id":2, "cell":Vector2i(6, wall_y), "lane":float(wall_y) / 8.0, "hp":900.0, "max_hp":900.0, "level":1, "complete":true, "build_remaining":0.0})
		next_entity_id += 1
		wallets["-1"] = ai_wallet - int(BUILDINGS.wall.cost)
		return
	if ai_tower_count < 1 and ai_wallet >= int(BUILDINGS.tower.cost):
		structures.append({"id":next_entity_id, "kind":"tower", "owner_id":-1, "team_id":2, "cell":Vector2i(8, 4), "lane":0.5, "hp":360.0, "max_hp":360.0, "complete":true, "build_remaining":0.0, "attack_cd":0.0})
		next_entity_id += 1
		wallets["-1"] = ai_wallet - int(BUILDINGS.tower.cost)
		return
	var unit_key := "recruit"
	if ai_wallet >= int(UNITS.tank.cost):
		unit_key = "tank"
	elif ai_wallet >= int(UNITS.swordsman.cost):
		unit_key = "swordsman"
	var data: Dictionary = UNITS[unit_key]
	if ai_wallet < int(data.cost):
		return
	wallets["-1"] = ai_wallet - int(data.cost)
	units.append({"id":next_entity_id, "owner_id":-1, "team_id":2, "key":unit_key, "name":data.name, "role":data.role, "hp":data.hp, "max_hp":data.hp, "damage":data.damage, "range":data.range, "rate":data.rate, "speed":data.speed, "armor":data.armor, "progress":0.08, "lane":0.5, "cooldown":0.2, "stance":"attack", "is_lan_unit":true})
	next_entity_id += 1

func _blocking_wall_index(team_id: int, world_x: float, lane: float) -> int:
	for i in range(structures.size()):
		var building: Dictionary = structures[i]
		if building.kind != "wall" or int(building.team_id) == team_id or not bool(building.get("complete", true)):
			continue
		var wall_x := float(building.cell.x) / 12.0
		if absf(wall_x - world_x) < 0.035 and absf(float(building.lane) - lane) < 0.18:
			return i
	return -1

func _world_x(unit: Dictionary) -> float:
	return float(unit.progress) if int(unit.team_id) == 1 else 1.0 - float(unit.progress)

func _construction_count(player_id: int) -> int:
	var count := 0
	for building in structures:
		if int(building.owner_id) == player_id and not bool(building.get("complete", true)):
			count += 1
	return count

func _valid_cell(cell: Vector2i, team_id: int, kind: String) -> bool:
	if cell.y < 1 or cell.y > 6:
		return false
	if team_id == 1:
		if cell.x < 2 or cell.x > 5:
			return false
		if kind == "wall" and cell.x != 5:
			return false
	else:
		if cell.x < 6 or cell.x > 9:
			return false
		if kind == "wall" and cell.x != 6:
			return false
	for building in structures:
		if building.cell == cell:
			return false
	return true

func _valid_spawn(cell: Vector2i, team_id: int) -> bool:
	if cell.y < 1 or cell.y > 6:
		return false
	return cell.x >= 1 and cell.x <= 5 if team_id == 1 else cell.x >= 6 and cell.x <= 10

func _check_victory() -> void:
	var active_teams: Array[int] = []
	for player in players.values():
		var team_id := int(player.get("team", 1))
		if not active_teams.has(team_id):
			active_teams.append(team_id)
	var defeated: Array[int] = []
	for team_id in active_teams:
		if float(team_base_hp.get(str(team_id), 0.0)) <= 0.0:
			defeated.append(team_id)
	if defeated.size() >= active_teams.size() - 1:
		ended = true
		for team_id in active_teams:
			if not defeated.has(team_id):
				winner_team = team_id

func remove_player(player_id: int) -> void:
	var key := str(player_id)
	if not players.has(key):
		return
	var team_id := int(players[key].get("team", 1))
	players.erase(key)
	wallets.erase(key)
	workers.erase(key)
	mine_alive.erase(key)
	for i in range(structures.size() - 1, -1, -1):
		if int(structures[i].get("owner_id", 0)) == player_id:
			structures.remove_at(i)
	for i in range(units.size() - 1, -1, -1):
		if int(units[i].get("owner_id", 0)) == player_id:
			units.remove_at(i)
	var team_still_active := false
	for player in players.values():
		if int(player.get("team", 1)) == team_id:
			team_still_active = true
	if not team_still_active:
		team_base_hp[str(team_id)] = 0.0
	_check_victory()

func get_snapshot() -> Dictionary:
	return {
		"players": players.duplicate(true),
		"wallets": wallets.duplicate(true),
		"workers": workers.duplicate(true),
		"mine_alive": mine_alive.duplicate(true),
		"team_base_hp": team_base_hp.duplicate(true),
		"team_wall_level": team_wall_level.duplicate(true),
		"structures": structures.duplicate(true),
		"units": units.duplicate(true),
		"ended": ended,
		"winner_team": winner_team,
		"elapsed": elapsed
	}

func load_snapshot(snapshot: Dictionary) -> void:
	players = snapshot.get("players", {}).duplicate(true)
	wallets = snapshot.get("wallets", {}).duplicate(true)
	workers = snapshot.get("workers", {}).duplicate(true)
	mine_alive = snapshot.get("mine_alive", {}).duplicate(true)
	team_base_hp = snapshot.get("team_base_hp", {}).duplicate(true)
	team_wall_level = snapshot.get("team_wall_level", {}).duplicate(true)
	structures.assign(snapshot.get("structures", []))
	units.assign(snapshot.get("units", []))
	ended = bool(snapshot.get("ended", false))
	winner_team = int(snapshot.get("winner_team", 0))
	elapsed = float(snapshot.get("elapsed", 0.0))

func get_view_state(local_team: int) -> Dictionary:
	var friendly: Array[Dictionary] = []
	var hostile: Array[Dictionary] = []
	for unit in units:
		var view_unit: Dictionary = unit.duplicate(true)
		if local_team == 2:
			view_unit.progress = 1.0 - float(unit.progress)
		if int(unit.team_id) == local_team:
			friendly.append(view_unit)
		else:
			hostile.append(view_unit)
	return {"structures":structures.duplicate(true), "friendly_units":friendly, "enemies":hostile, "stage":1}

func get_player_team(player_id: int) -> int:
	var player: Dictionary = players.get(str(player_id), {})
	return int(player.get("team", 1))
