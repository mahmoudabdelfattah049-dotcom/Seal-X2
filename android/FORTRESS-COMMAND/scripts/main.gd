extends Control

const MapViewScript = preload("res://scripts/map_view.gd")
const STARTING_CASH := 500
const COSTS := {"tower": 120, "mine": 180, "worker": 80, "barracks": 220, "unit": 100}

var mode := "COOP"
var cash := STARTING_CASH
var mines := 0
var workers := 0
var stage := 1
var base_hp := 100
var enemies: Array[Dictionary] = []
var structures: Array[Dictionary] = []
var friendly_units: Array[Dictionary] = []
var selected_build := "tower"
var wave_clock := 0.0
var income_clock := 0.0
var wave_active := false
var wave_cleared := false
var tower_clock := 0.0
var map_view: Control
var status_label: Label
var cash_label: Label
var stage_label: Label
var base_label: Label
var message_label: Label
var build_buttons: Dictionary = {}

func _ready() -> void:
	_build_interface()
	_start_wave()
	_update_hud()

func _build_interface() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 8)
	root.add_theme_stylebox_override("panel", _panel_style(Color("#101a20")))
	add_child(root)

	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 54
	root.add_child(header)
	var title := Label.new()
	title.text = "FORTRESS COMMAND"
	title.add_theme_font_size_override("font_size", 25)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	cash_label = _make_label("CASH  $500", 18)
	header.add_child(cash_label)
	stage_label = _make_label("STAGE  1", 18)
	header.add_child(stage_label)
	base_label = _make_label("BASE  100%", 18)
	header.add_child(base_label)

	var mode_bar := HBoxContainer.new()
	root.add_child(mode_bar)
	_add_button(mode_bar, "CO-OP SURVIVAL", func(): _set_mode("COOP"))
	_add_button(mode_bar, "CONQUEST", func(): _set_mode("PVP"))
	status_label = _make_label("CO-OP: defend the base together", 15)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_bar.add_child(status_label)

	map_view = MapViewScript.new()
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view.custom_minimum_size = Vector2(500, 360)
	map_view.cell_pressed.connect(_on_map_cell_pressed)
	root.add_child(map_view)

	var build_bar := HBoxContainer.new()
	build_bar.custom_minimum_size.y = 48
	root.add_child(build_bar)
	_add_build_button(build_bar, "TOWER  $120", "tower")
	_add_build_button(build_bar, "MINE  $180", "mine")
	_add_build_button(build_bar, "BARRACKS  $220", "barracks")
	_add_build_button(build_bar, "WORKER  $80", "worker")
	_add_build_button(build_bar, "TRAIN UNIT  $100", "unit")

	var footer := HBoxContainer.new()
	root.add_child(footer)
	message_label = _make_label("Select a structure, then tap an empty tile.", 14)
	message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(message_label)
	_add_button(footer, "NEXT WAVE", func(): _start_wave(true))

func _process(delta: float) -> void:
	income_clock += delta
	if income_clock >= 5.0:
		income_clock = 0.0
		cash += mines * workers * 3
		_update_hud()
	if mode == "COOP" and wave_active:
		tower_clock += delta
		if tower_clock >= 0.8:
			tower_clock = 0.0
			_auto_defend()
		for i in range(enemies.size() - 1, -1, -1):
			var enemy: Dictionary = enemies[i]
			enemy.progress = float(enemy.get("progress", 0.0)) + delta * (0.018 + stage * 0.00035)
			if enemy.progress >= 1.0:
				base_hp = max(0, base_hp - int(enemy.get("damage", 8)))
				enemies.remove_at(i)
			else:
				enemies[i] = enemy
		if enemies.is_empty():
			wave_active = false
			wave_cleared = true
			message_label.text = "Wave cleared! Build up, then start the next wave."
		if base_hp <= 0:
			wave_active = false
			message_label.text = "BASE LOST — tap NEXT WAVE to restart the run."
		map_view.set_battle_state(structures, enemies, friendly_units, stage)
		_update_hud()

func _auto_defend() -> void:
	var damage := 0.0
	for structure in structures:
		if structure.kind == "tower":
			damage += 28.0
	for unit in friendly_units:
		damage += 12.0
	if damage <= 0.0 or enemies.is_empty():
		return
	var target: Dictionary = enemies[0]
	target.hp = float(target.get("hp", 100.0)) - damage
	if target.hp <= 0.0:
		enemies.remove_at(0)
	else:
		enemies[0] = target

