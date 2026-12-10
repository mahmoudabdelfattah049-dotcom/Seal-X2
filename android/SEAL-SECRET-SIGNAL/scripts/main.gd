extends Node3D

# SEAL: SECRET SIGNAL — server-authoritative local Wi-Fi prototype.
const PORT := 24861
const MAX_PLAYERS := 10
const MIN_PLAYERS := 3
const DURATIONS := [90, 120, 300, 600]
const SAFE_MIN := 25.0
const SAFE_MAX := 35.0
const GRACE_SECONDS := 10.0
const MEETING_SECONDS := 45.0
const EMERGENCY_COOLDOWN := 10.0
const KILL_UNLOCK := 5.0
const KILL_COOLDOWN := 30.0
const MOVE_SPEED := 6.2
const KILL_RANGE := 2.35

var peer: ENetMultiplayerPeer
var is_host := false
var local_id := 1
var players: Dictionary = {} # id -> authoritative state
var avatars: Dictionary = {}
var safe_sectors: Array[int] = []
var local_is_impostor := false
var local_role_known := false
var round_running := false
var meeting_active := false
var round_duration := 300.0
var round_elapsed := 0.0
var safe_timer := 0.0
var meeting_timer := 0.0
var emergency_cooldown := 0.0
var kill_cooldowns: Dictionary = {}
var unsafe_timers: Dictionary = {}
var camp_state: Dictionary = {}
var signal_remaining := 0.0
var signal_message := ""
var move_input := Vector2.ZERO
var move_send_accumulator := 0.0
var ui: CanvasLayer
var status_label: Label
var roster_label: Label
var role_label: Label
var safe_label: Label
var signal_label: Label
var ip_input: LineEdit
var host_ip_label: Label
var duration_select: OptionButton
var start_button: Button
var action_button: Button
var sector_nodes: Array[Node3D] = []
var solid_rects: Array[Rect2] = []
var safe_rings: Array[MeshInstance3D] = []
var body_positions: Array[Vector3] = []
var body_nodes: Array[Node3D] = []
var world_root: Node3D
var player_root: Node3D
var meeting_countdown_label: Label
var round_clock_label: Label

const SECTOR_CENTERS := [Vector3(0, 0, -15), Vector3(15, 0, 0), Vector3(0, 0, 15), Vector3(-15, 0, 0)]
const SECTOR_NAMES := ["المختبر", "الطاقة", "الإدارة", "المخازن"]
const SECTOR_COLORS := [Color("#32b8d5"), Color("#e5a33d"), Color("#a78bfa"), Color("#45c58b")]

func _ready() -> void:
	randomize()
	_build_world()
	_build_ui()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	set_process(true)

func _process(delta: float) -> void:
	if is_host:
		_server_tick(delta)
	elif peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		move_send_accumulator += delta
		if move_send_accumulator >= 0.075:
			move_send_accumulator = 0.0
			rpc_id(1, "_rpc_submit_move", move_input)
	if not is_host and meeting_active:
		meeting_timer = maxf(0.0, meeting_timer - delta)
	_update_hud()

func _server_tick(delta: float) -> void:
	if players.has(1):
		players[1].input = move_input.limit_length(1.0)
	for id_variant in kill_cooldowns.keys():
		var killer_id := int(id_variant)
		kill_cooldowns[killer_id] = maxf(0.0, float(kill_cooldowns[killer_id]) - delta)
	if round_running:
		round_elapsed += delta
		safe_timer -= delta
		if safe_timer <= 0.0:
			_rotate_safe_sectors()
		if round_elapsed >= round_duration:
			_end_round("انتهى الوقت")
	if meeting_active:
		meeting_timer -= delta
		if meeting_timer <= 0.0:
			meeting_active = false
			round_running = true
			emergency_cooldown = EMERGENCY_COOLDOWN
			_rpc_meeting_state.rpc(false, 0.0)
			_broadcast_status("انتهى الاجتماع — استؤنفت الجولة")
	if emergency_cooldown > 0.0:
		emergency_cooldown = maxf(0.0, emergency_cooldown - delta)
	if signal_remaining > 0.0:
		signal_remaining = maxf(0.0, signal_remaining - delta)
		if signal_remaining == 0.0:
			signal_message = ""
	for id_variant in players.keys():
		var id := int(id_variant)
		var state: Dictionary = players[id]
		if not state.alive:
			continue
		var direction: Vector2 = state.input
		if round_running and not meeting_active and direction.length() > 0.01:
			var p: Vector3 = state.position
			var step := direction * MOVE_SPEED * delta
			var next_position := p + Vector3(step.x, 0.0, step.y)
			if not _position_blocked(next_position):
				p = next_position
			else:
				# Allow sliding along walls instead of stopping all movement.
				var x_position := Vector3(p.x + step.x, p.y, p.z)
				if not _position_blocked(x_position):
					p.x = x_position.x
				var z_position := Vector3(p.x, p.y, p.z + step.y)
				if not _position_blocked(z_position):
					p.z = z_position.z
			p.x = clampf(p.x, -21.0, 21.0)
			p.z = clampf(p.z, -21.0, 21.0)
			state.position = p
		var sector := _sector_for_position(state.position)
		state.sector = sector
		_update_camp_signal(id, sector, delta)
		if round_running and not meeting_active and sector >= 0 and not state.impostor and not safe_sectors.has(sector):
			unsafe_timers[id] = float(unsafe_timers.get(id, 0.0)) + delta
			if unsafe_timers[id] >= GRACE_SECONDS:
				state.alive = false
				state.input = Vector2.ZERO
				_broadcast_status("تم إقصاء لاعب لعدم مغادرة قطاع الخطر")
				_evaluate_win_condition()
		else:
			unsafe_timers[id] = 0.0
		players[id] = state
	_sync_world()
	if round_running or meeting_active:
		_broadcast_snapshot()
	if not is_host and meeting_active:
		meeting_timer = maxf(0.0, meeting_timer - delta)

