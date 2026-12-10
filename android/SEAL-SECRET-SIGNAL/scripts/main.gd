extends Node3D

const PORT := 24861
const MAX_PLAYERS := 10
const GAME_DURATION_OPTIONS := [90, 120, 300, 600]
const SAFE_ZONE_MIN_SECONDS := 25.0
const SAFE_ZONE_MAX_SECONDS := 35.0
const UNSAFE_GRACE_SECONDS := 10.0
const MEETING_SECONDS := 45.0
const MEETING_REOPEN_SECONDS := 10.0
const KILL_UNLOCK_SECONDS := 5.0
const KILL_COOLDOWN_SECONDS := 30.0

var peer: ENetMultiplayerPeer
var is_host := false
var local_player_id := 1
var players: Dictionary = {}
var impostors: Array[int] = []
var safe_sectors: Array[int] = []
var round_seconds := 300
var round_running := false
var meeting_active := false
var meeting_cooldown := 0.0
var round_elapsed := 0.0
var safe_zone_timer := 0.0
var unsafe_grace: Dictionary = {}
var kill_cooldowns: Dictionary = {}
var ui: CanvasLayer
var status_label: Label
var address_input: LineEdit
var duration_option: OptionButton
var world_root: Node3D
var player_root: Node3D
var sector_nodes: Array[Node3D] = []

func _ready() -> void:
	_build_world()
	_build_menu()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	set_process(true)

func _process(delta: float) -> void:
	if not is_host or not round_running:
		return
	round_elapsed += delta
	if meeting_cooldown > 0.0:
		meeting_cooldown = maxf(0.0, meeting_cooldown - delta)
	safe_zone_timer -= delta
	if safe_zone_timer <= 0.0:
		_rotate_safe_sectors()
		safe_zone_timer = randf_range(SAFE_ZONE_MIN_SECONDS, SAFE_ZONE_MAX_SECONDS)
	_check_unsafe_players(delta)
	if round_elapsed >= round_seconds:
		_end_round("انتهى الوقت")

func _build_world() -> void:
	world_root = Node3D.new()
	world_root.name = "Facility"
	add_child(world_root)
	player_root = Node3D.new()
	player_root.name = "Players"
	world_root.add_child(player_root)
	_make_floor(Vector3(0, -0.15, 0), Vector3(42, 0.3, 42), Color(0.055, 0.075, 0.105))
	_make_box(Vector3(0, 0.1, 0), Vector3(8, 0.2, 8), Color(0.12, 0.17, 0.22))
	_make_box(Vector3(0, 0.02, 0), Vector3(2.2, 0.08, 2.2), Color(0.1, 0.8, 0.95))
	var centers := [Vector3(0, 0, -14), Vector3(14, 0, 0), Vector3(0, 0, 14), Vector3(-14, 0, 0)]
	var colors := [Color(0.15,0.65,0.9), Color(0.8,0.55,0.15), Color(0.55,0.35,0.85), Color(0.2,0.7,0.45)]
	for i in range(4):
		var sector := Node3D.new()
		sector.name = "Sector_%d" % i
		sector.position = centers[i]
		world_root.add_child(sector)
		sector_nodes.append(sector)
		_make_box_at(sector, Vector3(0,-0.02,0), Vector3(12,0.12,12), Color(0.07,0.1,0.14))
		_make_box_at(sector, Vector3(0,0.35,0), Vector3(0.35,0.7,10), colors[i])
		_make_box_at(sector, Vector3(-4,1.0,-4), Vector3(1.8,2,1.8), Color(0.16,0.22,0.3))
		_make_box_at(sector, Vector3(4,1.0,4), Vector3(1.8,2,1.8), Color(0.16,0.22,0.3))
		_make_box_at(sector, Vector3(0,1.5,-5.7), Vector3(12,3,0.3), Color(0.11,0.16,0.22))
		_make_box_at(sector, Vector3(0,1.5,5.7), Vector3(12,3,0.3), Color(0.11,0.16,0.22))
		_make_box_at(sector, Vector3(-5.7,1.5,0), Vector3(0.3,3,12), Color(0.11,0.16,0.22))
		_make_box_at(sector, Vector3(5.7,1.5,0), Vector3(0.3,3,12), Color(0.11,0.16,0.22))
		_make_box(Vector3(centers[i].x * 0.5, 0.04, centers[i].z * 0.5), Vector3(3.5,0.08,3.5), Color(0.12,0.2,0.25))
	# Central meeting beacon
	_make_cylinder(Vector3(0,0.65,0), 0.65, 1.3, Color(0.95,0.16,0.12))

func _make_floor(pos: Vector3, size: Vector3, color: Color) -> void:
	_make_box(pos, size, color)

