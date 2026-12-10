extends Control

const MapViewScript = preload("res://scripts/map_view.gd")
const LobbyPanelScript = preload("res://scripts/lobby_panel.gd")
const STARTING_CASH := 900
const MAX_CONCURRENT_BUILDS := 2
const MAX_WORKERS_PER_PLAYER := 12
const WORKER_COST := 100
const WORKER_RATE := 0.8
const BUILDINGS := {
	"tower": {"name":"Arrow Tower", "cost":180, "hp":360, "damage":28, "range":0.34, "rate":0.8, "build_time":18.0},
	"wall": {"name":"Fortified Wall", "cost":90, "hp":900, "damage":0, "range":0.0, "rate":1.0, "build_time":0.0},
	"barracks": {"name":"Barracks", "cost":260, "hp":620, "damage":0, "range":0.0, "rate":1.0, "build_time":25.0},
	"fort": {"name":"Command Fort", "cost":450, "hp":1800, "damage":0, "range":0.0, "rate":1.0, "build_time":40.0},
	"cannon": {"name":"Cannon Tower", "cost":650, "hp":520, "damage":105, "range":0.43, "rate":2.2, "build_time":50.0},
}
const UNITS := {
	"recruit": {"name":"Recruit", "role":"Melee", "cost":90, "hp":105, "damage":13, "range":0.10, "rate":1.0, "speed":0.12, "armor":0},
	"swordsman": {"name":"Swordsman", "role":"Melee", "cost":165, "hp":210, "damage":29, "range":0.12, "rate":0.9, "speed":0.10, "armor":2},
	"guardian": {"name":"Shield Guard", "role":"Defender", "cost":210, "hp":390, "damage":15, "range":0.10, "rate":1.2, "speed":0.07, "armor":8},
	"archer": {"name":"Archer", "role":"Ranged", "cost":190, "hp":95, "damage":24, "range":0.34, "rate":1.25, "speed":0.08, "armor":0},
	"crossbow": {"name":"Crossbow", "role":"Ranged", "cost":285, "hp":125, "damage":43, "range":0.42, "rate":1.65, "speed":0.07, "armor":1},
	"scout_car": {"name":"Scout Car", "role":"Vehicle", "cost":390, "hp":310, "damage":34, "range":0.27, "rate":0.95, "speed":0.17, "armor":5},
	"tank": {"name":"Battle Tank", "role":"Heavy Vehicle", "cost":720, "hp":760, "damage":105, "range":0.32, "rate":2.0, "speed":0.065, "armor":18},
	"apc": {"name":"Armored Carrier", "role":"Support Vehicle", "cost":560, "hp":620, "damage":28, "range":0.23, "rate":1.0, "speed":0.08, "armor":15},
	"elite": {"name":"Elite Veteran", "role":"Elite", "cost":520, "hp":430, "damage":72, "range":0.22, "rate":0.85, "speed":0.09, "armor":10},
	"warden": {"name":"Boss Warden", "role":"Boss Unit", "cost":1350, "hp":1550, "damage":165, "range":0.30, "rate":2.1, "speed":0.045, "armor":32},
	"colossus": {"name":"Siege Colossus", "role":"Boss Vehicle", "cost":2250, "hp":2750, "damage":290, "range":0.43, "rate":3.0, "speed":0.028, "armor":48}
}

var mode := "COOP"
var cash: float = STARTING_CASH
var mines := 1
var workers := 0
var wall_level := 1
var stage := 1
var base_hp := 2000
var enemies: Array[Dictionary] = []
var structures: Array[Dictionary] = []
var friendly_units: Array[Dictionary] = []
var selected_build := ""
var selected_unit := ""
var command_stance := "defend"
var income_clock := 0.0
var wave_active := false
var wave_cleared := false
var campaign_complete := false
var tower_clock := 0.0
var combat_clock := 0.0
var unit_serial := 0
var map_view
var status_label: Label
var cash_label: Label
var stage_label: Label
var base_label: Label
var message_label: Label
var unit_buttons: Dictionary = {}
var lobby_layer: CanvasLayer
var lobby_panel
var network_match_active := false
var match_config: Dictionary = {}
var local_player_id := 1
var player_economy: Dictionary = {}
var team_wall_levels: Dictionary = {}
var team_base_hp: Dictionary = {}
var team_eliminated: Dictionary = {}
var selected_target_team := 2
var target_team_picker: OptionButton
var match_over := false
var is_vs_computer := false
var ai_clock := 0.0
var match_state_clock := 0.0
var pending_lobby_mode := "AI"
var pending_team_gold := 900

func _ready() -> void:
	NetworkManager.connection_status_changed.connect(_on_network_status)
	NetworkManager.lobby_updated.connect(_on_lobby_updated)
	NetworkManager.match_started.connect(_on_network_match_started)
	NetworkManager.packet_received.connect(_on_network_packet)
	NetworkManager.peer_left.connect(_on_network_peer_left)
	NetworkManager.state_received.connect(_on_network_state)
	_build_interface()
	_build_lobby_overlay()
	_add_starting_mine()
	_start_wave()
	_update_hud()

func _add_starting_mine() -> void:
	var mine_data := {"kind":"mine", "cell":Vector2i(3, 2), "lane":0.3125, "hp":900.0, "max_hp":900.0, "complete":true, "build_remaining":0.0}
	structures.append(mine_data)
	mines = 1
	_refresh_map()

func _build_interface() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 5)
	root.add_theme_stylebox_override("panel", _panel_style(Color("#101a20")))
	add_child(root)

	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 48
	root.add_child(header)
	var title := Label.new()
	title.text = "FORTRESS COMMAND"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	cash_label = _make_label("GOLD 650", 16)
	header.add_child(cash_label)
	stage_label = _make_label("STAGE 1", 16)
	header.add_child(stage_label)
	base_label = _make_label("BASE 100%", 16)
	header.add_child(base_label)

	var mode_bar := HBoxContainer.new()
	root.add_child(mode_bar)
	_add_button(mode_bar, "SOLO SURVIVAL", func(): _set_mode("COOP"))
	_add_button(mode_bar, "LOCAL HOTSPOT", _open_lobby)
	_add_button(mode_bar, "CONQUEST", _open_lobby)
	status_label = _make_label("SOLO SURVIVAL • defend the fortress", 14)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_bar.add_child(status_label)

	map_view = MapViewScript.new()
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view.custom_minimum_size = Vector2(500, 300)
	map_view.cell_pressed.connect(_on_map_cell_pressed)
	root.add_child(map_view)

	var economy_scroll := ScrollContainer.new()
	economy_scroll.custom_minimum_size.y = 48
	economy_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	economy_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(economy_scroll)
	var economy_bar := HBoxContainer.new()
	economy_scroll.add_child(economy_bar)
	
	_add_button(economy_bar, "HIRE WORKER $100", _buy_worker)
	_add_button(economy_bar, "UPGRADE WALL", _upgrade_wall)
	_add_button(economy_bar, "TOWER $180", func(): _select_build("tower"))
	_add_button(economy_bar, "WALL $90", func(): _select_build("wall"))
	_add_button(economy_bar, "BARRACKS $260", func(): _select_build("barracks"))
	_add_button(economy_bar, "FORT $450", func(): _select_build("fort"))
	_add_button(economy_bar, "CANNON $650", func(): _select_build("cannon"))
	_add_button(economy_bar, "WALL ARROWS $120", func(): _select_build("wall_arrow"))
	_add_button(economy_bar, "WALL LAUNCHER $300", func(): _select_build("wall_launcher"))

	var stance_bar := HBoxContainer.new()
	root.add_child(stance_bar)
	_add_button(stance_bar, "DEFEND BASE", func(): _set_stance("defend"))
	_add_button(stance_bar, "ATTACK ENEMY", func(): _set_stance("attack"))
	target_team_picker = OptionButton.new()
	target_team_picker.add_item("TARGET TEAM 1", 1)
	target_team_picker.add_item("TARGET TEAM 2", 2)
	target_team_picker.add_item("TARGET TEAM 3", 3)
	target_team_picker.add_item("TARGET TEAM 4", 4)
	target_team_picker.select(1)
	target_team_picker.item_selected.connect(func(_index: int): _set_target_team(target_team_picker.get_selected_id()))
	stance_bar.add_child(target_team_picker)
	var shop_title := _make_label("ARMY SHOP • choose a unit, then tap the map to deploy", 13)
	root.add_child(shop_title)

	var shop_scroll := ScrollContainer.new()
	shop_scroll.custom_minimum_size.y = 58
	shop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	shop_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(shop_scroll)
	var shop := HBoxContainer.new()
	shop.add_theme_constant_override("separation", 5)
	shop_scroll.add_child(shop)
	for key in UNITS.keys():
		var data: Dictionary = UNITS[key]
		var button := Button.new()
		button.text = "%s\n%dG" % [data.name, data.cost]
		button.custom_minimum_size = Vector2(112, 52)
		button.pressed.connect(func(): _select_unit(key))
		shop.add_child(button)
		unit_buttons[key] = button

	var footer := HBoxContainer.new()
	root.add_child(footer)
	message_label = _make_label("Select a building or unit, then tap the map.", 13)
	message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(message_label)
	_add_button(footer, "NEXT WAVE", func(): _start_wave())
	_add_button(footer, "RESTART RUN", _restart_run)