func _build_world() -> void:
	world_root = Node3D.new()
	world_root.name = "ResearchFacility01"
	add_child(world_root)
	player_root = Node3D.new()
	player_root.name = "Crew"
	world_root.add_child(player_root)
	_make_box(world_root, Vector3(0, -0.25, 0), Vector3(52, 0.5, 52), Color("#111d2b"))
	_make_box(world_root, Vector3(0, -0.02, 0), Vector3(9.5, 0.12, 9.5), Color("#1c3444"))
	_make_cylinder(world_root, Vector3(0, 0.15, 0), 2.6, 0.28, Color("#22b8cf"))
	_make_cylinder(world_root, Vector3(0, 0.55, 0), 1.25, 1.0, Color("#e05252"))
	_make_cylinder(world_root, Vector3(0, 1.1, 0), 0.28, 1.3, Color("#ffcc66"))
	# Central meeting console and clear visual landmark.
	_make_box(world_root, Vector3(0, 0.62, 3.0), Vector3(1.65, 1.24, 1.15), Color("#263d50"))
	_make_box(world_root, Vector3(0, 1.34, 2.40), Vector3(1.15, 0.72, 0.10), Color("#203747"))
	_make_box(world_root, Vector3(0, 1.34, 2.34), Vector3(0.92, 0.50, 0.035), Color("#e05252"))
	_make_cylinder(world_root, Vector3(0, 1.98, 3.0), 0.25, 0.18, Color("#ffcc66"))
	var hub_sign := Label3D.new()
	hub_sign.text = "MEETING HUB"
	hub_sign.position = Vector3(0, 2.5, -2.7)
	hub_sign.font_size = 58
	hub_sign.outline_size = 9
	hub_sign.modulate = Color("#9be7f2")
	world_root.add_child(hub_sign)
	# Four distinct research wings with open doorways and connecting corridors.
	for i in range(4):
		var center: Vector3 = SECTOR_CENTERS[i]
		var wing := Node3D.new()
		wing.name = "Wing_%d" % i
		wing.position = center
		world_root.add_child(wing)
		sector_nodes.append(wing)
		_make_box(wing, Vector3(0, -0.02, 0), Vector3(13.2, 0.14, 13.2), Color("#192b3b"))
		_make_box(wing, Vector3(0, 0.08, 0), Vector3(10.5, 0.08, 10.5), Color("#24394a"))
		# Perimeter walls, leaving the inward-facing gate open.
		_make_wall(wing, Vector3(0, 1.45, -6.35), Vector3(13.2, 2.9, 0.32), Color("#33495b"))
		_make_wall(wing, Vector3(-6.35, 1.45, 0), Vector3(0.32, 2.9, 13.2), Color("#33495b"))
		_make_wall(wing, Vector3(6.35, 1.45, 0), Vector3(0.32, 2.9, 13.2), Color("#33495b"))
		if i == 0:
			_make_wall(wing, Vector3(-3.35, 1.45, 6.35), Vector3(5.3, 2.9, 0.32), Color("#33495b"))
			_make_wall(wing, Vector3(3.35, 1.45, 6.35), Vector3(5.3, 2.9, 0.32), Color("#33495b"))
		elif i == 1:
			_make_wall(wing, Vector3(-6.35, 1.45, -3.35), Vector3(0.32, 2.9, 5.3), Color("#33495b"))
			_make_wall(wing, Vector3(-6.35, 1.45, 3.35), Vector3(0.32, 2.9, 5.3), Color("#33495b"))
		elif i == 2:
			_make_wall(wing, Vector3(-3.35, 1.45, -6.35), Vector3(5.3, 2.9, 0.32), Color("#33495b"))
			_make_wall(wing, Vector3(3.35, 1.45, -6.35), Vector3(5.3, 2.9, 0.32), Color("#33495b"))
		else:
			_make_wall(wing, Vector3(6.35, 1.45, -3.35), Vector3(0.32, 2.9, 5.3), Color("#33495b"))
			_make_wall(wing, Vector3(6.35, 1.45, 3.35), Vector3(0.32, 2.9, 5.3), Color("#33495b"))
		# Sector-specific equipment islands and luminous consoles.
		_make_box(wing, Vector3(-3.4, 0.65, -2.8), Vector3(2.1, 1.3, 2.1), Color("#344b5d"))
		_make_box(wing, Vector3(3.4, 0.65, 2.8), Vector3(2.1, 1.3, 2.1), Color("#344b5d"))
		_make_box(wing, Vector3(0, 0.28, -4.6), Vector3(3.8, 0.55, 0.45), SECTOR_COLORS[i])
		_make_cylinder(wing, Vector3(0, 0.18, 0), 1.3, 0.12, SECTOR_COLORS[i])
		_build_sector_props(wing, i)
		var wing_light := OmniLight3D.new()
		wing_light.position = Vector3(0, 3.0, 0)
		wing_light.light_color = SECTOR_COLORS[i]
		wing_light.light_energy = 0.72
		wing_light.omni_range = 12.0
		wing_light.shadow_enabled = false
		wing.add_child(wing_light)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 5.0
		torus.outer_radius = 5.18
		ring.mesh = torus
		ring.position = center + Vector3(0, 0.14, 0)
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color("#50e890")
		ring_mat.emission_enabled = true
		ring_mat.emission = Color("#20e879")
		ring.material_override = ring_mat
		ring.visible = false
		world_root.add_child(ring)
		safe_rings.append(ring)
	# Fast diagonal access corridors link adjacent wings around the hub.
	_make_box(world_root, Vector3(0, 0.015, -8.5), Vector3(3.8, 0.08, 8.0), Color("#284657"))
	_make_box(world_root, Vector3(8.5, 0.015, 0), Vector3(8.0, 0.08, 3.8), Color("#284657"))
	_make_box(world_root, Vector3(0, 0.015, 8.5), Vector3(3.8, 0.08, 8.0), Color("#284657"))
	_make_box(world_root, Vector3(-8.5, 0.015, 0), Vector3(8.0, 0.08, 3.8), Color("#284657"))
	var camera := Camera3D.new()
	camera.name = "TacticalCamera"
	camera.position = Vector3(0, 39, 39)
	camera.rotation_degrees = Vector3(-48, 0, 0)
	camera.current = true
	camera.fov = 58
	add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -25, 0)
	light.light_energy = 1.25
	add_child(light)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#09131f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8da9c2")
	env.ambient_light_energy = 0.65
	environment.environment = env
	add_child(environment)