func _set_mode(new_mode: String) -> void:
	mode = new_mode
	if mode == "COOP":
		status_label.text = "CO-OP SURVIVAL • defend the shared base"
		message_label.text = "Co-op wave-defense prototype. Local network lobby is the next milestone."
	else:
		status_label.text = "CONQUEST • capture forts and grow your economy"
		message_label.text = "Conquest prototype selected. Each player's wallet will remain independent."
	map_view.set_mode(mode)
	_update_hud()

func _add_build_button(parent: HBoxContainer, caption: String, kind: String) -> void:
	var button := Button.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 44
	button.pressed.connect(func(): _select_build(kind))
	parent.add_child(button)
	build_buttons[kind] = button

func _select_build(kind: String) -> void:
	selected_build = kind
	message_label.text = "Selected: %s. Tap an empty map tile." % kind.to_upper()

func _on_map_cell_pressed(cell: Vector2i) -> void:
	if selected_build == "worker":
		_buy_worker()
		return
	if selected_build == "unit":
		_train_unit()
		return
	var cost: int = COSTS.get(selected_build, 999999)
	if cash < cost:
		message_label.text = "Not enough cash. Need $%d." % cost
		return
	if cell.x < 2 or cell.x > 9 or cell.y < 1 or cell.y > 6:
		message_label.text = "That tile is reserved for a base or map boundary."
		return
	for item in structures:
		if item.cell == cell:
			message_label.text = "That tile is already occupied."
			return
	cash -= cost
	structures.append({"kind": selected_build, "cell": cell, "hp": 100})
	if selected_build == "mine":
		mines += 1
	map_view.set_battle_state(structures, enemies, friendly_units, stage)
	message_label.text = "%s built." % selected_build.capitalize()
	_update_hud()

func _buy_worker() -> void:
	if mines <= workers:
		message_label.text = "Build a mine with an available worker slot first."
		return
	if cash < COSTS.worker:
		message_label.text = "Not enough cash for a worker."
		return
	cash -= COSTS.worker
	workers += 1
	message_label.text = "Worker hired. Income is now active."
	_update_hud()

func _train_unit() -> void:
	if cash < COSTS.unit:
		message_label.text = "Not enough cash to train a unit."
		return
	cash -= COSTS.unit
	friendly_units.append({"progress": 0.0, "hp": 100})
	message_label.text = "Unit trained and assigned to automatic base defense."
	_update_hud()
	map_view.set_battle_state(structures, enemies, friendly_units, stage)

func _start_wave(force := false) -> void:
	if wave_active:
		message_label.text = "Finish the current wave first."
		return
	if base_hp <= 0:
		base_hp = 100
		cash = STARTING_CASH
		stage = 1
		mines = 0
		workers = 0
		structures.clear()
		friendly_units.clear()
		enemies.clear()
		wave_cleared = false
		message_label.text = "New run started."
	elif wave_cleared:
		stage += 1
		wave_cleared = false
	var count := 3 + stage * 2
	var boss := stage % 10 == 0
	if boss:
		count = 1 + int(stage / 10)
	for i in range(count):
		enemies.append({
			"progress": -float(i) * 0.075,
			"hp": 100.0 + stage * 22.0 if not boss else 900.0 + stage * 95.0,
			"boss": boss,
			"damage": 12 + stage if not boss else 35 + stage * 2
		})
	wave_active = true
	wave_clock = 0.0
	message_label.text = "BOSS WAVE %d! Coordinate your defenses." % stage if boss else "Wave %d incoming — protect the base!" % stage
	map_view.set_battle_state(structures, enemies, friendly_units, stage)
	_update_hud()

func _update_hud() -> void:
	cash_label.text = "CASH  $%d  •  MINES %d  •  WORKERS %d" % [cash, mines, workers]
	stage_label.text = "STAGE  %d%s" % [stage, "  BOSS" if stage % 10 == 0 else ""]
	base_label.text = "BASE  %d%%" % base_hp

func _make_label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	return label

func _add_button(parent: Node, caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(130, 42)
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
