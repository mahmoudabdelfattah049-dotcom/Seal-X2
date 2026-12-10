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
		_draw_decoration(rect, x, y)
	_draw_base(Vector2(cell_w * 1.0, cell_h * 3.0), cell_w, cell_h, Color("#4c9be8"), "ALLY")
	if mode == "PVP":
		_draw_base(Vector2(cell_w * 10.0, cell_h * 3.0), cell_w, cell_h, Color("#e36b58"), "RIVAL")
	else:
		_draw_mine(Vector2(cell_w * 5.5, cell_h * 1.2), cell_w, cell_h)
	for item in structures:
		var c: Vector2i = item.cell
		var center := Vector2((c.x + 0.5) * cell_w, (c.y + 0.5) * cell_h)
		var kind: String = item.kind
		var color := Color("#e9b84e") if kind == "tower" else Color("#b7a16d") if kind == "mine" else Color("#8295b2")
		draw_rect(Rect2(center - Vector2(cell_w * 0.28, cell_h * 0.28), Vector2(cell_w * 0.56, cell_h * 0.56)), color)
		draw_rect(Rect2(center - Vector2(cell_w * 0.28, cell_h * 0.28), Vector2(cell_w * 0.56, cell_h * 0.56)), Color("#f4f0dc"), false, 2.0)
	for i in range(friendly_units.size()):
		var pos := Vector2(cell_w * (2.0 + float(i % 4) * 0.55), cell_h * (4.0 + float(i % 2) * 0.4))
		draw_circle(pos, min(cell_w, cell_h) * 0.16, Color("#a8d8ff"))
	for i in range(enemies.size()):
		var enemy: Dictionary = enemies[i]
		var p := clamp(float(enemy.get("progress", 0.0)), 0.0, 1.0)
		var pos := Vector2(cell_w * (10.2 - p * 7.8), cell_h * (3.0 + sin(p * 8.0 + i) * 1.2))
		var radius := min(cell_w, cell_h) * (0.27 if enemy.get("boss", false) else 0.16)
		draw_circle(pos, radius, Color("#e95c53") if not enemy.get("boss", false) else Color("#a944d6"))
		draw_circle(pos, radius, Color("#ffd7ce"), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(12, 22), "TACTICAL MAP  •  STAGE %d" % stage, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#eaf2e9"))

func _draw_decoration(rect: Rect2, x: int, y: int) -> void:
	if (x * 7 + y * 11) % 9 == 0 and x > 1 and x < 10:
		draw_circle(rect.position + rect.size * 0.5, min(rect.size.x, rect.size.y) * 0.07, Color("#55785a"))

func _draw_base(pos: Vector2, cw: float, ch: float, color: Color, caption: String) -> void:
	var rect := Rect2(pos, Vector2(cw * 1.15, ch * 1.7))
	draw_rect(rect, color)
	draw_rect(rect, Color("#e8f1f6"), false, 3.0)
	draw_string(ThemeDB.fallback_font, pos + Vector2(0, ch * 1.05), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

func _draw_mine(pos: Vector2, cw: float, ch: float) -> void:
	draw_circle(pos, min(cw, ch) * 0.32, Color("#d7a944"))
	draw_circle(pos, min(cw, ch) * 0.17, Color("#f5dc8a"))
	draw_string(ThemeDB.fallback_font, pos + Vector2(-20, ch * 0.65), "MINE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)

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