func _build_sector_props(wing: Node3D, sector: int) -> void:
	var sign := Label3D.new()
	sign.text = ["LAB / 01", "POWER / 02", "ADMIN / 03", "STORAGE / 04"][sector]
	sign.position = Vector3(0, 2.55, -5.35)
	sign.font_size = 64
	sign.outline_size = 10
	sign.modulate = SECTOR_COLORS[sector]
	sign.no_depth_test = false
	wing.add_child(sign)
	match sector:
		0:
			# Research benches and sample columns.
			_make_box(wing, Vector3(-3.4, 0.9, 0.1), Vector3(2.8, 0.18, 1.15), Color("#496477"))
			_make_box(wing, Vector3(3.4, 0.9, -0.1), Vector3(2.8, 0.18, 1.15), Color("#496477"))
			for x in [-3.4, 3.4]:
				_make_cylinder(wing, Vector3(x, 1.42, -0.1), 0.34, 0.9, Color("#74c7d8"))
				_make_cylinder(wing, Vector3(x, 1.95, -0.1), 0.38, 0.12, Color("#d8f5fa"))
		1:
			# Twin power pylons and a central generator block.
			for x in [-3.6, 3.6]:
				_make_cylinder(wing, Vector3(x, 1.35, 0.0), 0.72, 2.5, Color("#6a5360"))
				_make_cylinder(wing, Vector3(x, 2.68, 0.0), 0.86, 0.18, SECTOR_COLORS[sector])
			_make_box(wing, Vector3(0, 0.72, -2.6), Vector3(2.2, 1.4, 1.6), Color("#59495a"))
		2:
			# Administrative desks with illuminated monitor panels.
			for x in [-3.3, 0.0, 3.3]:
				_make_box(wing, Vector3(x, 0.82, -2.0), Vector3(2.35, 0.16, 1.25), Color("#46566b"))
				_make_box(wing, Vector3(x, 1.48, -2.35), Vector3(1.05, 0.82, 0.12), Color("#283f55"))
				_make_box(wing, Vector3(x, 1.48, -2.27), Vector3(0.86, 0.62, 0.035), Color("#8a9fbd"))
		3:
			# Stacked storage containers, kept clear of the entrance lane.
			for x in [-3.6, 3.6]:
				_make_box(wing, Vector3(x, 0.65, -2.5), Vector3(2.0, 1.2, 2.0), Color("#526a63"))
				_make_box(wing, Vector3(x, 1.85, -2.5), Vector3(1.55, 1.15, 1.55), Color("#687b70"))
				_make_box(wing, Vector3(x, 0.65, 2.5), Vector3(1.65, 1.2, 1.65), Color("#455e58"))

