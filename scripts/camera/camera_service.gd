extends Node

signal frame_updated(texture: ImageTexture, frame_size: Vector2i)
signal markers_detected(detections: Array[Dictionary])
signal camera_state_changed(state: String, diagnostic: String)
signal permission_status_changed(granted: bool, message: String)

enum CameraState {
	STOPPED,
	REQUESTING_PERMISSION,
	RUNNING_HARDWARE,
	RUNNING_SIMULATION,
	PERMISSION_DENIED,
	HARDWARE_UNAVAILABLE,
	ERROR,
}

var current_state: CameraState = CameraState.STOPPED
var diagnostic_message: String = "Câmera em espera."
var active_camera_id: String = ""
var frame_size: Vector2i = Vector2i(1280, 720)
var camera_texture: ImageTexture = null
var is_simulation_source: bool = false
var vision_hz_measured: float = 0.0
# Dynamic natural lighting estimate sampled lightly (~5 Hz) from live camera feed for Bodycam PBR shading
var ambient_color_estimate: Color = Color(0.85, 0.88, 0.92, 1.0)
var ambient_luma_estimate: float = 0.72
var _light_sample_accum: float = 0.0

# Shared transform mapping frame UV (0..1) -> viewport screen rect so camera view & AR overlay align identically
var display_rect: Rect2 = Rect2(0, 0, 1280, 720)
var display_uv_offset: Vector2 = Vector2.ZERO
var display_uv_scale: Vector2 = Vector2.ONE

var _native_camera: Node = null
var _active_consumers: int = 0
var _should_resume_after_pause: bool = false
var _last_frame_image: Image = null
var _sim_frame_provider: Callable = Callable()

# Async worker thread for AprilTag scanning (processes ONLY latest frame, never queues stale frames)
var _vision_enabled: bool = false
var _vision_target_hz: float = 15.0
var _vision_downscale_w: int = 240
var _vision_accum: float = 0.0
var _vision_mutex := Mutex.new()
var _vision_thread: Thread = null
var _vision_busy: bool = false
var _vision_scan_count: int = 0
var _vision_hz_timer: float = 0.0
var _pending_detections: Array[Dictionary] = []
var _has_pending_detections: bool = false

func _ready() -> void:
	_try_init_native_camera()
	if StorageService:
		StorageService.settings_changed.connect(_on_settings_changed)
		_on_settings_changed(StorageService.settings)

func _exit_tree() -> void:
	stop_camera_force()
	if _vision_thread != null and _vision_thread.is_started():
		_vision_thread.wait_to_finish()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if current_state == CameraState.RUNNING_HARDWARE:
			_should_resume_after_pause = true
			_stop_native_stream()
			_set_state(CameraState.STOPPED, "Câmera pausada em segundo plano.")
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		if _should_resume_after_pause and _active_consumers > 0:
			_should_resume_after_pause = false
			_start_native_or_diagnose()

func _try_init_native_camera() -> void:
	if not OS.has_feature("android") and not OS.has_feature("ios"):
		return
	var script_path := "res://addons/NativeCameraPlugin/NativeCamera.gd"
	if not ResourceLoader.exists(script_path):
		return
	var cam_script := load(script_path)
	if cam_script == null:
		return
	_native_camera = cam_script.new()
	_native_camera.name = "NativeCameraNode"
	add_child(_native_camera)
	if _native_camera.has_signal("camera_permission_granted"):
		_native_camera.connect("camera_permission_granted", _on_native_permission_granted)
	if _native_camera.has_signal("camera_permission_denied"):
		_native_camera.connect("camera_permission_denied", _on_native_permission_denied)
	if _native_camera.has_signal("frame_available"):
		_native_camera.connect("frame_available", _on_native_frame_available)