func _process(delta: float) -> void:
	if not network_match_active or NetworkManager.is_host:
		_tick_construction(delta)
	if network_match_active:
		if NetworkManager.is_host:
			for raw_id in player_economy.keys():
				var economy: Dictionary = player_economy[raw_id]
				if float(economy.get("mine_hp", 0.0)) > 0.0:
					economy.cash = float(economy.cash) + float(economy.workers) * WORKER_RATE * delta
				player_economy[raw_id] = economy
			if player_economy.has(local_player_id):
				var local_data: Dictionary = player_economy[local_player_id]
				cash = float(local_data.cash)
				workers = int(local_data.workers)
				mines = 1 if float(local_data.get("mine_hp", 0.0)) > 0.0 else 0
			match_state_clock += delta
			if match_state_clock >= 0.5:
				match_state_clock = 0.0
				_broadcast_match_state()
				_update_hud()
	else:
		income_clock += delta
		if income_clock >= 1.0:
			income_clock -= 1.0
			if mines > 0:
				cash += float(workers) * WORKER_RATE
			_update_hud()
	if network_match_active and NetworkManager.is_host and mode == "PVP":
		if is_vs_computer and not match_over:
			ai_clock += delta
			if ai_clock >= 1.0:
				ai_clock = 0.0
				_update_computer_opponent()
		combat_clock += delta
		if combat_clock >= 0.2:
			combat_clock = 0.0
			_update_pvp_combat(0.2)
			_pvp_tower_attack(0.2)
	if mode == "COOP" and wave_active and (not network_match_active or NetworkManager.is_host):
		tower_clock += delta
		combat_clock += delta
		if tower_clock >= 0.25:
			tower_clock -= 0.25
			_tower_attack(0.25)
		if combat_clock >= 0.25:
			combat_clock = 0.0
			_update_unit_combat(0.25)
			_update_enemy_combat(0.25)
		for i in range(enemies.size() - 1, -1, -1):
			var enemy: Dictionary = enemies[i]
			var stop_progress := 0.82
			for building in structures:
				if building.kind == "wall" and building.get("complete", true) and absf(float(building.get("lane", 0.5)) - float(enemy.get("lane", 0.5))) <= 0.16:
					stop_progress = 0.58
					break
			if float(enemy.get("progress", 0.0)) < stop_progress:
				enemy.progress = minf(stop_progress, float(enemy.get("progress", 0.0)) + delta * (0.018 + stage * 0.00022))
			enemies[i] = enemy
		if enemies.is_empty():
			wave_active = false
			wave_cleared = true
			if stage >= 100:
				campaign_complete = true
				message_label.text = "VICTORY • THE SIEGE TITAN HAS FALLEN. CAMPAIGN COMPLETE!"
			else:
				var reward := 100 + stage * 14
				if network_match_active and NetworkManager.is_host and player_economy.has(local_player_id):
					var economy: Dictionary = player_economy[local_player_id]
					economy.cash = float(economy.cash) + reward
					player_economy[local_player_id] = economy
					cash = float(economy.cash)
				else:
					cash += reward
				message_label.text = "WAVE CLEARED • +%d GOLD. Build up, then continue." % reward
		if base_hp <= 0:
			wave_active = false
			message_label.text = "FORTRESS LOST • press NEXT WAVE to restart."
		map_view.set_battle_state(structures, enemies, friendly_units, stage)
		_update_hud()


func _tower_attack(delta: float) -> void:
	if enemies.is_empty():
		return
	for building_index in range(structures.size()):
		var building: Dictionary = structures[building_index]
		if not building.get("complete", true):
			continue
		building.attack_cd = maxf(0.0, float(building.get("attack_cd", 0.0)) - delta)
		if float(building.attack_cd) > 0.0:
			structures[building_index] = building
			continue
		var can_fire: bool = bool(["tower", "cannon"].has(building.kind) or (building.kind == "wall" and not str(building.get("weapon", "")).is_empty()))
		if not can_fire:
			continue
		var attack_range := float(building.get("weapon_range", BUILDINGS[building.kind].range if BUILDINGS.has(building.kind) else 0.0))
		var attack_damage := float(building.get("weapon_damage", BUILDINGS[building.kind].damage if BUILDINGS.has(building.kind) else 0.0))
		var attack_rate := float(building.get("weapon_rate", BUILDINGS[building.kind].rate if BUILDINGS.has(building.kind) else 1.0))
		var best_index := -1
		var best_distance := 999.0
		for i in range(enemies.size()):
			var enemy_x := 1.0 - float(enemies[i].get("progress", 0.0))
			var enemy_y := float(enemies[i].get("lane", 0.5))
			var distance := absf(enemy_x - float(building.cell.x) / 12.0) + absf(enemy_y - float(building.get("lane", 0.5))) * 0.35
			if distance < attack_range and distance < best_distance:
				best_distance = distance
				best_index = i
		if best_index >= 0:
			_damage_enemy(best_index, attack_damage)
			building.attack_cd = attack_rate
		structures[building_index] = building

func _update_unit_combat(delta: float) -> void:
	for i in range(friendly_units.size()):
		var unit: Dictionary = friendly_units[i]
		var target_progress := 0.05 if unit.stance == "defend" else 0.42
		if unit.stance == "attack":
			unit.progress = minf(0.82, float(unit.progress) + float(unit.speed) * delta)
		else:
			unit.progress = move_toward(float(unit.progress), target_progress, float(unit.speed) * delta)
		unit.cooldown = maxf(0.0, float(unit.cooldown) - delta)
		if not enemies.is_empty() and float(unit.cooldown) <= 0.0:
			var target_index := -1
			var closest := 999.0
			for j in range(enemies.size()):
				var enemy_position := 1.0 - float(enemies[j].get("progress", 0.0))
				var distance := absf(float(unit.progress) - enemy_position) + absf(float(unit.get("lane", 0.5)) - float(enemies[j].get("lane", 0.5))) * 0.35
				if distance <= float(unit.range) and distance < closest:
					closest = distance
					target_index = j
			if target_index >= 0:
				var barracks_bonus := 1.15 if _has_building("barracks") else 1.0
				_damage_enemy(target_index, float(unit.damage) * barracks_bonus)
				unit.cooldown = float(unit.rate)
		friendly_units[i] = unit


func _active_construction_count() -> int:
	var count := 0
	for building in structures:
		if not building.get("complete", true):
			count += 1
	return count

func _tick_construction(delta: float) -> void:
	var changed := false
	for i in range(structures.size()):
		var building: Dictionary = structures[i]
		if building.get("complete", true):
			continue
		building.build_remaining = maxf(0.0, float(building.get("build_remaining", 0.0)) - delta)
		if building.build_remaining <= 0.0:
			building.complete = true
			message_label.text = "%s construction completed." % BUILDINGS[building.kind].name
		structures[i] = building
		changed = true
	if changed:
		_refresh_map()