func _position_blocked(position: Vector3) -> bool:
	var point := Vector2(position.x, position.z)
	for obstacle in solid_rects:
		if obstacle.grow(0.3).has_point(point):
			return true
	return false

func _make_wall(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	_make_box(parent, pos, size, color)
	var world_pos := parent.global_position + pos
	solid_rects.append(Rect2(
		Vector2(world_pos.x - size.x * 0.5, world_pos.z - size.z * 0.5),
		Vector2(size.x, size.z)
	))

func _make_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.28
	mat.roughness = 0.62
	mesh.material_override = mat
	parent.add_child(mesh)

func _make_cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	mesh.mesh = shape
	mesh.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.35
	mat.roughness = 0.5
	mesh.material_override = mat
	parent.add_child(mesh)

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 16)
	panel.custom_minimum_size = Vector2(330, 0)
	ui.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	panel.add_child(col)
	var title := Label.new()
	title.text = "SEAL  /  SECRET SIGNAL"
	title.add_theme_font_size_override("font_size", 22)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "RESEARCH FACILITY 01  •  LOCAL WI-FI"
	sub.add_theme_font_size_override("font_size", 11)
	col.add_child(sub)
	duration_select = OptionButton.new()
	for label in ["90 ثانية", "دقيقتان", "5 دقائق", "10 دقائق"]:
		duration_select.add_item(label)
	duration_select.select(2)
	col.add_child(duration_select)
	var host_btn := Button.new()
	host_btn.text = "إنشاء غرفة"
	host_btn.pressed.connect(_host_game)
	col.add_child(host_btn)
	host_ip_label = Label.new()
	host_ip_label.text = "عنوان IP سيظهر هنا بعد إنشاء الغرفة."
	host_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(host_ip_label)
	ip_input = LineEdit.new()
	ip_input.placeholder_text = "IP جهاز الهوست"
	ip_input.text = "192.168.4.1"
	col.add_child(ip_input)
	var join_btn := Button.new()
	join_btn.text = "انضمام للغرفة"
	join_btn.pressed.connect(_join_game)
	col.add_child(join_btn)
	start_button = Button.new()
	start_button.text = "بدء الجولة (للهوست)"
	start_button.pressed.connect(_start_round)
	start_button.disabled = true
	col.add_child(start_button)
	role_label = Label.new()
	role_label.text = "الدور: لم تبدأ الجولة"
	role_label.add_theme_font_size_override("font_size", 16)
	col.add_child(role_label)
	safe_label = Label.new()
	safe_label.text = "القطاعات الآمنة: —"
	safe_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(safe_label)
	signal_label = Label.new()
	signal_label.text = "إشارات النشاط: هادئة"
	signal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(signal_label)
	round_clock_label = Label.new()
	round_clock_label.text = "الوقت: —"
	col.add_child(round_clock_label)
	roster_label = Label.new()
	roster_label.text = "اللاعبون: 0"
	roster_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(roster_label)
	status_label = Label.new()
	status_label.text = "هوست واحد ينشئ نقطة اتصال، والبقية ينضمون عبر نفس الشبكة."
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status_label)
	var controls := HBoxContainer.new()
	col.add_child(controls)
	_add_hold_button(controls, "◀", Vector2.LEFT)
	_add_hold_button(controls, "▲", Vector2.UP)
	_add_hold_button(controls, "▼", Vector2.DOWN)
	_add_hold_button(controls, "▶", Vector2.RIGHT)
	action_button = Button.new()
	action_button.text = "بلاغ / طوارئ"
	action_button.pressed.connect(_request_action)
	col.add_child(action_button)
	var help := Label.new()
	help.text = "تحرك بالأزرار • البلاغ قرب جثة، والطوارئ من المركز"
	help.add_theme_font_size_override("font_size", 11)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(help)

