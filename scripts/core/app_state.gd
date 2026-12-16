extends Node

signal screen_changed(screen_id: String)
signal safe_area_changed(margins: Vector4) # left, top, right, bottom
signal perf_stats_updated(stats: Dictionary)

const APP_VERSION: String = "1.0.0"
const PROTOCOL_VERSION: int = 1

const SCENES: Dictionary = {
	"splash": "res://scenes/splash/splash_scene.tscn",
	"profile": "res://scenes/profile/profile_scene.tscn",
	"menu": "res://scenes/menu/menu_scene.tscn",
	"create_room": "res://scenes/lobby/create_room_scene.tscn",
	"find_room": "res://scenes/lobby/find_room_scene.tscn",
	"lobby": "res://scenes/lobby/lobby_scene.tscn",
	"arsenal": "res://scenes/arsenal/arsenal_scene.tscn",
	"match": "res://scenes/match/match_scene.tscn",
	"training": "res://scenes/training/training_scene.tscn",
	"results": "res://scenes/results/results_scene.tscn",
	"history": "res://scenes/history/history_scene.tscn",
	"settings": "res://scenes/settings/settings_scene.tscn",
	"cards": "res://scenes/cards/cards_scene.tscn",
}

var current_screen: String = "splash"
var previous_screen: String = "menu"
var nav_stack: Array[String] = []
var active_transition_context: Dictionary = {}
var last_match_summary: Dictionary = {}
var current_safe_margins: Vector4 = Vector4.ZERO

var _android_bridge: Object = null
var _perf_timer: float = 0.0
var _back_handler: Callable = Callable()

func _ready() -> void:
	if Engine.has_singleton("NexusAndroidBridge"):
		_android_bridge = Engine.get_singleton("NexusAndroidBridge")
	if StorageService:
		StorageService.settings_changed.connect(apply_runtime_settings)
		apply_runtime_settings(StorageService.settings)
	_update_safe_area()
	get_viewport().size_changed.connect(_update_safe_area)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		handle_back_request()

func register_back_handler(cb: Callable) -> void:
	_back_handler = cb

func clear_back_handler() -> void:
	_back_handler = Callable()

func handle_back_request() -> void:
	if _back_handler.is_valid():
		_back_handler.call()
		return
	if current_screen in ["menu", "splash"]:
		return
	if not nav_stack.is_empty():
		var prev := str(nav_stack.pop_back())
		go_to(prev, {}, false)
	else:
		go_to("menu", {}, false)

func go_to(screen_id: String, context: Dictionary = {}, push_history: bool = true) -> void:
	if not SCENES.has(screen_id):
		push_warning("AppState: tela desconhecida '%s'" % screen_id)
		return
	if push_history and current_screen != screen_id and current_screen != "splash":
		nav_stack.append(current_screen)
		if nav_stack.size() > 16:
			nav_stack.pop_front()
	previous_screen = current_screen
	current_screen = screen_id
	active_transition_context = context.duplicate(true)
	clear_back_handler()
	var path: String = SCENES[screen_id]
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("AppState: falha ao carregar cena '%s' (%d)" % [path, err])
		return
	screen_changed.emit(screen_id)

func apply_runtime_settings(s: Dictionary) -> void:
	var gp := BlasterCatalog.get_graphics_profile(str(s.get("graphics_profile", "high")))
	var fps_cap := int(s.get("fps_limit", gp.target_fps))
	if bool(s.get("battery_saver", false)):
		fps_cap = mini(fps_cap, 30)
	Engine.max_fps = clampi(fps_cap, 30, 120)
	var scale := clampf(float(s.get("resolution_scale", gp.render_scale)), 0.6, 1.0)
	if bool(s.get("battery_saver", false)):
		scale = minf(scale, 0.75)
	if get_viewport() != null:
		get_viewport().scaling_3d_scale = scale
		match gp.msaa_level:
			0: get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			1: get_viewport().msaa_3d = Viewport.MSAA_2X
			_: get_viewport().msaa_3d = Viewport.MSAA_4X