func _on_settings_changed(s: Dictionary) -> void:
	var gp := BlasterCatalog.get_graphics_profile(str(s.get("graphics_profile", "high")))
	_vision_target_hz = gp.vision_analysis_hz
	_vision_downscale_w = gp.vision_downscale_width
	if bool(s.get("battery_saver", false)):
		_vision_target_hz = minf(_vision_target_hz, 10.0)
		_vision_downscale_w = mini(_vision_downscale_w, 192)

func acquire_camera(enable_vision: bool = true) -> void:
	_active_consumers += 1
	_vision_enabled = enable_vision
	if _active_consumers > 1 and (current_state == CameraState.RUNNING_HARDWARE or current_state == CameraState.RUNNING_SIMULATION):
		return
	if is_simulation_source and _sim_frame_provider.is_valid():
		_set_state(CameraState.RUNNING_SIMULATION, "Fonte de simulação explícita ativa (teste/treino).")
		return
	_start_native_or_diagnose()

func release_camera() -> void:
	_active_consumers = maxi(0, _active_consumers - 1)
	if _active_consumers == 0:
		stop_camera_force()

func stop_camera_force() -> void:
	_active_consumers = 0
	_vision_enabled = false
	_should_resume_after_pause = false
	_stop_native_stream()
	_set_state(CameraState.STOPPED, "Câmera liberada.")

func set_vision_enabled(enabled: bool) -> void:
	_vision_enabled = enabled

func set_simulation_frame_provider(provider: Callable) -> void:
	_sim_frame_provider = provider
	is_simulation_source = provider.is_valid()
	if is_simulation_source and _active_consumers > 0:
		_stop_native_stream()
		_set_state(CameraState.RUNNING_SIMULATION, "Modo de simulação explícito ativo para testes.")

func clear_simulation_frame_provider() -> void:
	_sim_frame_provider = Callable()
	is_simulation_source = false
	if _active_consumers > 0:
		_start_native_or_diagnose()

func _start_native_or_diagnose() -> void:
	if _native_camera == null:
		if OS.has_feature("android"):
			_set_state(CameraState.HARDWARE_UNAVAILABLE, "Plugin NativeCamera indisponível neste build. Verifique exportação Android.")
		else:
			_set_state(CameraState.HARDWARE_UNAVAILABLE, "Câmera nativa Android indisponível em desktop. Use um celular Android ou o modo Treino/Simulação.")
		return
	if _native_camera.has_method("has_camera_permission") and bool(_native_camera.call("has_camera_permission")):
		_start_rear_camera_stream()
	else:
		_set_state(CameraState.REQUESTING_PERMISSION, "Solicitando permissão da câmera traseira para leitura dos cartões AprilTag.")
		if _native_camera.has_method("request_camera_permission"):
			_native_camera.call("request_camera_permission")
		else:
			_set_state(CameraState.ERROR, "Método de permissão indisponível no plugin da câmera.")

func request_permission_again() -> void:
	if _native_camera != null and _native_camera.has_method("request_camera_permission"):
		_set_state(CameraState.REQUESTING_PERMISSION, "Solicitando permissão da câmera traseira...")
		_native_camera.call("request_camera_permission")

func _on_native_permission_granted() -> void:
	permission_status_changed.emit(true, "Permissão da câmera concedida.")
	if _active_consumers > 0:
		_start_rear_camera_stream()

func _on_native_permission_denied() -> void:
	permission_status_changed.emit(false, "Permissão da câmera recusada. Ative em Configurações > Apps > NEXUS AR > Permissões.")
	_set_state(CameraState.PERMISSION_DENIED, "Permissão da câmera negada. Sem câmera não é possível ler cartões na partida real.")