func _add_hold_button(parent: HBoxContainer, caption: String, direction: Vector2) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(54, 48)
	button.button_down.connect(func(): move_input += direction; move_input = move_input.limit_length(1.0))
	button.button_up.connect(func(): move_input -= direction; move_input = move_input.limit_length(1.0))
	parent.add_child(button)

func _host_game() -> void:
	if multiplayer.multiplayer_peer != null:
		_set_status("أنت متصل بالفعل بغرفة.")
		return
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_server(PORT, MAX_PLAYERS - 1)
	if result != OK:
		_set_status("فشل إنشاء الغرفة. رمز الخطأ: %d" % result)
		return
	multiplayer.multiplayer_peer = peer
	is_host = true
	local_id = multiplayer.get_unique_id()
	players[local_id] = _new_player("HOST")
	_refresh_roster()
	start_button.disabled = false
	var addresses := _get_local_ipv4_addresses()
	host_ip_label.text = "IP الهوست: " + ("، ".join(addresses) if not addresses.is_empty() else "تعذر اكتشافه — افحص إعدادات الشبكة")
	_set_status("الغرفة جاهزة على المنفذ %d — شارك عنوان IP الظاهر مع اللاعبين." % PORT)

func _get_local_ipv4_addresses() -> PackedStringArray:
	var result: PackedStringArray = []
	for address in IP.get_local_addresses():
		if address.contains(".") and not address.begins_with("127.") and not address.begins_with("169.254."):
			result.append(address)
	return result

func _join_game() -> void:
	if multiplayer.multiplayer_peer != null:
		_set_status("أنت متصل بالفعل.")
		return
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_client(ip_input.text.strip_edges(), PORT)
	if result != OK:
		_set_status("تعذر بدء الاتصال. راجع عنوان IP.")
		return
	multiplayer.multiplayer_peer = peer
	is_host = false
	_set_status("جارٍ الاتصال بالهوست...")

func _new_player(player_name: String) -> Dictionary:
	return {"name": player_name, "position": Vector3.ZERO, "input": Vector2.ZERO, "alive": true, "impostor": false, "sector": -1}

func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	if players.size() >= MAX_PLAYERS or round_running or meeting_active:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	players[id] = _new_player("PLAYER %d" % id)
	_broadcast_status("انضم لاعب جديد — %d/%d" % [players.size(), MAX_PLAYERS])
	if round_running or meeting_active:
		var partner_ids: Array[int] = []
		for other_variant in players.keys():
			var other_id := int(other_variant)
			if other_id != id and players[other_id].impostor:
				partner_ids.append(other_id)
		rpc_id(id, "_rpc_private_role", players[id].impostor, partner_ids)
		if not players[id].impostor and not safe_sectors.is_empty():
			rpc_id(id, "_rpc_private_safe_sectors", safe_sectors)
	_broadcast_snapshot()
	_refresh_roster()

func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	if avatars.has(id):
		avatars[id].queue_free()
		avatars.erase(id)
	unsafe_timers.erase(id)
	kill_cooldowns.erase(id)
	camp_state.erase(id)
	if is_host:
		_broadcast_status("غادر لاعب — %d متبقٍ" % players.size())
		_refresh_roster()
		_broadcast_snapshot()
		if round_running:
			_evaluate_win_condition()

func _on_connected() -> void:
	local_id = multiplayer.get_unique_id()
	_set_status("اتصلت بالغرفة. انتظر بدء الجولة من الهوست.")

func _on_connection_failed() -> void:
	_set_status("فشل الاتصال. تأكد أن الجهازين على نفس نقطة الاتصال.")

func _on_server_disconnected() -> void:
	_set_status("انقطع اتصال الهوست.")
	round_running = false
	meeting_active = false

func _start_round() -> void:
	if not is_host:
		return
	if players.size() < MIN_PLAYERS:
		_set_status("تحتاج إلى 3 لاعبين على الأقل لبدء الجولة.")
		return
	var impostor_count := 1 if players.size() <= 6 else 2
	var ids: Array = players.keys()
	ids.shuffle()
	for id in players:
		players[id].impostor = ids.slice(0, impostor_count).has(id)
		players[id].alive = true
		var spawn_angle := TAU * float(ids.find(id)) / float(maxi(1, ids.size()))
		players[id].position = Vector3(cos(spawn_angle) * 2.4, 0.0, sin(spawn_angle) * 2.4)
		players[id].input = Vector2.ZERO
		unsafe_timers[id] = 0.0
		kill_cooldowns[id] = 0.0
		camp_state[id] = {"sector": -2, "seconds": 0.0, "pulse": 0.0}
	round_duration = float(DURATIONS[duration_select.selected])
	round_elapsed = 0.0
	meeting_active = false
	emergency_cooldown = 0.0
	body_positions.clear()
	for body in body_nodes:
		body.queue_free()
	body_nodes.clear()
	_rpc_clear_bodies.rpc()
	for id_variant in players.keys():
		var id := int(id_variant)
		var partners: Array[int] = []
		if players[id].impostor:
			for other in ids:
				if other != id and players[other].impostor:
					partners.append(int(other))
		if id == 1:
			local_is_impostor = players[id].impostor
			local_role_known = true
			_show_private_role(local_is_impostor, partners)
		else:
			rpc_id(id, "_rpc_private_role", players[id].impostor, partners)
	round_running = true
	_rpc_round_started.rpc(round_duration)
	_rotate_safe_sectors()
	_broadcast_status("بدأت الجولة — %d لاعبين" % players.size())
	_broadcast_snapshot()
	_refresh_roster()