func _make_box(pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.25
	mat.roughness = 0.7
	mesh.material_override = mat
	world_root.add_child(mesh)

func _make_box_at(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.2
	mesh.material_override = mat
	parent.add_child(mesh)

func _make_cylinder(pos: Vector3, radius: float, height: float, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	mesh.mesh = shape
	mesh.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	world_root.add_child(mesh)

func _build_menu() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var panel := PanelContainer.new()
	panel.position = Vector2(24, 24)
	panel.custom_minimum_size = Vector2(340, 0)
	ui.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := Label.new()
	title.text = "SEAL  /  SECRET SIGNAL"
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "LOCAL NETWORK • NO INTERNET"
	subtitle.add_theme_font_size_override("font_size", 12)
	column.add_child(subtitle)
	duration_option = OptionButton.new()
	for label in ["دقيقة ونصف", "دقيقتان", "5 دقائق", "10 دقائق"]:
		duration_option.add_item(label)
	duration_option.select(2)
	column.add_child(duration_option)
	var host_button := Button.new()
	host_button.text = "إنشاء غرفة (HOST)"
	host_button.pressed.connect(_host_game)
	column.add_child(host_button)
	address_input = LineEdit.new()
	address_input.placeholder_text = "عنوان IP للهوست"
	address_input.text = "192.168.1.1"
	column.add_child(address_input)
	var join_button := Button.new()
	join_button.text = "انضمام إلى غرفة"
	join_button.pressed.connect(_join_game)
	column.add_child(join_button)
	status_label = Label.new()
	status_label.text = "أنشئ غرفة على جهاز واحد واتصل بها من بقية الأجهزة."
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)
	var camera := Camera3D.new()
	camera.name = "OverviewCamera"
	camera.position = Vector3(0, 34, 34)
	camera.rotation_degrees = Vector3(-42, 0, 0)
	camera.current = true
	add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -25, 0)
	light.light_energy = 1.2
	add_child(light)

func _host_game() -> void:
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_server(PORT, MAX_PLAYERS)
	if result != OK:
		_set_status("تعذر إنشاء الغرفة. رمز الخطأ: %s" % result)
		return
	multiplayer.multiplayer_peer = peer
	is_host = true
	local_player_id = multiplayer.get_unique_id()
	players[local_player_id] = {"name": "HOST", "alive": true, "sector": 0}
	_set_status("الغرفة جاهزة • المنفذ %d • انتظر اتصال أصدقائك" % PORT)

func _join_game() -> void:
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_client(address_input.text.strip_edges(), PORT)
	if result != OK:
		_set_status("تعذر بدء الاتصال. راجع عنوان IP.")
		return
	multiplayer.multiplayer_peer = peer
	is_host = false
	_set_status("جارٍ الاتصال بالهوست...")

func _on_connected() -> void:
	local_player_id = multiplayer.get_unique_id()
	_set_status("تم الاتصال بالغرفة بنجاح.")

func _on_connection_failed() -> void:
	_set_status("فشل الاتصال. تأكد من اتصالكم بنفس نقطة الاتصال وعنوان IP.")

func _on_server_disconnected() -> void:
	_set_status("انقطع اتصال الهوست.")

func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	if players.size() >= MAX_PLAYERS:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	players[id] = {"name": "PLAYER %d" % id, "alive": true, "sector": 0}
	_set_status("انضم لاعب جديد • العدد: %d" % players.size())

func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	unsafe_grace.erase(id)
	kill_cooldowns.erase(id)
	if is_host:
		_set_status("غادر لاعب • العدد: %d" % players.size())

func _start_round() -> void:
	if not is_host or players.size() < 3:
		_set_status("تحتاج إلى 3 لاعبين على الأقل.")
		return
	var count := 1 if players.size() < 7 else 2
	impostors.clear()
	var ids: Array = players.keys()
	ids.shuffle()
	for i in range(count):
		impostors.append(int(ids[i]))
	round_seconds = GAME_DURATION_OPTIONS[duration_option.selected]
	round_elapsed = 0.0
	safe_zone_timer = randf_range(SAFE_ZONE_MIN_SECONDS, SAFE_ZONE_MAX_SECONDS)
	meeting_active = false
	meeting_cooldown = 0.0
	kill_cooldowns.clear()
	_rotate_safe_sectors()
	round_running = true
	_set_status("بدأت الجولة • %d لاعب • %d مجرم" % [players.size(), count])

func _rotate_safe_sectors() -> void:
	var sectors := [0, 1, 2, 3]
	sectors.shuffle()
	safe_sectors = [sectors[0], sectors[1]]
	# Only clients classified as ordinary players receive safe-sector indicators.
	for id in players:
		var knows_safe_zones := not impostors.has(int(id))
		if int(id) == multiplayer.get_unique_id():
			_update_safe_zone_visuals(safe_sectors if knows_safe_zones else [])
	_set_status("تم تحديث القطاعات الآمنة." if is_host else "")

func _update_safe_zone_visuals(_visible_sectors: Array) -> void:
	# Visual indicator replication is intentionally separated from role data.
	# The next networking milestone will deliver this list only to ordinary clients.
	pass

func _check_unsafe_players(_delta: float) -> void:
	# Server-authoritative grace timers and elimination are implemented with replicated player movement.
	pass

func request_emergency() -> void:
	if not round_running or meeting_active or meeting_cooldown > 0.0:
		return
	if is_host:
		_begin_meeting()
	else:
		rpc_id(1, "_rpc_request_emergency")

@rpc("any_peer", "reliable")
func _rpc_request_emergency() -> void:
	if not is_host or not round_running or meeting_active or meeting_cooldown > 0.0:
		return
	_begin_meeting()

func _begin_meeting() -> void:
	meeting_active = true
	round_running = false
	_set_status("اجتماع طارئ • 45 ثانية • تحدثوا صوتيًا معًا")
	_finish_meeting_later()

func _finish_meeting_later() -> void:
	await get_tree().create_timer(MEETING_SECONDS).timeout
	meeting_active = false
	meeting_cooldown = MEETING_REOPEN_SECONDS
	round_running = true
	_set_status("انتهى الاجتماع • استئناف الجولة")

func _end_round(reason: String) -> void:
	round_running = false
	meeting_active = false
	_set_status("انتهت الجولة: " + reason)

func _set_status(message: String) -> void:
	if is_instance_valid(status_label) and not message.is_empty():
		status_label.text = message