func _update_enemy_combat(delta: float) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var enemy: Dictionary = enemies[i]
		enemy.attack_cd = maxf(0.0, float(enemy.get("attack_cd", 0.0)) - delta)
		if float(enemy.attack_cd) > 0.0:
			enemies[i] = enemy
			continue
		var enemy_lane := 1.0 - float(enemy.get("progress", 0.0))
		var target_unit := -1
		var nearest := 0.13
		for j in range(friendly_units.size()):
			var unit: Dictionary = friendly_units[j]
			var distance := absf(float(unit.get("progress", 0.0)) - enemy_lane) + absf(float(unit.get("lane", 0.5)) - float(enemy.get("lane", 0.5))) * 0.35
			if distance < nearest:
				nearest = distance
				target_unit = j
		if target_unit >= 0:
			var unit: Dictionary = friendly_units[target_unit]
			unit.hp = float(unit.hp) - maxf(1.0, float(enemy.get("damage", 10)) - float(unit.get("armor", 0)))
			if unit.hp <= 0.0:
				friendly_units.remove_at(target_unit)
				message_label.text = "%s was defeated!" % unit.get("name", "A unit")
			else:
				friendly_units[target_unit] = unit
			enemy.attack_cd = 0.9
			enemies[i] = enemy
			continue
		var target_building := -1
		var closest_building := 0.11
		for j in range(structures.size()):
			var building: Dictionary = structures[j]
			if not building.get("complete", true):
				continue
			var lane_distance := absf(float(building.get("lane", 0.5)) - float(enemy.get("lane", 0.5)))
			var x_progress := absf(float(building.cell.x) / 12.0 - enemy_lane)
			var distance := x_progress + lane_distance * 0.35
			if distance < closest_building:
				closest_building = distance
				target_building = j
		if target_building >= 0:
			var building: Dictionary = structures[target_building]
			building.hp = float(building.hp) - maxf(1.0, float(enemy.get("damage", 10)) * 0.65)
			if building.hp <= 0.0:
				if building.kind == "mine":
					if network_match_active and NetworkManager.is_host:
						var mine_owner := int(building.get("owner_id", local_player_id))
						if player_economy.has(mine_owner):
							var mine_data: Dictionary = player_economy[mine_owner]
							mine_data.mine_hp = 0.0
							player_economy[mine_owner] = mine_data
					else:
						mines = maxi(0, mines - 1)
						workers = 0
				structures.remove_at(target_building)
				message_label.text = "%s was destroyed!" % BUILDINGS.get(building.kind, {"name":"Building"}).name
			else:
				structures[target_building] = building
			enemy.attack_cd = 1.0
			enemies[i] = enemy
			continue
		if float(enemy.get("progress", 0.0)) >= 0.82:
			_damage_base(int(enemy.get("damage", 10)))
			enemy.attack_cd = 1.0
		enemies[i] = enemy

func _has_building(kind: String) -> bool:
	for building in structures:
		if building.kind == kind and building.get("complete", true):
			return true
	return false

func _damage_base(raw_damage: int) -> void:
	var wall_count := 0
	for building in structures:
		if building.kind == "wall" and building.get("complete", true):
			wall_count += 1
	var reduction := minf(0.85, float(wall_count) * 0.08 + float(wall_level - 1) * 0.01)
	var final_damage := maxi(1, int(ceil(float(raw_damage) * (1.0 - reduction))))
	base_hp = maxi(0, base_hp - final_damage)
	if network_match_active and NetworkManager.is_host and player_economy.has(local_player_id):
		var economy: Dictionary = player_economy[local_player_id]
		economy.base_hp = base_hp
		player_economy[local_player_id] = economy
		var own_team := int(economy.team)
		team_base_hp[own_team] = base_hp
		if base_hp <= 0:
			team_eliminated[own_team] = true

func _damage_enemy(index: int, amount: float) -> void:
	if index < 0 or index >= enemies.size():
		return
	var enemy: Dictionary = enemies[index]
	enemy.hp = float(enemy.get("hp", 100.0)) - amount
	if enemy.hp <= 0.0:
		var reward := int(enemy.get("reward", 12 + stage))
		if network_match_active and NetworkManager.is_host and player_economy.has(local_player_id):
			var economy: Dictionary = player_economy[local_player_id]
			economy.cash = float(economy.cash) + reward
			player_economy[local_player_id] = economy
			cash = float(economy.cash)
		else:
			cash += reward
		enemies.remove_at(index)
		message_label.text = "Enemy defeated • +%d GOLD" % reward
	else:
		enemies[index] = enemy

func _set_mode(new_mode: String) -> void:
	if network_match_active:
		message_label.text = "Leave the current hotspot match before changing modes."
		return
	mode = new_mode
	if mode == "COOP":
		status_label.text = "SOLO SURVIVAL • offline waves"
		message_label.text = "Defend the base. Earn gold from workers, kills and cleared waves."
	else:
		status_label.text = "CONQUEST • open the local hotspot lobby"
		message_label.text = "Create or join a hotspot room to play Conquest."
	map_view.set_mode(mode)
	_update_hud()

func _select_build(kind: String) -> void:
	selected_build = kind
	selected_unit = ""
	message_label.text = "Selected %s • tap an empty tile to build." % kind.to_upper()

func _select_unit(key: String) -> void:
	selected_unit = key
	selected_build = ""
	var data: Dictionary = UNITS[key]
	message_label.text = "Selected %s (%dG) • tap the map to deploy." % [data.name, data.cost]

func _set_stance(value: String) -> void:
	command_stance = value
	if network_match_active:
		NetworkManager.send_action({"type":"order", "stance":value, "target_team":selected_target_team})
		return
	for i in range(friendly_units.size()):
		var unit: Dictionary = friendly_units[i]
		unit.stance = value
		friendly_units[i] = unit
	message_label.text = "All troops ordered to %s." % ("defend the base" if value == "defend" else "advance toward the enemy")
	map_view.set_battle_state(structures, enemies, friendly_units, stage)

func _on_map_cell_pressed(cell: Vector2i) -> void:
	if network_match_active:
		if not selected_unit.is_empty():
			NetworkManager.send_action({"type":"deploy", "unit":selected_unit, "cell":[cell.x, cell.y], "target_team":selected_target_team, "stance":command_stance})
		elif not selected_build.is_empty():
			NetworkManager.send_action({"type":"build", "building":selected_build, "cell":[cell.x, cell.y]})
		else:
			message_label.text = "Choose a unit or building first."
		return
	if not selected_unit.is_empty():
		_deploy_unit(cell)
		return
	if selected_build == "wall_arrow" or selected_build == "wall_launcher":
		_install_wall_weapon(cell, selected_build)
		return
	if not BUILDINGS.has(selected_build):
		message_label.text = "Choose a unit or building first."
		return
	var data: Dictionary = BUILDINGS[selected_build]
	if selected_build != "wall" and _active_construction_count() >= MAX_CONCURRENT_BUILDS:
		message_label.text = "Construction limit: only 2 buildings at once."
		return
	if cash < int(data.cost):
		message_label.text = "Not enough gold. Need %d." % data.cost
		return
	if not _valid_build_cell(cell):
		return
	cash -= int(data.cost)
	var build_time := float(data.get("build_time", 0.0))
	var wall_multiplier := 1.0 + 0.28 * float(wall_level - 1) if selected_build == "wall" else 1.0
	var building_hp := float(data.hp) * wall_multiplier
	structures.append({"kind":selected_build, "cell":cell, "lane":float(cell.y) / 8.0, "hp":building_hp, "max_hp":building_hp, "level":wall_level if selected_build == "wall" else 1, "build_remaining":build_time, "complete":build_time <= 0.0})
	message_label.text = "%s %s." % [data.name, "completed instantly" if build_time <= 0.0 else "construction started (%.0f sec)" % build_time]
	_refresh_map()
	_update_hud()

func _valid_build_cell(cell: Vector2i) -> bool:
	if cell.x < 2 or cell.x > 9 or cell.y < 1 or cell.y > 6:
		message_label.text = "Choose a clear tile in the build zone."
		return false
	if selected_build == "wall" and cell.x != 5:
		message_label.text = "Place wall segments along your team border (column 6)."
		return false
	for item in structures:
		if item.cell == cell:
			message_label.text = "That tile is occupied."
			return false
	return true