func _rotate_safe_sectors() -> void:
	var choices := [0, 1, 2, 3]
	choices.shuffle()
	safe_sectors = [choices[0], choices[1]]
	safe_timer = randf_range(SAFE_MIN, SAFE_MAX)
	for id_variant in players.keys():
		var id := int(id_variant)
		if not players[id].impostor:
			if id == 1:
				_apply_safe_sectors(safe_sectors)
			else:
				rpc_id(id, "_rpc_private_safe_sectors", safe_sectors)
	_broadcast_status("تغيرت إشارات القطاعات الآمنة.")

@rpc("authority", "call_remote", "reliable")
func _rpc_round_started(seconds: float) -> void:
	round_duration = seconds
	round_elapsed = 0.0
	round_running = true
	meeting_active = false

@rpc("authority", "call_remote", "reliable")
func _rpc_private_role(is_impostor: bool, partners: Array) -> void:
	round_running = true
	local_is_impostor = is_impostor
	local_role_known = true
	_show_private_role(is_impostor, partners)

func _show_private_role(is_impostor: bool, partners: Array) -> void:
	role_label.text = "دورك: %s" % ("مندس" if is_impostor else "فرد طاقم")
	if is_impostor:
		safe_label.text = "أنت لا ترى إشارات الأمان."
		if not partners.is_empty():
			role_label.text += " • شريكك: " + str(partners)
	else:
		safe_label.text = "راقب إشارات القطاعات الآمنة."

@rpc("authority", "call_remote", "reliable")
func _rpc_private_safe_sectors(sectors: Array) -> void:
	_apply_safe_sectors(sectors)

func _apply_safe_sectors(sectors: Array) -> void:
	if local_is_impostor:
		safe_label.text = "أنت لا ترى إشارات الأمان."
		for ring in safe_rings:
			ring.visible = false
		return
	var visible_names: PackedStringArray = []
	for sector_value in sectors:
		visible_names.append(_sector_name(int(sector_value)))
	safe_label.text = "الآمن: " + "، ".join(visible_names)
	for i in range(4):
		safe_rings[i].visible = sectors.has(i)

func _sector_name(index: int) -> String:
	return SECTOR_NAMES[index] if index >= 0 and index < 4 else "المركز"

func _sector_for_position(p: Vector3) -> int:
	var best := 999.0
	var result := -1
	for i in range(4):
		var d := Vector2(p.x - SECTOR_CENTERS[i].x, p.z - SECTOR_CENTERS[i].z).length()
		if d < best:
			best = d
			result = i
	return result if best < 11.0 else -1

@rpc("any_peer", "call_remote", "unreliable")
func _rpc_submit_move(direction: Vector2) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or not players[sender].alive:
		return
	players[sender].input = direction.limit_length(1.0)

func _request_action() -> void:
	if multiplayer.multiplayer_peer == null:
		return
	if is_host:
		_server_action(local_id)
	else:
		rpc_id(1, "_rpc_request_action")

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_action() -> void:
	if is_host:
		_server_action(multiplayer.get_remote_sender_id())

func _server_action(actor_id: int) -> void:
	if not is_host or not players.has(actor_id) or not players[actor_id].alive or not round_running:
		return
	var actor_pos: Vector3 = players[actor_id].position
	var near_body := -1
	for i in range(body_positions.size()):
		if actor_pos.distance_to(body_positions[i]) < 3.0:
			near_body = i
			break
	if near_body >= 0:
		body_positions.remove_at(near_body)
		if near_body < body_nodes.size():
			body_nodes[near_body].queue_free()
			body_nodes.remove_at(near_body)
		_rpc_body_reported.rpc(near_body)
		_begin_meeting("تم الإبلاغ عن جثة")
	elif actor_pos.length() < 4.6:
		if emergency_cooldown > 0.0:
			_broadcast_status("زر الطوارئ غير متاح حتى انتهاء التهدئة.")
			return
		_begin_meeting("اجتماع طارئ من المركز")
	else:
		_try_eliminate(actor_id)