func _update_safe_area() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var win_size := Vector2(DisplayServer.window_get_size())
	if win_size.x <= 0 or win_size.y <= 0:
		return
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var vp_size := vp.get_visible_rect().size
	var sx := vp_size.x / win_size.x
	var sy := vp_size.y / win_size.y
	var left := maxf(0.0, safe.position.x * sx)
	var top := maxf(0.0, safe.position.y * sy)
	var right := maxf(0.0, (win_size.x - (safe.position.x + safe.size.x)) * sx)
	var bottom := maxf(0.0, (win_size.y - (safe.position.y + safe.size.y)) * sy)
	current_safe_margins = Vector4(left, top, right, bottom)
	safe_area_changed.emit(current_safe_margins)

func get_android_bridge() -> Object:
	return _android_bridge

func get_local_wifi_info() -> Dictionary:
	if _android_bridge != null and _android_bridge.has_method("getWifiInfo"):
		var raw: Variant = _android_bridge.call("getWifiInfo")
		if raw is Dictionary:
			return raw
	# Cross-platform LAN IPv4 inspection via Godot IP singleton
	var best_ip := ""
	for addr in IP.get_local_addresses():
		if addr.find(":") != -1:
			continue
		if addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		if addr.begins_with("192.168.") or addr.begins_with("10.") or addr.begins_with("172."):
			best_ip = addr
			break
		if best_ip.is_empty():
			best_ip = addr
	return {
		"connected": not best_ip.is_empty(),
		"ip": best_ip,
		"label": "REDE LOCAL (Wi-Fi)" if not best_ip.is_empty() else "SEM REDE LOCAL",
	}

func acquire_multicast_lock(acquire: bool) -> void:
	if _android_bridge != null and _android_bridge.has_method("setMulticastLock"):
		_android_bridge.call("setMulticastLock", acquire)

func get_orientation_sensors() -> Dictionary:
	if _android_bridge != null and _android_bridge.has_method("getOrientationSensors"):
		var raw: Variant = _android_bridge.call("getOrientationSensors")
		if raw is Dictionary and bool(raw.get("active", false)):
			return raw
	# Cross-platform fallback via Godot Input gyroscope & gravity (now enabled in project.godot!)
	var g := Input.get_gyroscope()
	var grav := Input.get_gravity()
	return {
		"active": false,
		"yaw": 0.0,
		"pitch": 0.0,
		"roll": 0.0,
		"gyro_x": g.x,
		"gyro_y": g.y,
		"gyro_z": g.z,
		"gravity": grav,
	}

func get_device_telemetry() -> Dictionary:
	var fps := Engine.get_frames_per_second()
	var frame_ms := 1000.0 / maxf(1.0, float(fps))
	var mem_mb := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	var out := {
		"fps": fps,
		"frame_ms": snappedf(frame_ms, 0.1),
		"memory_mb": snappedf(mem_mb, 1.0),
		"vision_hz": snappedf(CameraService.vision_hz_measured if CameraService else 0.0, 0.1),
		"latency_ms": NetworkService.local_rtt_ms if NetworkService else 0,
		"thermal_status": "Indisponível no desktop",
		"battery_pct": -1,
	}
	if _android_bridge != null and _android_bridge.has_method("getDeviceTelemetry"):
		var native: Variant = _android_bridge.call("getDeviceTelemetry")
		if native is Dictionary:
			out["thermal_status"] = str(native.get("thermal_status", out["thermal_status"]))
			out["battery_pct"] = int(native.get("battery_pct", -1))
	return out

func _process(delta: float) -> void:
	_perf_timer += delta
	if _perf_timer >= 0.5:
		_perf_timer = 0.0
		perf_stats_updated.emit(get_device_telemetry())