func _install_wall_weapon(cell: Vector2i, weapon_type: String) -> void:
	var wall_index := -1
	for i in range(structures.size()):
		if structures[i].kind == "wall" and structures[i].cell == cell and structures[i].get("complete", true):
			wall_index = i
			break
	if wall_index < 0:
		message_label.text = "Tap an existing completed wall segment first."
		return
	var cost := 120 if weapon_type == "wall_arrow" else 300
	var wall: Dictionary = structures[wall_index]
	if not wall.get("weapon", "").is_empty():
		message_label.text = "This wall already has a mounted weapon."
		return
	if cash < cost:
		message_label.text = "Not enough gold. Need %d." % cost
		return
	cash -= cost
	wall.weapon = "arrows" if weapon_type == "wall_arrow" else "launcher"
	wall.weapon_damage = 22.0 if weapon_type == "wall_arrow" else 78.0
	wall.weapon_range = 0.34 if weapon_type == "wall_arrow" else 0.43
	wall.weapon_rate = 0.85 if weapon_type == "wall_arrow" else 2.0
	wall.weapon_cd = 0.0
	structures[wall_index] = wall
	message_label.text = "%s mounted on wall. Upgrade is instant." % ("Arrow squad" if weapon_type == "wall_arrow" else "Siege launcher")
	_refresh_map()
	_update_hud()

func _buy_worker() -> void:
	if network_match_active:
		NetworkManager.send_action({"type":"hire_worker"})
		return
	if mines <= 0:
		message_label.text = "Your team's free mine has been destroyed."
		return
	if workers >= MAX_WORKERS_PER_PLAYER:
		message_label.text = "Your worker limit is 12 per player."
		return
	if cash < WORKER_COST:
		message_label.text = "A worker costs %d gold." % WORKER_COST
		return
	cash -= WORKER_COST
	workers += 1
	message_label.text = "Worker hired • %d/12 • +%.1f gold/second." % [workers, WORKER_RATE]
	_update_hud()

func _upgrade_wall() -> void:
	if network_match_active:
		NetworkManager.send_action({"type":"upgrade_wall"})
		return
	if wall_level >= 25:
		message_label.text = "Fortification has reached maximum level 25."
		return
	var cost := int(round(180.0 * pow(float(wall_level), 1.22)))
	if cash < cost:
		message_label.text = "Wall level %d upgrade costs %d gold." % [wall_level + 1, cost]
		return
	cash -= cost
	wall_level += 1
	var hp_multiplier := 1.0 + 0.28 * float(wall_level - 1)
	for i in range(structures.size()):
		var building: Dictionary = structures[i]
		if building.kind == "wall":
			var new_max_hp := 900.0 * hp_multiplier
			var old_max_hp := maxf(1.0, float(building.get("max_hp", 900.0)))
			var health_ratio := clampf(float(building.hp) / old_max_hp, 0.0, 1.0)
			building.max_hp = new_max_hp
			building.hp = new_max_hp * health_ratio
			building.level = wall_level
			structures[i] = building
	message_label.text = "TEAM WALL UPGRADED • LEVEL %d/25 • HP x%.2f" % [wall_level, hp_multiplier]
	_refresh_map()
	_update_hud()


func _deploy_unit(cell: Vector2i) -> void:
	var data: Dictionary = UNITS[selected_unit]
	if cash < int(data.cost):
		message_label.text = "Not enough gold for %s." % data.name
		return
	if cell.x < 1 or cell.x > 10 or cell.y < 1 or cell.y > 6:
		message_label.text = "Deploy inside your territory."
		return
	cash -= int(data.cost)
	unit_serial += 1
	friendly_units.append({
		"id":unit_serial, "key":selected_unit, "name":data.name, "role":data.role,
		"hp":data.hp, "max_hp":data.hp, "damage":data.damage, "range":data.range,
		"rate":data.rate, "speed":data.speed, "armor":data.armor,
		"progress":float(cell.x) / 12.0, "lane":float(cell.y) / 8.0,
		"stance":command_stance, "cooldown":0.2
	})
	message_label.text = "%s deployed • %s order." % [data.name, command_stance.to_upper()]
	_refresh_map()
	_update_hud()

func _restart_run() -> void:
	if network_match_active:
		if not is_vs_computer or not NetworkManager.is_host:
			message_label.text = "Only the host can restart a computer match. PvP matches require a new room."
			return
		_restart_network_ai_match()
		return
	wave_active = false
	wave_cleared = false
	campaign_complete = false
	stage = 1
	cash = STARTING_CASH
	base_hp = 2000
	mines = 0
	workers = 0
	wall_level = 1
	structures.clear()
	enemies.clear()
	friendly_units.clear()
	unit_serial = 0
	_add_starting_mine()
	message_label.text = "Fresh defense campaign started."
	_start_wave()

func _start_wave() -> void:
	if network_match_active and mode == "PVP":
		message_label.text = "Conquest has no survival waves. Defeat the opposing team bases."
		return
	if network_match_active and not NetworkManager.is_host:
		return
	if campaign_complete:
		message_label.text = "Campaign complete. Press RESTART RUN to play again."
		return
	if wave_active:
		message_label.text = "Defeat the remaining attackers first."
		return
	if base_hp <= 0:
		_restart_run()
		return
	elif wave_cleared:
		stage = mini(100, stage + 1)
		wave_cleared = false
	var boss := stage % 10 == 0
	var count := 3 + stage * 2
	for i in range(count):
		var is_boss := boss and i == 0
		var enemy_hp := 100.0 + stage * 18.0
		var enemy_damage := 9 + int(stage * 0.8)
		var enemy_reward := 12 + stage * 2
		if is_boss:
			enemy_hp = 1000.0 + stage * 125.0
			enemy_damage = 32 + stage * 2
			enemy_reward = 260 + stage * 18
		if stage == 100 and is_boss:
			enemy_hp = 65000.0
			enemy_damage = 480
			enemy_reward = 8000
		enemies.append({
			"progress":-float(i) * 0.075, "lane":0.5, "hp":enemy_hp, "max_hp":enemy_hp, "boss":is_boss, "final_boss":stage == 100 and is_boss, "name":"THE SIEGE TITAN" if stage == 100 and is_boss else "Stage Boss" if is_boss else "Raider", "attack_cd":0.5,
			"damage":enemy_damage, "reward":enemy_reward
		})
	wave_active = true
	message_label.text = "FINAL BOSS • THE SIEGE TITAN • STAGE 100" if stage == 100 else "BOSS STAGE %d • prepare your strongest defense!" % stage if boss else "STAGE %d • enemy wave approaching." % stage
	_refresh_map()
	_update_hud()

func _refresh_map() -> void:
	map_view.set_battle_state(structures, enemies, friendly_units, stage)

func _update_hud() -> void:
	cash_label.text = "GOLD %d • WORKERS %d/12 (+%.1f/s)" % [int(floor(cash)), workers, float(workers) * WORKER_RATE if mines > 0 else 0.0]
	if network_match_active and player_economy.has(local_player_id):
		var local_data: Dictionary = player_economy[local_player_id]
		var own_team := int(local_data.get("team", 1))
		wall_level = int(team_wall_levels.get(own_team, 1))
		stage_label.text = ("VS CPU" if is_vs_computer else "PVP") + " • TEAM %d • WALL %d/25" % [own_team, wall_level]
		base_label.text = "TEAM BASE %d/2000" % int(team_base_hp.get(own_team, 2000))
	else:
		stage_label.text = "STAGE %d%s • WALL %d/25" % [stage, " BOSS" if stage % 10 == 0 else "", wall_level]
		base_label.text = "BASE %d/2000" % base_hp

func _make_label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	return label