func _try_eliminate(actor_id: int) -> void:
	if not players[actor_id].impostor or round_elapsed < KILL_UNLOCK:
		_broadcast_status("لا يمكن تنفيذ الإجراء هنا.")
		return
	if float(kill_cooldowns.get(actor_id, 0.0)) > 0.0:
		_broadcast_status("قدرة الإقصاء في فترة تهدئة.")
		return
	var nearest_id := -1
	var nearest_distance := KILL_RANGE
	for id_variant in players.keys():
		var id := int(id_variant)
		if id == actor_id or not players[id].alive or players[id].impostor:
			continue
		var distance: float = players[actor_id].position.distance_to(players[id].position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_id = id
	if nearest_id < 0:
		_broadcast_status("لا يوجد لاعب قريب بما يكفي.")
		return
	players[nearest_id].alive = false
	players[nearest_id].input = Vector2.ZERO
	body_positions.append(players[nearest_id].position)
	_create_body(players[nearest_id].position)
	_rpc_body_created.rpc(players[nearest_id].position)
	kill_cooldowns[actor_id] = KILL_COOLDOWN
	_broadcast_status("تم العثور على إشارة طوارئ جديدة — يمكن الإبلاغ عنها.")
	_broadcast_snapshot()
	_evaluate_win_condition()

func _update_camp_signal(player_id: int, sector: int, delta: float) -> void:
	if sector < 0 or not players[player_id].alive:
		camp_state[player_id] = {"sector": -2, "seconds": 0.0, "pulse": 0.0}
		return
	var data: Dictionary = camp_state.get(player_id, {"sector": -2, "seconds": 0.0, "pulse": 0.0})
	if int(data.sector) != sector:
		data = {"sector": sector, "seconds": 0.0, "pulse": 0.0}
	data.seconds = float(data.seconds) + delta
	data.pulse = float(data.pulse) + delta
	if float(data.seconds) >= 18.0 and float(data.pulse) >= 22.0:
		data.pulse = 0.0
		_rpc_signal_pulse.rpc(sector)
		_show_signal_pulse(sector)
	camp_state[player_id] = data

func _show_signal_pulse(sector: int) -> void:
	signal_message = "إشارة نشاط مرتفع في قطاع " + _sector_name(sector) + " — دون تحديد هوية اللاعب"
	signal_remaining = 8.0

@rpc("authority", "call_remote", "reliable")
func _rpc_signal_pulse(sector: int) -> void:
	_show_signal_pulse(sector)

@rpc("authority", "call_remote", "reliable")
func _rpc_body_created(position: Vector3) -> void:
	body_positions.append(position)
	_create_body(position)

@rpc("authority", "call_remote", "reliable")
func _rpc_body_reported(index: int) -> void:
	if index >= 0 and index < body_positions.size():
		body_positions.remove_at(index)
	if index >= 0 and index < body_nodes.size():
		body_nodes[index].queue_free()
		body_nodes.remove_at(index)

@rpc("authority", "call_remote", "reliable")
func _rpc_clear_bodies() -> void:
	body_positions.clear()
	for body in body_nodes:
		body.queue_free()
	body_nodes.clear()

func _evaluate_win_condition() -> void:
	var alive_impostors := 0
	var alive_crew := 0
	for player_id in players:
		if not players[player_id].alive:
			continue
		if players[player_id].impostor:
			alive_impostors += 1
		else:
			alive_crew += 1
	if alive_impostors == 0:
		_end_round("فاز الطاقم — تم كشف جميع المندسين")
	elif alive_impostors >= alive_crew:
		_end_round("فاز المندسون — أصبح عددهم مساويًا للطاقم أو أكبر")

func _create_body(position: Vector3) -> void:
	var body := Node3D.new()
	body.position = position
	world_root.add_child(body)
	_make_cylinder(body, Vector3(0, 0.18, 0), 0.42, 0.22, Color("#e05b67"))
	_make_box(body, Vector3(0, 0.42, 0), Vector3(0.55, 0.12, 0.2), Color("#ffbd69"))
	body_nodes.append(body)

func _begin_meeting(reason: String) -> void:
	if meeting_active or not round_running:
		return
	meeting_active = true
	round_running = false
	meeting_timer = MEETING_SECONDS
	_broadcast_status(reason + " — اجتماع 45 ثانية، تحدثوا مباشرة دون دردشة نصية.")
	_rpc_meeting_state.rpc(true, MEETING_SECONDS)

@rpc("authority", "call_remote", "reliable")
func _rpc_meeting_state(active: bool, seconds: float) -> void:
	meeting_active = active
	round_running = not active
	meeting_timer = seconds

func _end_round(reason: String) -> void:
	round_running = false
	meeting_active = false
	_broadcast_status("انتهت الجولة: " + reason)
	_rpc_round_ended.rpc(reason)

@rpc("authority", "call_remote", "reliable")
func _rpc_round_ended(reason: String) -> void:
	round_running = false
	meeting_active = false
	_set_status("انتهت الجولة: " + reason)

func _broadcast_snapshot() -> void:
	var snapshot: Dictionary = {
		"players": [],
		"round_elapsed": round_elapsed,
		"round_duration": round_duration,
		"meeting_active": meeting_active,
		"meeting_timer": meeting_timer,
		"emergency_cooldown": emergency_cooldown
	}
	for id_variant in players.keys():
		var id := int(id_variant)
		snapshot.players.append({"id": id, "position": players[id].position, "alive": players[id].alive})
	_rpc_receive_snapshot.rpc(snapshot)

@rpc("authority", "call_remote", "unreliable")
func _rpc_receive_snapshot(snapshot: Dictionary) -> void:
	round_elapsed = float(snapshot.get("round_elapsed", round_elapsed))
	round_duration = float(snapshot.get("round_duration", round_duration))
	meeting_active = bool(snapshot.get("meeting_active", meeting_active))
	if meeting_active:
		meeting_timer = float(snapshot.get("meeting_timer", meeting_timer))
	emergency_cooldown = float(snapshot.get("emergency_cooldown", emergency_cooldown))
	var present_ids: Array[int] = []
	for item in snapshot.get("players", []):
		var id := int(item.id)
		present_ids.append(id)
		if not avatars.has(id):
			avatars[id] = _create_avatar(id, id == local_id)
		var avatar: Node3D = avatars[id]
		avatar.visible = bool(item.alive)
		avatar.position = item.position
	for existing_variant in avatars.keys():
		var existing_id := int(existing_variant)
		if not present_ids.has(existing_id):
			avatars[existing_id].queue_free()
			avatars.erase(existing_id)
	if is_instance_valid(roster_label):
		roster_label.text = "اللاعبون: %d/%d" % [present_ids.size(), MAX_PLAYERS]

func _sync_world() -> void:
	for id_variant in players.keys():
		var id := int(id_variant)
		if not avatars.has(id):
			avatars[id] = _create_avatar(id, id == 1)
		avatars[id].position = players[id].position
		avatars[id].visible = players[id].alive

func _create_avatar(id: int, local: bool) -> Node3D:
	var avatar := Node3D.new()
	avatar.name = "Crew_%d" % id
	var capsule := MeshInstance3D.new()
	var shape := CapsuleMesh.new()
	shape.radius = 0.48
	shape.height = 1.55
	capsule.mesh = shape
	capsule.position.y = 0.8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#4dd0e1") if local else Color("#e4edf5")
	mat.metallic = 0.18
	capsule.material_override = mat
	avatar.add_child(capsule)
	var beacon := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.15
	sphere.height = 0.3
	beacon.mesh = sphere
	beacon.position.y = 1.75
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = Color("#f8d477")
	beacon.material_override = beacon_mat
	avatar.add_child(beacon)
	player_root.add_child(avatar)
	return avatar

func _broadcast_status(message: String) -> void:
	_set_status(message)
	_rpc_status.rpc(message)

@rpc("authority", "call_remote", "reliable")
func _rpc_status(message: String) -> void:
	_set_status(message)

func _set_status(message: String) -> void:
	if is_instance_valid(status_label):
		status_label.text = message

func _refresh_roster() -> void:
	if not is_instance_valid(roster_label):
		return
	roster_label.text = "اللاعبون: %d/%d" % [players.size(), MAX_PLAYERS]

func _update_hud() -> void:
	if is_instance_valid(roster_label) and is_host:
		_refresh_roster()
	if is_instance_valid(signal_label):
		signal_label.text = signal_message if signal_remaining > 0.0 else "إشارات النشاط: هادئة"
	if is_instance_valid(action_button):
		action_button.text = "بلاغ / طوارئ  •  %dث" % ceili(emergency_cooldown) if emergency_cooldown > 0.0 else "بلاغ / طوارئ"
	if is_instance_valid(round_clock_label):
		if meeting_active:
			round_clock_label.text = "الاجتماع: %d ثانية" % ceili(meeting_timer)
		elif round_running:
			round_clock_label.text = "الوقت المتبقي: %d ثانية" % maxi(0, int(round_duration - round_elapsed))
		else:
			round_clock_label.text = "الوقت: —"

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_W, KEY_UP: move_input.y = -1.0
			KEY_S, KEY_DOWN: move_input.y = 1.0
			KEY_A, KEY_LEFT: move_input.x = -1.0
			KEY_D, KEY_RIGHT: move_input.x = 1.0
	if event is InputEventKey and not event.pressed:
		match event.keycode:
			KEY_W, KEY_UP, KEY_S, KEY_DOWN: move_input.y = 0.0
			KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT: move_input.x = 0.0