func _start_rear_camera_stream() -> void:
	if _native_camera == null:
		return
	var cameras: Array = _native_camera.call("get_all_cameras") if _native_camera.has_method("get_all_cameras") else []
	if cameras.is_empty():
		_set_state(CameraState.HARDWARE_UNAVAILABLE, "Nenhuma câmera traseira detectada neste dispositivo.")
		return
	var chosen = null
	for c in cameras:
		if c != null and c.has_method("is_front_facing") and not bool(c.call("is_front_facing")):
			chosen = c
			break
	if chosen == null:
		chosen = cameras[0]
	active_camera_id = str(chosen.call("get_camera_id"))
	var gp := BlasterCatalog.get_graphics_profile(str(StorageService.settings.get("graphics_profile", "high")) if StorageService else "high")
	var req := FeedRequest.new()
	req.set_camera_id(active_camera_id)
	req.set_width(gp.camera_width)
	req.set_height(gp.camera_height)
	req.set_frames_to_skip(gp.camera_frames_to_skip)
	req.set_auto_upright(true)
	req.set_grayscale(false)
	req.set_mirror_horizontal(false)
	req.set_mirror_vertical(false)
	_native_camera.call("start", req)
	is_simulation_source = false
	_set_state(CameraState.RUNNING_HARDWARE, "Câmera traseira ativa (%dx%d, auto-upright)." % [gp.camera_width, gp.camera_height])

func _stop_native_stream() -> void:
	if _native_camera != null and _native_camera.has_method("stop"):
		_native_camera.call("stop")

func _on_native_frame_available(frame: Variant) -> void:
	if frame == null or not frame.has_method("get_image"):
		return
	var img: Image = frame.call("get_image")
	if img == null or img.is_empty():
		return
	_ingest_frame_image(img)

func inject_frame_for_test(img: Image) -> void:
	if img == null or img.is_empty():
		return
	is_simulation_source = true
	if current_state != CameraState.RUNNING_SIMULATION:
		_set_state(CameraState.RUNNING_SIMULATION, "Quadro injetado por teste/simulação.")
	_ingest_frame_image(img)

func _ingest_frame_image(img: Image) -> void:
	_last_frame_image = img
	frame_size = Vector2i(img.get_width(), img.get_height())
	if camera_texture == null or camera_texture.get_width() != frame_size.x or camera_texture.get_height() != frame_size.y:
		camera_texture = ImageTexture.create_from_image(img)
	else:
		camera_texture.update(img)
	frame_updated.emit(camera_texture, frame_size)

func _process(delta: float) -> void:
	# Poll simulation provider if active
	if is_simulation_source and _sim_frame_provider.is_valid() and _active_consumers > 0:
		var sim_img: Variant = _sim_frame_provider.call(delta)
		if sim_img is Image and not (sim_img as Image).is_empty():
			_ingest_frame_image(sim_img as Image)

	# Deliver completed async vision detections on main thread
	_vision_mutex.lock()
	var ready := _has_pending_detections
	var out_det: Array[Dictionary] = []
	if ready:
		out_det = _pending_detections.duplicate(true)
		_has_pending_detections = false
	_vision_mutex.unlock()
	if ready:
		_vision_scan_count += 1
		markers_detected.emit(out_det)

	_vision_hz_timer += delta
	if _vision_hz_timer >= 1.0:
		vision_hz_measured = float(_vision_scan_count) / _vision_hz_timer
		_vision_scan_count = 0
		_vision_hz_timer = 0.0

	# Schedule next async scan at decoupled vision Hz (only latest frame!)
	if _last_frame_image != null:
		_light_sample_accum += delta
		if _light_sample_accum >= 0.20:
			_light_sample_accum = 0.0
			_sample_ambient_lighting(_last_frame_image)

	if _vision_enabled and _last_frame_image != null:
		_vision_accum += delta
		var interval := 1.0 / maxf(4.0, _vision_target_hz)
		if _vision_accum >= interval and not _vision_busy:
			_vision_accum = 0.0
			_launch_vision_job(_last_frame_image.duplicate())