func _add_button(parent: Node, caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(100, 40)
	button.pressed.connect(callback)
	parent.add_child(button)

func _panel_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style

func _build_lobby_overlay() -> void:
	lobby_layer = CanvasLayer.new()
	add_child(lobby_layer)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lobby_layer.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	lobby_panel = LobbyPanelScript.new()
	lobby_panel.host_requested.connect(_on_host_requested)
	lobby_panel.join_requested.connect(_on_join_requested)
	lobby_panel.start_requested.connect(_on_start_match_requested)
	lobby_panel.profile_changed.connect(_on_profile_changed)
	lobby_panel.settings_changed.connect(_on_lobby_settings_changed)
	lobby_panel.close_requested.connect(_close_lobby)
	lobby_panel.leave_requested.connect(_on_leave_room_requested)
	center.add_child(lobby_panel)
	lobby_layer.visible = false

func _open_lobby() -> void:
	lobby_layer.visible = true
	lobby_panel.set_status("Create a room or enter the host phone's IPv4 address.")
	lobby_panel.set_host_controls(false)
	if NetworkManager.is_host:
		lobby_panel.set_host_controls(not NetworkManager.match_running)
		lobby_panel.set_room_active(true)
		lobby_panel.set_host_addresses(NetworkManager.get_local_addresses())
		lobby_panel.set_lobby(NetworkManager.get_lobby_snapshot())

func _close_lobby() -> void:
	lobby_layer.visible = false

func _on_host_requested(player_name: String) -> void:
	var result: Error = NetworkManager.host_game(NetworkManager.DEFAULT_PORT, NetworkManager.MAX_PLAYERS, player_name)
	if result == OK:
		NetworkManager.set_local_profile(player_name, lobby_panel.get_selected_team())
		NetworkManager.configure_lobby(pending_lobby_mode, pending_team_gold)
		lobby_panel.set_host_controls(true)
		lobby_panel.set_room_active(true)
		lobby_panel.set_host_addresses(NetworkManager.get_local_addresses())
		lobby_panel.set_lobby(NetworkManager.get_lobby_snapshot())

func _on_join_requested(host_ip: String, player_name: String) -> void:
	NetworkManager.set_local_profile(player_name, lobby_panel.get_selected_team())
	var result: Error = NetworkManager.join_game(host_ip, NetworkManager.DEFAULT_PORT, player_name)
	if result == OK:
		lobby_panel.set_host_controls(false)
		lobby_panel.set_room_active(true)
		lobby_panel.set_status("Connecting to host. Both phones must remain on the same hotspot.")

func _on_profile_changed(player_name: String, team_id: int) -> void:
	NetworkManager.set_local_profile(player_name, team_id)

func _on_lobby_settings_changed(match_type: String, team_gold: int) -> void:
	pending_lobby_mode = "AI" if match_type == "AI" else "PVP"
	pending_team_gold = clampi(team_gold, NetworkManager.MIN_STARTING_GOLD, NetworkManager.MAX_STARTING_GOLD)
	if NetworkManager.is_host:
		NetworkManager.configure_lobby(pending_lobby_mode, pending_team_gold)

func _on_start_match_requested() -> void:
	NetworkManager.start_match()

func _on_network_status(message: String) -> void:
	if message.contains("Host disconnected") or message.contains("Connection failed"):
		_on_leave_room_requested()
		message_label.text = "NETWORK DISCONNECTED • Your local campaign has been reset."
		if is_instance_valid(lobby_panel):
			lobby_panel.set_room_active(false)
			lobby_panel.set_host_controls(false)
	if is_instance_valid(lobby_panel):
		lobby_panel.set_status(message)
		if NetworkManager.is_host:
			lobby_panel.set_host_addresses(NetworkManager.get_local_addresses())

func _on_lobby_updated(snapshot: Dictionary) -> void:
	if is_instance_valid(lobby_panel):
		lobby_panel.set_lobby(snapshot)
		lobby_panel.set_host_controls(NetworkManager.is_host and not NetworkManager.match_running)
		lobby_panel.set_room_active(NetworkManager.multiplayer.multiplayer_peer != null)

func _on_network_match_started(config: Dictionary) -> void:
	network_match_active = true
	match_config = config.duplicate(true)
	match_over = false
	local_player_id = 1 if NetworkManager.is_host else multiplayer.get_unique_id()
	mode = "PVP"
	is_vs_computer = str(config.get("mode", "PVP")) == "AI"
	ai_clock = 0.0
	status_label.text = "CONQUEST VS COMPUTER" if is_vs_computer else "HOTSPOT CONQUEST • HOST AUTHORITATIVE"
	wave_active = false
	wave_cleared = false
	campaign_complete = false
	stage = 1
	base_hp = 2000
	workers = 0
	mines = 0
	wall_level = 1
	structures.clear()
	enemies.clear()
	friendly_units.clear()
	player_economy.clear()
	team_wall_levels.clear()
	team_base_hp.clear()
	team_eliminated.clear()
	var team_mine_slots: Dictionary = {}
	for player in config.get("players", []):
		var player_id := int(player.get("id", 0))
		var team_id := int(player.get("team", 1))
		player_economy[player_id] = {"team":team_id, "cash":int(player.get("starting_gold", 0)), "workers":0, "mine_hp":900.0, "mine_max_hp":900.0, "base_hp":2000, "wall_level":1}
		if not team_wall_levels.has(team_id):
			team_wall_levels[team_id] = 1
			team_base_hp[team_id] = 2000
			team_eliminated[team_id] = false
		var slot := int(team_mine_slots.get(team_id, 0))
		team_mine_slots[team_id] = slot + 1
		var mine_cell := Vector2i(2, 1)
		if team_id == 1:
			var left_cells := [Vector2i(2, 2), Vector2i(2, 5), Vector2i(3, 2), Vector2i(3, 5)]
			mine_cell = left_cells[slot % left_cells.size()]
		elif team_id == 2:
			var right_cells := [Vector2i(9, 2), Vector2i(9, 5), Vector2i(8, 2), Vector2i(8, 5)]
			mine_cell = right_cells[slot % right_cells.size()]
		elif team_id == 3:
			var top_cells := [Vector2i(4, 1), Vector2i(7, 1), Vector2i(4, 2), Vector2i(7, 2)]
			mine_cell = top_cells[slot % top_cells.size()]
		else:
			var bottom_cells := [Vector2i(4, 6), Vector2i(7, 6), Vector2i(4, 5), Vector2i(7, 5)]
			mine_cell = bottom_cells[slot % bottom_cells.size()]
		structures.append({"kind":"mine", "cell":mine_cell, "lane":float(mine_cell.y) / 8.0, "hp":900.0, "max_hp":900.0, "complete":true, "build_remaining":0.0, "owner_id":player_id, "team":team_id})
	if player_economy.has(local_player_id):
		var local_data: Dictionary = player_economy[local_player_id]
		cash = float(local_data.cash)
		workers = int(local_data.workers)
		wall_level = int(team_wall_levels.get(int(local_data.team), 1))
		mines = 1
	message_label.text = "LOCAL MATCH READY • Team funds split fairly by player count. Choose your side."
	selected_target_team = _first_enemy_team_for(local_player_id)
	if is_instance_valid(target_team_picker) and selected_target_team > 0:
		target_team_picker.select(selected_target_team - 1)
	lobby_layer.visible = false
	map_view.set_mode("PVP")
	_refresh_map()
	_update_hud()
	if NetworkManager.is_host:
		_broadcast_match_state()

func _on_network_packet(sender_id: int, packet: Dictionary) -> void:
	if not network_match_active or not NetworkManager.is_host:
		return
	if packet.get("type", "") == "action":
		_apply_multiplayer_action(sender_id, packet.get("action", {}))

func _apply_multiplayer_action(sender_id: int, action: Dictionary) -> void:
	if match_over or not player_economy.has(sender_id):
		return
	var data: Dictionary = player_economy[sender_id]
	if bool(team_eliminated.get(int(data.team), false)):
		return
	var action_type := str(action.get("type", ""))
	if action_type == "hire_worker":
		if float(data.get("mine_hp", 0.0)) <= 0.0:
			return
		if int(data.workers) >= MAX_WORKERS_PER_PLAYER or float(data.cash) < WORKER_COST:
			return
		data.cash = float(data.cash) - WORKER_COST
		data.workers = int(data.workers) + 1
		player_economy[sender_id] = data
		_broadcast_match_state()
	elif action_type == "upgrade_wall":
		var team_id := int(data.team)
		var level := int(team_wall_levels.get(team_id, 1))
		if level >= 25:
			return
		var cost := int(round(180.0 * pow(float(level), 1.22)))
		if float(data.cash) < cost:
			return
		data.cash = float(data.cash) - cost
		team_wall_levels[team_id] = level + 1
		player_economy[sender_id] = data
		for i in range(structures.size()):
			var building: Dictionary = structures[i]
			if int(building.get("team", 0)) == team_id and building.kind == "wall":
				var old_max := maxf(1.0, float(building.get("max_hp", 900.0)))
				var ratio := clampf(float(building.hp) / old_max, 0.0, 1.0)
				var new_max := 900.0 * (1.0 + 0.28 * float(level))
				building.max_hp = new_max
				building.hp = new_max * ratio
				building.level = level + 1
				structures[i] = building
		_broadcast_match_state()
	elif action_type == "build":
		_apply_remote_build(sender_id, data, action)
	elif action_type == "deploy":
		_apply_remote_deploy(sender_id, data, action)
	elif action_type == "order":
		var requested_team := int(action.get("target_team", 0))
		var own_team := int(data.team)
		if requested_team == own_team or not team_base_hp.has(requested_team) or bool(team_eliminated.get(requested_team, false)):
			requested_team = _first_enemy_team_for(sender_id)
		for i in range(friendly_units.size()):
			var unit: Dictionary = friendly_units[i]
			if int(unit.get("owner_id", 0)) == sender_id:
				unit.stance = "attack" if str(action.get("stance", "defend")) == "attack" else "defend"
				unit.target_team = requested_team
				friendly_units[i] = unit
		_broadcast_match_state()

func _apply_remote_build(sender_id: int, data: Dictionary, action: Dictionary) -> void:
	var kind := str(action.get("building", ""))
	var cell_data: Array = action.get("cell", [])
	if kind == "wall_arrow" or kind == "wall_launcher":
		_apply_remote_wall_weapon(sender_id, data, cell_data, kind)
		return
	if not BUILDINGS.has(kind):
		return
	if cell_data.size() != 2:
		return
	var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
	var team_id := int(data.team)
	var inside_zone := false
	if team_id == 1:
		inside_zone = cell.x >= 2 and cell.x <= 5
	elif team_id == 2:
		inside_zone = cell.x >= 6 and cell.x <= 9
	elif team_id == 3:
		inside_zone = cell.y >= 1 and cell.y <= 3
	else:
		inside_zone = cell.y >= 4 and cell.y <= 6
	if not inside_zone or cell.x < 1 or cell.x > 10 or cell.y < 1 or cell.y > 6:
		return
	if kind == "wall":
		var on_border := (team_id == 1 and cell.x == 5) or (team_id == 2 and cell.x == 6) or (team_id == 3 and cell.y == 3) or (team_id == 4 and cell.y == 4)
		if not on_border:
			return
	for building in structures:
		if building.cell == cell:
			return
	var active_builds := 0
	for building in structures:
		if int(building.get("owner_id", 0)) == sender_id and not building.get("complete", true):
			active_builds += 1
	if kind != "wall" and active_builds >= MAX_CONCURRENT_BUILDS:
		return
	var building_data: Dictionary = BUILDINGS[kind]
	if float(data.cash) < int(building_data.cost):
		return
	data.cash = float(data.cash) - int(building_data.cost)
	player_economy[sender_id] = data
	var build_time := float(building_data.get("build_time", 0.0))
	var hp_multiplier := 1.0 + 0.28 * float(int(team_wall_levels.get(team_id, 1)) - 1) if kind == "wall" else 1.0
	var hp := float(building_data.hp) * hp_multiplier
	structures.append({"kind":kind, "cell":cell, "lane":float(cell.y) / 8.0, "hp":hp, "max_hp":hp, "level":int(team_wall_levels.get(team_id, 1)), "build_remaining":build_time, "complete":build_time <= 0.0, "owner_id":sender_id, "team":team_id})
	_broadcast_match_state()

func _apply_remote_deploy(sender_id: int, data: Dictionary, action: Dictionary) -> void:
	var unit_key := str(action.get("unit", ""))
	if not UNITS.has(unit_key):
		return
	var cell_data: Array = action.get("cell", [])
	if cell_data.size() != 2:
		return
	var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
	var team_id := int(data.team)
	var inside_zone := false
	if team_id == 1:
		inside_zone = cell.x >= 1 and cell.x <= 5
	elif team_id == 2:
		inside_zone = cell.x >= 6 and cell.x <= 10
	elif team_id == 3:
		inside_zone = cell.y >= 1 and cell.y <= 3
	else:
		inside_zone = cell.y >= 4 and cell.y <= 6
	if not inside_zone or float(data.cash) < int(UNITS[unit_key].cost):
		return
	data.cash = float(data.cash) - int(UNITS[unit_key].cost)
	player_economy[sender_id] = data
	unit_serial += 1
	var unit_data: Dictionary = UNITS[unit_key]
	friendly_units.append({"id":unit_serial, "key":unit_key, "name":unit_data.name, "role":unit_data.role, "hp":unit_data.hp, "max_hp":unit_data.hp, "damage":unit_data.damage, "range":unit_data.range, "rate":unit_data.rate, "speed":unit_data.speed, "armor":unit_data.armor, "progress":float(cell.x) / 12.0, "lane":float(cell.y) / 8.0, "x":float(cell.x) + 0.5, "y":float(cell.y) + 0.5, "stance":str(action.get("stance", "defend")), "target_team":int(action.get("target_team", selected_target_team)), "cooldown":0.2, "owner_id":sender_id, "team":team_id})
	_broadcast_match_state()

func _broadcast_match_state() -> void:
	if not NetworkManager.is_host:
		return
	_refresh_map()
	_update_hud()
	var state := {"players":player_economy, "team_wall_levels":team_wall_levels, "team_base_hp":team_base_hp, "team_eliminated":team_eliminated, "structures":structures, "units":friendly_units, "enemies":enemies, "stage":stage, "match_over":match_over}
	NetworkManager.broadcast_state(state)

func _on_network_state(state: Dictionary) -> void:
	if NetworkManager.is_host or not network_match_active:
		return
	player_economy = state.get("players", {})
	team_wall_levels = state.get("team_wall_levels", {})
	team_base_hp = state.get("team_base_hp", {})
	team_eliminated = state.get("team_eliminated", {})
	match_over = bool(state.get("match_over", false))
	enemies.clear()
	for enemy in state.get("enemies", []):
		enemies.append(enemy)
	structures.clear()
	for building in state.get("structures", []):
		structures.append(building)
	friendly_units.clear()
	for unit in state.get("units", []):
		friendly_units.append(unit)
	stage = int(state.get("stage", 1))
	if player_economy.has(local_player_id):
		var data: Dictionary = player_economy[local_player_id]
		cash = float(data.get("cash", cash))
		workers = int(data.get("workers", workers))
		mines = 1 if float(data.get("mine_hp", 0.0)) > 0.0 else 0
		wall_level = int(team_wall_levels.get(int(data.get("team", 1)), 1))
	_refresh_map()
	_update_hud()

func _apply_remote_wall_weapon(sender_id: int, data: Dictionary, cell_data: Array, weapon_type: String) -> void:
	if cell_data.size() != 2:
		return
	var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
	var team_id := int(data.team)
	var wall_index := -1
	for i in range(structures.size()):
		var wall: Dictionary = structures[i]
		if wall.kind == "wall" and wall.cell == cell and int(wall.get("team", 0)) == team_id and wall.get("complete", true):
			wall_index = i
			break
	if wall_index < 0:
		return
	var cost := 120 if weapon_type == "wall_arrow" else 300
	if not str(structures[wall_index].get("weapon", "")).is_empty() or float(data.cash) < cost:
		return
	data.cash = float(data.cash) - cost
	player_economy[sender_id] = data
	var wall: Dictionary = structures[wall_index]
	wall.weapon = "arrows" if weapon_type == "wall_arrow" else "launcher"
	wall.weapon_damage = 22.0 if weapon_type == "wall_arrow" else 78.0
	wall.weapon_range = 0.34 if weapon_type == "wall_arrow" else 0.43
	wall.weapon_rate = 0.85 if weapon_type == "wall_arrow" else 2.0
	wall.weapon_cd = 0.0
	structures[wall_index] = wall
	_broadcast_match_state()

func _set_target_team(team_id: int) -> void:
	var own_team := 1
	if player_economy.has(local_player_id):
		own_team = int(player_economy[local_player_id].get("team", 1))
	if team_id == own_team:
		message_label.text = "Choose an opposing team as the target."
		return
	if network_match_active and (not team_base_hp.has(team_id) or bool(team_eliminated.get(team_id, false))):
		message_label.text = "Team %d has no active opponent." % team_id
		if is_instance_valid(target_team_picker) and selected_target_team > 0:
			target_team_picker.select(selected_target_team - 1)
		return
	selected_target_team = clampi(team_id, 1, 4)
	message_label.text = "New deployment target: Team %d." % selected_target_team
	if network_match_active and command_stance == "attack":
		NetworkManager.send_action({"type":"order", "stance":"attack", "target_team":selected_target_team})

func _first_enemy_team_for(player_id: int) -> int:
	var own_team := 1
	if player_economy.has(player_id):
		own_team = int(player_economy[player_id].get("team", 1))
	for raw_team in team_base_hp.keys():
		var team_id := int(raw_team)
		if team_id != own_team and int(team_base_hp.get(team_id, 0)) > 0 and not bool(team_eliminated.get(team_id, false)):
			return team_id
	return 0

func _team_base_position(team_id: int) -> Vector2:
	match team_id:
		1:
			return Vector2(0.7, 4.0)
		2:
			return Vector2(11.3, 4.0)
		3:
			return Vector2(6.0, 0.7)
		4:
			return Vector2(6.0, 7.3)
	return Vector2(6.0, 4.0)

func _unit_map_position(unit: Dictionary) -> Vector2:
	return Vector2(float(unit.get("x", float(unit.get("progress", 0.0)) * 12.0)), float(unit.get("y", float(unit.get("lane", 0.5)) * 8.0)))

func _team_defense_position(team_id: int) -> Vector2:
	match team_id:
		1:
			return Vector2(1.9, 4.0)
		2:
			return Vector2(10.1, 4.0)
		3:
			return Vector2(6.0, 1.9)
		4:
			return Vector2(6.0, 6.1)
	return Vector2(6.0, 4.0)

func _update_pvp_combat(delta: float) -> void:
	if match_over or team_base_hp.is_empty():
		return
	var active_teams := 0
	for raw_team in team_base_hp.keys():
		if int(team_base_hp[raw_team]) > 0 and not bool(team_eliminated.get(int(raw_team), false)):
			active_teams += 1
	for i in range(friendly_units.size()):
		var unit: Dictionary = friendly_units[i]
		if float(unit.get("hp", 0.0)) <= 0.0:
			continue
		var owner_id := int(unit.get("owner_id", 0))
		var own_team := int(unit.get("team", 1))
		if bool(team_eliminated.get(own_team, false)):
			continue
		var stance := str(unit.get("stance", "defend"))
		var is_attacking := stance == "attack"
		var target_team := int(unit.get("target_team", 0))
		if is_attacking and (target_team == own_team or not team_base_hp.has(target_team) or bool(team_eliminated.get(target_team, false))):
			target_team = _first_enemy_team_for(owner_id)
			unit.target_team = target_team
		if is_attacking and target_team <= 0:
			friendly_units[i] = unit
			continue
		var position := _unit_map_position(unit)
		var attack_range := maxf(0.85, float(unit.get("range", 0.1)) * 12.0)
		unit.cooldown = maxf(0.0, float(unit.get("cooldown", 0.0)) - delta)
		var target_unit_index := -1
		var nearest_unit_distance := attack_range
		for j in range(friendly_units.size()):
			if i == j:
				continue
			var enemy_unit: Dictionary = friendly_units[j]
			var enemy_team := int(enemy_unit.get("team", own_team))
			if enemy_team == own_team or float(enemy_unit.get("hp", 0.0)) <= 0.0:
				continue
			if is_attacking and enemy_team != target_team:
				continue
			var distance := position.distance_to(_unit_map_position(enemy_unit))
			if distance < nearest_unit_distance:
				nearest_unit_distance = distance
				target_unit_index = j
		if target_unit_index >= 0:
			if float(unit.cooldown) <= 0.0:
				var target_unit: Dictionary = friendly_units[target_unit_index]
				target_unit.hp = float(target_unit.hp) - maxf(1.0, float(unit.damage) - float(target_unit.get("armor", 0)))
				if float(target_unit.hp) <= 0.0:
					target_unit.dead = true
					if player_economy.has(owner_id):
						var reward_data: Dictionary = player_economy[owner_id]
						reward_data.cash = float(reward_data.cash) + 20.0
						player_economy[owner_id] = reward_data
				friendly_units[target_unit_index] = target_unit
				unit.cooldown = float(unit.get("rate", 1.0))
			friendly_units[i] = unit
			continue
		if not is_attacking:
			var defense_position := _team_defense_position(own_team)
			var speed := maxf(0.02, float(unit.get("speed", 0.08))) * 12.0
			position = position.move_toward(defense_position, speed * delta)
			unit.x = position.x
			unit.y = position.y
			friendly_units[i] = unit
			continue
		var target_structure_index := -1
		var nearest_structure_distance := attack_range
		for j in range(structures.size()):
			var building: Dictionary = structures[j]
			if int(building.get("team", own_team)) != target_team or not building.get("complete", true):
				continue
			var building_pos := Vector2(float(building.cell.x) + 0.5, float(building.cell.y) + 0.5)
			var distance := position.distance_to(building_pos)
			if distance < nearest_structure_distance:
				nearest_structure_distance = distance
				target_structure_index = j
		if target_structure_index >= 0:
			if float(unit.cooldown) <= 0.0:
				var target_building: Dictionary = structures[target_structure_index]
				target_building.hp = float(target_building.hp) - maxf(1.0, float(unit.damage))
				if float(target_building.hp) <= 0.0:
					if str(target_building.kind) == "mine":
						var mine_owner := int(target_building.get("owner_id", 0))
						if player_economy.has(mine_owner):
							var mine_data: Dictionary = player_economy[mine_owner]
							mine_data.mine_hp = 0.0
							player_economy[mine_owner] = mine_data
					structures.remove_at(target_structure_index)
				else:
					structures[target_structure_index] = target_building
				unit.cooldown = float(unit.get("rate", 1.0))
			friendly_units[i] = unit
			continue
		var base_position := _team_base_position(target_team)
		var movement_target := base_position
		if active_teams > 2 and not bool(unit.get("passed_center", false)):
			movement_target = Vector2(6.0, 4.0)
			if position.distance_to(movement_target) <= 0.55:
				unit.passed_center = true
				movement_target = base_position
		var move_speed := maxf(0.02, float(unit.get("speed", 0.08))) * 12.0
		position = position.move_toward(movement_target, move_speed * delta)
		unit.x = position.x
		unit.y = position.y
		if position.distance_to(base_position) <= 0.8 and float(unit.cooldown) <= 0.0:
			team_base_hp[target_team] = maxi(0, int(team_base_hp[target_team]) - int(unit.get("damage", 10)))
			unit.cooldown = float(unit.get("rate", 1.0))
			if int(team_base_hp[target_team]) <= 0:
				team_eliminated[target_team] = true
		friendly_units[i] = unit
	var survivors: Array[Dictionary] = []
	for unit in friendly_units:
		if float(unit.get("hp", 0.0)) > 0.0 and not bool(unit.get("dead", false)):
			survivors.append(unit)
	friendly_units = survivors
	var remaining := []
	for raw_team in team_base_hp.keys():
		if int(team_base_hp[raw_team]) > 0 and not bool(team_eliminated.get(int(raw_team), false)):
			remaining.append(int(raw_team))
	if remaining.size() == 1 and not match_over:
		message_label.text = "TEAM %d WINS • MATCH COMPLETE" % remaining[0]
		match_config["winner_team"] = remaining[0]
		match_over = true
	elif remaining.is_empty() and not match_over:
		message_label.text = "DRAW • ALL TEAMS ELIMINATED"
		match_over = true

func _pvp_tower_attack(delta: float) -> void:
	if match_over:
		return
	for building_index in range(structures.size()):
		var building: Dictionary = structures[building_index]
		if not building.get("complete", true):
			continue
		var weapon_range := float(building.get("weapon_range", BUILDINGS[building.kind].range if BUILDINGS.has(building.kind) else 0.0))
		var weapon_damage := float(building.get("weapon_damage", BUILDINGS[building.kind].damage if BUILDINGS.has(building.kind) else 0.0))
		var weapon_rate := float(building.get("weapon_rate", BUILDINGS[building.kind].rate if BUILDINGS.has(building.kind) else 1.0))
		var can_fire := ["tower", "cannon"].has(str(building.kind)) or str(building.kind) == "wall" and not str(building.get("weapon", "")).is_empty()
		if not can_fire:
			continue
		building.attack_cd = maxf(0.0, float(building.get("attack_cd", 0.0)) - delta)
		if float(building.attack_cd) > 0.0:
			structures[building_index] = building
			continue
		var own_team := int(building.get("team", 0))
		if bool(team_eliminated.get(own_team, false)):
			continue
		var building_position := Vector2(float(building.cell.x) + 0.5, float(building.cell.y) + 0.5)
		var target_index := -1
		var nearest := weapon_range * 12.0
		for i in range(friendly_units.size()):
			var unit: Dictionary = friendly_units[i]
			if int(unit.get("team", own_team)) == own_team or float(unit.get("hp", 0.0)) <= 0.0:
				continue
			var distance := building_position.distance_to(_unit_map_position(unit))
			if distance < nearest:
				nearest = distance
				target_index = i
		if target_index >= 0:
			var target: Dictionary = friendly_units[target_index]
			target.hp = float(target.hp) - maxf(1.0, weapon_damage - float(target.get("armor", 0)))
			if float(target.hp) <= 0.0:
				target.dead = true
			friendly_units[target_index] = target
			building.attack_cd = weapon_rate
		structures[building_index] = building

func _on_network_peer_left(peer_id: int) -> void:
	if not network_match_active or not NetworkManager.is_host or not player_economy.has(peer_id):
		return
	var departed: Dictionary = player_economy[peer_id]
	var departed_team := int(departed.get("team", 0))
	player_economy.erase(peer_id)
	var kept_structures: Array[Dictionary] = []
	for building in structures:
		if int(building.get("owner_id", 0)) != peer_id:
			kept_structures.append(building)
	structures = kept_structures
	var kept_units: Array[Dictionary] = []
	for unit in friendly_units:
		if int(unit.get("owner_id", 0)) != peer_id:
			kept_units.append(unit)
	friendly_units = kept_units
	var team_still_present := false
	for remaining_id in player_economy.keys():
		if int(player_economy[remaining_id].get("team", 0)) == departed_team:
			team_still_present = true
			break
	if not team_still_present:
		team_eliminated[departed_team] = true
		team_base_hp[departed_team] = 0
	message_label.text = "PLAYER %d DISCONNECTED • their personal mine and units were removed." % peer_id
	_broadcast_match_state()

func _restart_network_ai_match() -> void:
	wave_active = false
	wave_cleared = false
	campaign_complete = false
	match_over = false
	stage = 1
	base_hp = 2000
	ai_clock = 0.0
	enemies.clear()
	friendly_units.clear()
	structures.clear()
	unit_serial = 0
	for player in match_config.get("players", []):
		var player_id := int(player.get("id", 0))
		var team_id := int(player.get("team", 1))
		var economy: Dictionary = player_economy.get(player_id, {})
		economy.cash = int(player.get("starting_gold", 0))
		economy.workers = 0
		economy.mine_hp = 900.0
		economy.base_hp = 2000
		player_economy[player_id] = economy
		team_wall_levels[team_id] = 1
		team_base_hp[team_id] = 2000
		team_eliminated[team_id] = false
		var mine_cell := Vector2i(3, 2) if team_id == 1 else Vector2i(8, 2) if team_id == 2 else Vector2i(4, 1) if team_id == 3 else Vector2i(4, 6)
		structures.append({"kind":"mine", "cell":mine_cell, "lane":float(mine_cell.y) / 8.0, "hp":900.0, "max_hp":900.0, "complete":true, "build_remaining":0.0, "owner_id":player_id, "team":team_id})
	if player_economy.has(local_player_id):
		var local_data: Dictionary = player_economy[local_player_id]
		cash = float(local_data.cash)
		workers = 0
		mines = 1
		wall_level = 1
	_broadcast_match_state()

func _on_leave_room_requested() -> void:
	NetworkManager.close_session()
	network_match_active = false
	match_over = false
	match_config.clear()
	player_economy.clear()
	team_wall_levels.clear()
	team_base_hp.clear()
	team_eliminated.clear()
	structures.clear()
	enemies.clear()
	friendly_units.clear()
	mode = "COOP"
	stage = 1
	wave_active = false
	wave_cleared = false
	campaign_complete = false
	unit_serial = 0
	cash = STARTING_CASH
	base_hp = 2000
	workers = 0
	mines = 0
	wall_level = 1
	map_view.set_mode("COOP")
	_add_starting_mine()
	_start_wave()
	lobby_panel.set_room_active(false)
	lobby_panel.set_host_controls(false)
	lobby_panel.set_status("You left the hotspot room.")
	_update_hud()

func _update_computer_opponent() -> void:
	if not is_vs_computer or not player_economy.has(-1) or match_over:
		return
	var bot: Dictionary = player_economy[-1]
	var bot_team := int(bot.get("team", 2))
	var human_team := int(player_economy.get(local_player_id, {}).get("team", 1))
	if bool(team_eliminated.get(bot_team, false)):
		return
	if float(bot.get("mine_hp", 0.0)) > 0.0 and int(bot.get("workers", 0)) < MAX_WORKERS_PER_PLAYER and float(bot.cash) >= WORKER_COST:
		_apply_multiplayer_action(-1, {"type":"hire_worker"})
		return
	var border_cells: Array[Vector2i] = []
	if bot_team == 1:
		border_cells = [Vector2i(5, 2), Vector2i(5, 3), Vector2i(5, 4), Vector2i(5, 5)]
	elif bot_team == 2:
		border_cells = [Vector2i(6, 2), Vector2i(6, 3), Vector2i(6, 4), Vector2i(6, 5)]
	elif bot_team == 3:
		border_cells = [Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3), Vector2i(8, 3)]
	else:
		border_cells = [Vector2i(3, 4), Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4), Vector2i(7, 4), Vector2i(8, 4)]
	var wall_count := 0
	for building in structures:
		if int(building.get("team", 0)) == bot_team and building.kind == "wall":
			wall_count += 1
	if wall_count < 4 and float(bot.cash) >= int(BUILDINGS["wall"].cost):
		for cell in border_cells:
			var occupied := false
			for building in structures:
				if building.cell == cell:
					occupied = true
					break
			if not occupied:
				_apply_multiplayer_action(-1, {"type":"build", "building":"wall", "cell":[cell.x, cell.y]})
				return
	var tower_count := 0
	for building in structures:
		if int(building.get("team", 0)) == bot_team and building.kind == "tower":
			tower_count += 1
	if tower_count < 2 and float(bot.cash) >= int(BUILDINGS["tower"].cost):
		var tower_cells: Array[Vector2i] = [Vector2i(3, 3), Vector2i(4, 4)] if bot_team == 1 else [Vector2i(8, 3), Vector2i(7, 4)] if bot_team == 2 else [Vector2i(3, 2), Vector2i(8, 2)] if bot_team == 3 else [Vector2i(3, 5), Vector2i(8, 5)]
		for cell in tower_cells:
			var occupied := false
			for building in structures:
				if building.cell == cell:
					occupied = true
					break
			if not occupied:
				_apply_multiplayer_action(-1, {"type":"build", "building":"tower", "cell":[cell.x, cell.y]})
				return
	var wall_weapon_installed := false
	for building in structures:
		if int(building.get("team", 0)) == bot_team and building.kind == "wall" and str(building.get("weapon", "")).is_empty() and float(bot.cash) >= 120.0:
			_apply_multiplayer_action(-1, {"type":"build", "building":"wall_arrow", "cell":[building.cell.x, building.cell.y]})
			wall_weapon_installed = true
			break
	if wall_weapon_installed:
		return
	var wall_level_now := int(team_wall_levels.get(bot_team, 1))
	var wall_upgrade_cost := int(round(180.0 * pow(float(wall_level_now), 1.22)))
	if wall_count > 0 and wall_level_now < 5 and float(bot.cash) >= wall_upgrade_cost:
		_apply_multiplayer_action(-1, {"type":"upgrade_wall"})
		return
	var unit_key := "recruit"
	if float(bot.cash) >= 2250.0:
		unit_key = "colossus"
	elif float(bot.cash) >= 1350.0:
		unit_key = "warden"
	elif float(bot.cash) >= 720.0:
		unit_key = "tank"
	elif float(bot.cash) >= 560.0:
		unit_key = "apc"
	elif float(bot.cash) >= 520.0:
		unit_key = "elite"
	elif float(bot.cash) >= 390.0:
		unit_key = "scout_car"
	elif float(bot.cash) >= 285.0:
		unit_key = "crossbow"
	elif float(bot.cash) >= 210.0:
		unit_key = "guardian"
	elif float(bot.cash) >= 190.0:
		unit_key = "archer"
	elif float(bot.cash) >= 165.0:
		unit_key = "swordsman"
	var spawn_cell := Vector2i(2, 4) if bot_team == 1 else Vector2i(9, 4) if bot_team == 2 else Vector2i(5, 2) if bot_team == 3 else Vector2i(5, 5)
	_apply_multiplayer_action(-1, {"type":"deploy", "unit":unit_key, "cell":[spawn_cell.x, spawn_cell.y], "target_team":human_team, "stance":"attack"})
