extends Control
signal cell_pressed(cell: Vector2i)

const COLS := 12
const ROWS := 8
var structures: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var friendly_units: Array[Dictionary] = []
var stage := 1
var mode := "COOP"

func set_battle_state(new_structures: Array, new_enemies: Array, new_units: Array, current_stage: int) -> void:
	structures = new_structures.duplicate(true)
	enemies = new_enemies.duplicate(true)
	friendly_units = new_units.duplicate(true)
	stage = current_stage
	queue_redraw()

func set_mode(value: String) -> void:
	mode = value
	queue_redraw()

func _draw() -> void:
	var cell_w := size.x / COLS
	var cell_h := size.y / ROWS
	draw_rect(Rect2(Vector2.ZERO, size), Color("#17272a"))
	for y in range(ROWS):
		for x in range(COLS):
			var rect := Rect2(x * cell_w, y * cell_h, cell_w, cell_h)
			var shade := Color("#25443a") if (x + y) % 2 == 0 else Color("#203c34")
			draw_rect(rect, shade)
			draw_rect(rect, Color("#426052"), false, 1.0)
			if (x * 7 + y * 11) % 9 == 0 and x > 1 and x < 10:
				draw_circle(rect.position + rect.size * 0.5, min(cell_w, cell_h) * 0.07, Color("#55785a"))
	if mode == "PVP":
		_draw_base(Vector2(cell_w * 0.05, cell_h * 3.1), cell_w, cell_h, Color("#4c9be8"), "TEAM 1")
		_draw_base(Vector2(cell_w * 10.65, cell_h * 3.1), cell_w, cell_h, Color("#e36b58"), "TEAM 2")
		_draw_base(Vector2(cell_w * 5.35, cell_h * 0.05), cell_w, cell_h, Color("#d5ad45"), "TEAM 3")
		_draw_base(Vector2(cell_w * 5.35, cell_h * 6.1), cell_w, cell_h, Color("#58a879"), "TEAM 4")
		draw_circle(Vector2(cell_w * 6.0, cell_h * 4.0), min(cell_w, cell_h) * 0.12, Color("#e7e0bf"))
		draw_string(ThemeDB.fallback_font, Vector2(cell_w * 6.0 - 30, cell_h * 4.0 - 8), "MEET", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#172126"))
	else:
		_draw_base(Vector2(cell_w * 0.55, cell_h * 3.0), cell_w, cell_h, Color("#4c9be8"), "ALLY BASE")
		draw_line(Vector2(cell_w * 1.8, cell_h * 4.0), Vector2(cell_w * 5.8, cell_h * 4.0), Color("#8aa69a"), 2.0)

	for item in structures:
		var c: Vector2i = item.cell
		var center := Vector2((c.x + 0.5) * cell_w, (c.y + 0.5) * cell_h)
		var kind: String = item.kind
		var color := Color("#e9b84e") if kind == "tower" else Color("#b7a16d") if kind == "mine" else Color("#8295b2") if kind in ["barracks", "fort"] else Color("#c47d50") if kind == "cannon" else Color("#a8b4bd")
		var rect := Rect2(center - Vector2(cell_w * 0.30, cell_h * 0.30), Vector2(cell_w * 0.60, cell_h * 0.60))
		draw_rect(rect, color)
		draw_rect(rect, Color("#f4f0dc"), false, 2.0)
		var letter := "T" if kind == "tower" else "M" if kind == "mine" else "B" if kind == "barracks" else "F" if kind == "fort" else "C" if kind == "cannon" else "W"
		if kind == "wall" and not item.get("weapon", "").is_empty():
			letter = "A" if item.weapon == "arrows" else "L"
		draw_string(ThemeDB.fallback_font, center + Vector2(-5, 5), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#182126"))
		if kind == "wall":
			draw_string(ThemeDB.fallback_font, center + Vector2(-7, cell_h * 0.25), "L%d" % int(item.get("level", 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#182126"))
		var hp_ratio := clampf(float(item.get("hp", 1.0)) / maxf(1.0, float(item.get("max_hp", item.get("hp", 1.0)))), 0.0, 1.0)
		draw_rect(Rect2(center + Vector2(-cell_w * 0.28, cell_h * 0.34), Vector2(cell_w * 0.56, 3)), Color("#532d2b"))
		draw_rect(Rect2(center + Vector2(-cell_w * 0.28, cell_h * 0.34), Vector2(cell_w * 0.56 * hp_ratio, 3)), Color("#77d58a"))
		if not item.get("complete", true):
			var build_ratio := 1.0 - clampf(float(item.get("build_remaining", 0.0)) / 50.0, 0.0, 1.0)
			draw_rect(Rect2(rect.position, rect.size), Color(0.12, 0.16, 0.19, 0.55))
			draw_arc(center, min(cell_w, cell_h) * 0.34, -PI * 0.5, -PI * 0.5 + TAU * build_ratio, 24, Color("#f3d36c"), 3.0)

	for i in range(friendly_units.size()):
		var unit: Dictionary = friendly_units[i]
		var pos := Vector2(float(unit.get("x", (float(unit.get("progress", 0.05)) * 10.0 + 1.0))), float(unit.get("y", float(unit.get("lane", 0.5)) * ROWS))) * Vector2(cell_w, cell_h)
		var role: String = unit.get("role", "Melee")
		var team_id := int(unit.get("team", 1))
		var color := Color("#8ed0ff") if team_id == 1 else Color("#f18a78") if team_id == 2 else Color("#f3cf75") if team_id == 3 else Color("#82d49b")
		var radius: float = minf(cell_w, cell_h) * (0.23 if role.contains("Heavy") else 0.16)
		draw_circle(pos, radius, color)
		draw_circle(pos, radius, Color("#f5f8fa"), false, 1.5)
		var hp_ratio := clampf(float(unit.get("hp", 1)) / maxf(1.0, float(unit.get("max_hp", 1))), 0.0, 1.0)
		draw_rect(Rect2(pos + Vector2(-radius, -radius - 5), Vector2(radius * 2.0 * hp_ratio, 3)), Color("#75d58a"))
	for i in range(enemies.size()):
		var enemy: Dictionary = enemies[i]
		var p := clampf(float(enemy.get("progress", 0.0)), 0.0, 1.0)
		var pos := Vector2(cell_w * (10.7 - p * 8.8), cell_h * (3.0 + sin(p * 8.0 + i) * 1.2))
		var radius: float = minf(cell_w, cell_h) * (0.38 if enemy.get("final_boss", false) else 0.29 if enemy.get("boss", false) else 0.16)
		draw_circle(pos, radius, Color("#e95c53") if not enemy.get("boss", false) else Color("#a944d6"))
		draw_circle(pos, radius, Color("#ffd7ce"), false, 2.0)
		var hp_ratio := clampf(float(enemy.get("hp", 1)) / maxf(1.0, float(enemy.get("max_hp", 100.0))), 0.0, 1.0)
		draw_rect(Rect2(pos + Vector2(-radius, -radius - 5), Vector2(radius * 2.0 * hp_ratio, 3)), Color("#ef8c80"))
		if enemy.get("final_boss", false):
			draw_string(ThemeDB.fallback_font, pos + Vector2(-42, -radius - 10), "SIEGE TITAN", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#f6d0ff"))
	draw_string(ThemeDB.fallback_font, Vector2(12, 22), "TACTICAL MAP • STAGE %d" % stage, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#eaf2e9"))

func _draw_base(pos: Vector2, cw: float, ch: float, color: Color, caption: String) -> void:
	var rect := Rect2(pos, Vector2(cw * 1.25, ch * 1.7))
	draw_rect(rect, color)
	draw_rect(rect, Color("#e8f1f6"), false, 3.0)
	draw_string(ThemeDB.fallback_font, pos + Vector2(-3, ch * 1.05), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

func _draw_mine(pos: Vector2, cw: float, ch: float) -> void:
	draw_circle(pos, min(cw, ch) * 0.32, Color("#d7a944"))
	draw_circle(pos, min(cw, ch) * 0.17, Color("#f5dc8a"))
	draw_string(ThemeDB.fallback_font, pos + Vector2(-20, ch * 0.65), "GOLD MINE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_emit_cell(event.position)
	elif event is InputEventScreenTouch and event.pressed:
		_emit_cell(event.position)

func _emit_cell(point: Vector2) -> void:
	var cell_w := size.x / COLS
	var cell_h := size.y / ROWS
	var x := clampi(int(point.x / cell_w), 0, COLS - 1)
	var y := clampi(int(point.y / cell_h), 0, ROWS - 1)
	cell_pressed.emit(Vector2i(x, y))