func _sample_ambient_lighting(img: Image) -> void:
	if img == null or img.is_empty():
		return
	var w := img.get_width()
	var h := img.get_height()
	if w < 16 or h < 16:
		return
	var r_sum := 0.0
	var g_sum := 0.0
	var b_sum := 0.0
	var cnt := 0
	# Fast 6x4 sparse grid sample (<0.05 ms on mobile!)
	for gy in range(4):
		var py := int((float(gy) + 0.5) * float(h) / 4.0)
		for gx in range(6):
			var px := int((float(gx) + 0.5) * float(w) / 6.0)
			var c := img.get_pixel(px, py)
			r_sum += c.r
			g_sum += c.g
			b_sum += c.b
			cnt += 1
	if cnt > 0:
		var avg := Color(r_sum / cnt, g_sum / cnt, b_sum / cnt, 1.0)
		ambient_color_estimate = ambient_color_estimate.lerp(avg, 0.35)
		ambient_luma_estimate = lerpf(ambient_luma_estimate, clampf(avg.get_luminance(), 0.12, 1.25), 0.35)

func _launch_vision_job(img_copy: Image) -> void:
	if _vision_thread != null and _vision_thread.is_started():
		_vision_thread.wait_to_finish()
	_vision_busy = true
	_vision_thread = Thread.new()
	var down_w := _vision_downscale_w
	_vision_thread.start(func():
		var found := AprilTag36h11.detect_in_image(img_copy, down_w)
		_vision_mutex.lock()
		_pending_detections = found
		_has_pending_detections = true
		_vision_mutex.unlock()
		_vision_busy = false
	)

## Computes aspect-preserving full-bleed (cover) transform for any screen aspect ratio (16:9, 18:9, 19.5:9, 20:9, tablets).
## Both the Camera TextureRect AND AR marker overlay call map_frame_norm_to_screen() using the exact same transform!
func compute_cover_transform(viewport_size: Vector2) -> void:
	var fw := maxf(1.0, float(frame_size.x))
	var fh := maxf(1.0, float(frame_size.y))
	var frame_aspect := fw / fh
	var view_aspect := viewport_size.x / maxf(1.0, viewport_size.y)
	if view_aspect > frame_aspect:
		# Screen is wider (e.g. 20:9 phone vs 16:9 camera): scale to width, crop top/bottom equally
		var drawn_h := viewport_size.x / frame_aspect
		var y_off := (viewport_size.y - drawn_h) * 0.5
		display_rect = Rect2(0.0, y_off, viewport_size.x, drawn_h)
	else:
		# Screen is taller (e.g. 4:3 tablet vs 16:9 camera): scale to height, crop left/right equally
		var drawn_w := viewport_size.y * frame_aspect
		var x_off := (viewport_size.x - drawn_w) * 0.5
		display_rect = Rect2(x_off, 0.0, drawn_w, viewport_size.y)

func map_frame_norm_to_screen(frame_norm: Vector2) -> Vector2:
	return Vector2(
		display_rect.position.x + frame_norm.x * display_rect.size.x,
		display_rect.position.y + frame_norm.y * display_rect.size.y
	)

func map_screen_to_frame_norm(screen_pos: Vector2) -> Vector2:
	return Vector2(
		(screen_pos.x - display_rect.position.x) / maxf(1.0, display_rect.size.x),
		(screen_pos.y - display_rect.position.y) / maxf(1.0, display_rect.size.y)
	)

func get_state_label() -> String:
	match current_state:
		CameraState.STOPPED: return "Parada"
		CameraState.REQUESTING_PERMISSION: return "Solicitando permissão"
		CameraState.RUNNING_HARDWARE: return "Câmera traseira ao vivo"
		CameraState.RUNNING_SIMULATION: return "Simulação (teste/treino)"
		CameraState.PERMISSION_DENIED: return "Permissão negada"
		CameraState.HARDWARE_UNAVAILABLE: return "Hardware indisponível"
		CameraState.ERROR: return "Erro de câmera"
	return "Desconhecido"

func _set_state(new_state: CameraState, msg: String) -> void:
	current_state = new_state
	diagnostic_message = msg
	camera_state_changed.emit(get_state_label(), msg)
