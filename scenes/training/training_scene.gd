extends Control

# Offline Training Arena — 100% available without Wi-Fi, 2nd phone, or printed card (Section 14).
# Overlays 3D animated holographic training drones & discs over live camera (or seamless virtual courtyard fallback),
# 3 selectable difficulty levels (Iniciante, Tático, Elite), full reload/swap/damage/elimination/respawn practice,
# and keeps stats strictly separated from multiplayer!

enum Difficulty { BEGINNER = 0, TACTICAL = 1, ELITE = 2 }

var difficulty: Difficulty = Difficulty.TACTICAL
var use_camera_bg: bool = true
var bodycam_mode: bool = true
var local_paused: bool = false

var _bg_courtyard: TextureRect
var _camera_rect: TextureRect
var _world_cam: Camera3D
var _env_3d: Environment
var _sun_3d: DirectionalLight3D
var _fp_mount: Node3D
var _drone_container: Node3D
var _weapon_ctrl: WeaponController
var _bodycam_post_rect: ColorRect
var _bodycam_post_mat: ShaderMaterial
var _hud: MatchHUD
var _diff_bar: HBoxContainer
var _diff_btns: Dictionary = {}
var _bg_toggle_btn: Button
var _bodycam_toggle_btn: Button
var _recenter_btn: Button

var _drones: Array[Dictionary] = []
var _cam_yaw: float = 0.0
var _cam_pitch: float = 0.0
var _cam_roll: float = 0.0
var _punch_rot: Vector3 = Vector3.ZERO
var _punch_fov: float = 0.0
var _step_bob_phase: float = 0.0
var _step_intensity: float = 0.0
var _step_foley_cd: float = 0.0
var _bodycam_dmg_fx: float = 0.0
var _drag_yaw_offset: float = 0.0
var _drag_pitch_offset: float = 0.0
var _sensor_yaw_zero: float = 0.0
var _sensor_pitch_zero: float = 0.0
var _sensor_calibrated: bool = false
var _gyro_yaw_accum: float = 0.0
var _gyro_pitch_accum: float = 0.0
var _aim_dragging: bool = false
var _last_aim_pos: Vector2 = Vector2.ZERO

# Local training combatant state
var _slots: Array[String] = ["pulse", "orbit"]
var _active_slot: int = 0
var _ammo: Array[int] = [24, 15]
var _hp: int = 100
var _max_hp: int = 100
var _alive: bool = true
var _respawn_sec: float = 0.0
var _protection_sec: float = 0.0
var _reloading: bool = false
var _reload_rem: float = 0.0
var _reload_tot: float = 1.4
var _fire_cd: float = 0.0
var _holding_fire: bool = false
var _score: int = 0
var _drones_cleared: int = 0
var _hits: int = 0
var _shots: int = 0
var _elapsed: float = 0.0
var _drone_attack_timer: float = 4.5

func _ready() -> void:
	theme = NexusTheme.build_theme()
	if AudioService:
		AudioService.stop_menu_music()
	if StorageService:
		_slots = [
			str(StorageService.profile.get("primary_blaster", "pulse")),
			str(StorageService.profile.get("secondary_blaster", "orbit")),
		]
	_ammo = [
		BlasterCatalog.get_blaster(_slots[0]).magazine_capacity,
		BlasterCatalog.get_blaster(_slots[1]).magazine_capacity,
	]
	_build_scene()
	_spawn_training_wave()
	if CameraService:
		CameraService.frame_updated.connect(_on_camera_frame)
		CameraService.acquire_camera(false)
	if AudioService:
		AudioService.play_voice("match_start")
	if AppState:
		AppState.register_back_handler(func(): _hud.show_exit_confirmation())

func _exit_tree() -> void:
	if AudioService:
		AudioService.set_combat_muffle(0.0)
	if CameraService:
		if CameraService.frame_updated.is_connected(_on_camera_frame):
			CameraService.frame_updated.disconnect(_on_camera_frame)
		CameraService.release_camera()
	if StorageService and (_shots > 0 or _drones_cleared > 0):
		StorageService.record_training_session(_score, _drones_cleared, _hits, _shots)

func _build_scene() -> void:
	# 1. Stylized sunlit training courtyard fallback (visible whenever no live camera frame is active or user toggles Arena Virtual)
	_bg_courtyard = TextureRect.new()
	_bg_courtyard.texture = load("res://assets/textures/bg_training_arena.png")
	_bg_courtyard.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_courtyard.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_courtyard.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_bg_courtyard)

	# Live rear camera overlay (automatically covers courtyard on Android when active & enabled)
	_camera_rect = TextureRect.new()
	_camera_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_camera_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_camera_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_camera_rect.visible = false
	add_child(_camera_rect)

	# 2. 3D SubViewport containing animated holographic Training Drones + 1st-person Blaster
	var vpc := SubViewportContainer.new()
	vpc.set_anchors_preset(Control.PRESET_FULL_RECT)
	vpc.stretch = true
	vpc.gui_input.connect(_on_aim_area_input)
	add_child(vpc)

	var svp := SubViewport.new()
	svp.transparent_bg = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svp.msaa_3d = Viewport.MSAA_2X
	svp.size = Vector2i(1280, 720)
	vpc.add_child(svp)

	var w3d := Node3D.new()
	svp.add_child(w3d)
	var we := WorldEnvironment.new()
	_env_3d = Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.55, 0.65, 0.78)
	sky_mat.sky_horizon_color = Color(0.84, 0.76, 0.68)
	sky_mat.ground_bottom_color = Color(0.24, 0.25, 0.27)
	sky_mat.ground_horizon_color = Color(0.48, 0.46, 0.44)
	sky.sky_material = sky_mat
	_env_3d.sky = sky
	_env_3d.background_mode = Environment.BG_CLEAR_COLOR
	_env_3d.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env_3d.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env_3d.ambient_light_color = Color(0.52, 0.56, 0.60)
	_env_3d.ambient_light_energy = 1.25
	_env_3d.glow_enabled = true; _env_3d.glow_intensity = 0.7; _env_3d.glow_bloom = 0.25
	we.environment = _env_3d
	w3d.add_child(we)

	_world_cam = Camera3D.new()
	_world_cam.fov = 64.0 if bodycam_mode else 52.0
	w3d.add_child(_world_cam)

	_sun_3d = DirectionalLight3D.new()
	_sun_3d.light_energy = 2.4; _sun_3d.light_color = Color(1.0, 0.86, 0.70); _sun_3d.rotation_degrees = Vector3(-30, 32, 0)
	w3d.add_child(_sun_3d)

	var fill_light := DirectionalLight3D.new()
	fill_light.light_energy = 0.85; fill_light.light_color = Color(0.76, 0.84, 0.94); fill_light.rotation_degrees = Vector3(-22, -135, 0)
	w3d.add_child(fill_light)

	# 1st-person blaster mounted to camera (switches between chest-rig Bodycam framing and arcade NEXUS pose)
	_fp_mount = Node3D.new()
	_fp_mount.position = Vector3(0.18, -0.18, -0.46)
	_fp_mount.rotation_degrees = Vector3(4.0, 12.0, -4.0)
	_world_cam.add_child(_fp_mount)
	_weapon_ctrl = WeaponController.new()
	_fp_mount.add_child(_weapon_ctrl)
	_weapon_ctrl.load_blaster(_slots[0], "", true)
	_weapon_ctrl.play_equip_animation()

	_drone_container = Node3D.new()
	w3d.add_child(_drone_container)

	# 2b. Full-screen Bodycam Post-Processing Lens Pass (barrel distortion, CMOS grain, vignette, aberration, damage blur)
	_bodycam_post_rect = ColorRect.new()
	_bodycam_post_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bodycam_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bodycam_post_mat = ShaderMaterial.new()
	_bodycam_post_mat.shader = load("res://effects/shaders/bodycam_lens.gdshader")
	_bodycam_post_rect.material = _bodycam_post_mat
	add_child(_bodycam_post_rect)

	# 3. Full MatchHUD configured in Training mode
	_hud = MatchHUD.new()
	_hud.is_training = true
	_hud.fire_pressed.connect(_on_fire_pressed)
	_hud.fire_released.connect(func(): _holding_fire = false)
	_hud.reload_pressed.connect(_on_reload_pressed)
	_hud.swap_pressed.connect(_on_swap_pressed)
	_hud.pause_pressed.connect(func(): local_paused = not local_paused)
	_hud.leave_confirmed.connect(func(): AppState.go_to("menu", {}, false))
	add_child(_hud)
	_hud.ar_overlay.is_training = true

	# Training Difficulty + Background selector pill bar at top-left below brand
	_diff_bar = HBoxContainer.new()
	_diff_bar.position = Vector2(20, 72)
	_diff_bar.add_theme_constant_override("separation", 6)
	add_child(_diff_bar)
	for pair in [[Difficulty.BEGINNER, "INICIANTE"], [Difficulty.TACTICAL, "TÁTICO"], [Difficulty.ELITE, "ELITE"]]:
		var dv: int = pair[0]
		var db := Button.new()
		db.text = str(pair[1])
		db.custom_minimum_size = Vector2(96, 32)
		db.pressed.connect(func():
			difficulty = dv as Difficulty
			_refresh_diff_bar()
			_spawn_training_wave()
		)
		_diff_bar.add_child(db)
		_diff_btns[dv] = db

	_bg_toggle_btn = Button.new()
	_bg_toggle_btn.text = "ARENA VIRTUAL"
	_bg_toggle_btn.custom_minimum_size = Vector2(130, 32)
	_bg_toggle_btn.pressed.connect(func():
		use_camera_bg = not use_camera_bg
		_camera_rect.visible = use_camera_bg and _camera_rect.texture != null
		_refresh_diff_bar()
	)
	_diff_bar.add_child(_bg_toggle_btn)

	_bodycam_toggle_btn = Button.new()
	_bodycam_toggle_btn.text = "BODYCAM: ON"
	_bodycam_toggle_btn.custom_minimum_size = Vector2(126, 32)
	_bodycam_toggle_btn.pressed.connect(func():
		bodycam_mode = not bodycam_mode
		if AudioService:
			AudioService.play_sfx("bodycam_radio_beep" if bodycam_mode else "ui_click")
		_apply_visual_style()
	)
	_diff_bar.add_child(_bodycam_toggle_btn)

	_recenter_btn = Button.new()
	_recenter_btn.text = "RECENTRALIZAR"
	_recenter_btn.custom_minimum_size = Vector2(124, 30)
	_recenter_btn.pressed.connect(_recenter_sensors)
	_diff_bar.add_child(_recenter_btn)
	_apply_visual_style()

func _apply_visual_style() -> void:
	_bodycam_post_rect.visible = bodycam_mode
	_hud.set_bodycam_mode(bodycam_mode)
	if _weapon_ctrl:
		_weapon_ctrl.set_bodycam_realism(bodycam_mode)
	if _fp_mount:
		# Chest-mounted wide Bodycam rig framing vs arcade right-corner framing
		_fp_mount.position = Vector3(0.18, -0.18, -0.45) if bodycam_mode else Vector3(0.24, -0.22, -0.54)
		_fp_mount.rotation_degrees = Vector3(2.0, 8.0, -2.0) if bodycam_mode else Vector3(4.0, 12.0, -4.0)
	if _env_3d:
		_env_3d.glow_enabled = not bodycam_mode
	if _world_cam:
		_world_cam.fov = 66.0 if bodycam_mode else 52.0
	if _diff_bar:
		_diff_bar.position = Vector2(18, 16) if bodycam_mode else Vector2(20, 72)
	if not bodycam_mode and AudioService:
		AudioService.set_combat_muffle(0.0)
	for d in _drones:
		if is_instance_valid(d["node"]):
			_apply_drone_style(d["node"] as Node3D, bodycam_mode)
	_refresh_diff_bar()

func _style_minimal_pill(btn: Button, active: bool) -> void:
	var bg := Color(0.88, 0.91, 0.93, 0.86) if active else Color(0.05, 0.06, 0.07, 0.50)
	var border := Color(1.0, 1.0, 1.0, 0.90) if active else Color(0.86, 0.89, 0.91, 0.36)
	var txt := Color(0.06, 0.08, 0.10, 1.0) if active else Color(0.90, 0.92, 0.94, 0.88)
	var sb := NexusTheme.make_panel_style(bg, border, 1, 4)
	sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 4; sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", NexusTheme.make_panel_style(bg.lightened(0.08), Color.WHITE, 1, 4))
	btn.add_theme_stylebox_override("pressed", NexusTheme.make_panel_style(bg.darkened(0.08), Color.WHITE, 1, 4))
	btn.add_theme_color_override("font_color", txt)
	btn.add_theme_color_override("font_hover_color", txt)
	btn.add_theme_color_override("font_pressed_color", txt)
	btn.add_theme_font_override("font", NexusTheme.font_ui_bold())
	btn.add_theme_font_size_override("font_size", 12)

func _apply_drone_style(node: Node, tactical_matte: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for surf in range(mi.mesh.get_surface_count()):
				if not tactical_matte:
					mi.set_surface_override_material(surf, null)
				else:
					var src := mi.mesh.surface_get_material(surf)
					if src is StandardMaterial3D:
						var dup := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
						if dup.emission_enabled:
							# Replace bright arcade cyan drone glow with restrained tactical amber/slate optical beacon
							dup.albedo_color = Color(0.45, 0.38, 0.28, 1.0)
							dup.emission = Color(0.85, 0.42, 0.14, 1.0)
							dup.emission_energy_multiplier = 0.85
						else:
							dup.albedo_color = Color(0.24, 0.26, 0.28, 1.0)
							dup.metallic = 0.35
							dup.roughness = 0.52
						mi.set_surface_override_material(surf, dup)
	for ch in node.get_children():
		_apply_drone_style(ch, tactical_matte)

func _recenter_sensors() -> void:
	_sensor_calibrated = false
	_gyro_yaw_accum = 0.0
	_gyro_pitch_accum = 0.0
	_drag_yaw_offset = 0.0
	_drag_pitch_offset = 0.0
	if AudioService:
		AudioService.play_sfx("ui_click")

func _refresh_diff_bar() -> void:
	if bodycam_mode:
		for dv in _diff_btns.keys():
			_style_minimal_pill(_diff_btns[dv] as Button, int(difficulty) == int(dv))
		_bg_toggle_btn.text = "CÂMERA AR" if (use_camera_bg and _camera_rect.texture != null) else "ARENA VIRTUAL"
		_style_minimal_pill(_bg_toggle_btn, use_camera_bg and _camera_rect.texture != null)
		if _bodycam_toggle_btn:
			_bodycam_toggle_btn.text = "BODYCAM: ON"
			_style_minimal_pill(_bodycam_toggle_btn, true)
		if _recenter_btn:
			_style_minimal_pill(_recenter_btn, false)
	else:
		for dv in _diff_btns.keys():
			NexusTheme.style_pill_toggle(_diff_btns[dv], int(difficulty) == int(dv), NexusTheme.C_TURQUOISE)
			(_diff_btns[dv] as Button).add_theme_font_size_override("font_size", 13)
		NexusTheme.style_pill_toggle(_bg_toggle_btn, use_camera_bg and _camera_rect.texture != null, NexusTheme.C_CYAN)
		_bg_toggle_btn.text = "CÂMERA AR" if (use_camera_bg and _camera_rect.texture != null) else "ARENA VIRTUAL"
		_bg_toggle_btn.add_theme_font_size_override("font_size", 13)
		if _bodycam_toggle_btn:
			NexusTheme.style_pill_toggle(_bodycam_toggle_btn, false, NexusTheme.C_CYAN)
			_bodycam_toggle_btn.text = "ESTILO: CLÁSSICO"
			_bodycam_toggle_btn.add_theme_font_size_override("font_size", 13)
		if _recenter_btn:
			NexusTheme.style_secondary_btn(_recenter_btn, NexusTheme.C_ORANGE)
			_recenter_btn.add_theme_font_size_override("font_size", 13)

func _on_camera_frame(tex: ImageTexture, _fsize: Vector2i) -> void:
	_camera_rect.texture = tex
	_camera_rect.visible = use_camera_bg
	_refresh_diff_bar()

func _spawn_training_wave() -> void:
	for d in _drones:
		if is_instance_valid(d["node"]):
			(d["node"] as Node3D).queue_free()
	_drones.clear()

	var count := 2 if difficulty == Difficulty.BEGINNER else (3 if difficulty == Difficulty.TACTICAL else 4)
	var drone_scene := load("res://assets/models/training_drone.glb") as PackedScene
	for i in range(count):
		var n := drone_scene.instantiate() as Node3D if drone_scene != null else Node3D.new()
		_drone_container.add_child(n)
		if bodycam_mode:
			_apply_drone_style(n, true)
		var base_x := (float(i) - float(count - 1) * 0.5) * 1.45
		var base_z := -4.2 - float(i % 2) * 1.1
		var max_hp := 75 if difficulty == Difficulty.BEGINNER else (100 if difficulty == Difficulty.TACTICAL else 125)
		var sh := 0 if difficulty == Difficulty.BEGINNER else (25 if difficulty == Difficulty.TACTICAL else 50)
		_drones.append({
			"node": n,
			"nickname": "DRONE #%02d" % (i + 1),
			"base_pos": Vector3(base_x, 0.15 + float(i % 2) * 0.25, base_z),
			"phase": float(i) * 1.7,
			"speed": 0.45 if difficulty == Difficulty.BEGINNER else (0.95 if difficulty == Difficulty.TACTICAL else 1.45),
			"amp_x": 0.35 if difficulty == Difficulty.BEGINNER else (0.85 if difficulty == Difficulty.TACTICAL else 1.35),
			"hp": max_hp,
			"max_hp": max_hp,
			"shield": sh,
			"has_bonus": (i == 0),
		})

func _on_aim_area_input(ev: InputEvent) -> void:
	if _hud.hud_editor_active or local_paused or not _alive:
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_aim_dragging = (ev as InputEventMouseButton).pressed
		_last_aim_pos = (ev as InputEventMouseButton).position
	elif ev is InputEventMouseMotion and _aim_dragging:
		var d := (ev as InputEventMouseMotion).position - _last_aim_pos
		_last_aim_pos = (ev as InputEventMouseMotion).position
		_drag_yaw_offset = clampf(_drag_yaw_offset - d.x * 0.0035, -1.2, 1.2)
		_drag_pitch_offset = clampf(_drag_pitch_offset - d.y * 0.0028, -0.55, 0.55)
	elif ev is InputEventScreenDrag:
		var sd := ev as InputEventScreenDrag
		_drag_yaw_offset = clampf(_drag_yaw_offset - sd.relative.x * 0.0035, -1.2, 1.2)
		_drag_pitch_offset = clampf(_drag_pitch_offset - sd.relative.y * 0.0028, -0.55, 0.55)

func _on_fire_pressed() -> void:
	if local_paused or not _alive or _reloading:
		return
	var b := BlasterCatalog.get_blaster(_slots[_active_slot])
	if b.fire_mode == BlasterResource.FireMode.CONTINUOUS:
		_holding_fire = true
	_fire_training_shot()

func _fire_training_shot() -> void:
	if _fire_cd > 0.0 or local_paused or not _alive or _reloading:
		return
	var b := BlasterCatalog.get_blaster(_slots[_active_slot])
	if _ammo[_active_slot] <= 0:
		if AudioService: AudioService.play_sfx("dry_fire")
		_holding_fire = false
		if StorageService and bool(StorageService.settings.get("auto_reload", true)):
			_on_reload_pressed()
		return

	_fire_cd = b.fire_interval_sec
	_ammo[_active_slot] -= 1
	_shots += 1
	_protection_sec = 0.0 # First offensive action ends spawn protection
	_weapon_ctrl.play_fire_animation()
	_hud.ar_overlay.trigger_reticle_pulse(b.reticle_spread_px)
	if bodycam_mode:
		# Organic bodycam recoil camera punch + dynamic FOV kick + cinematic mechanical/reverb audio
		_punch_rot += Vector3(deg_to_rad(randf_range(1.6, 2.8)), deg_to_rad(randf_range(-0.9, 0.9)), deg_to_rad(randf_range(-1.4, 1.4)))
		_punch_fov += 1.6
		if AudioService:
			AudioService.play_sfx("bodycam_fire", randf_range(0.95, 1.05))
			AudioService.vibrate_ms(32)
	elif AudioService:
		AudioService.play_sfx(b.fire_sfx_key)
		AudioService.vibrate_ms(22)

	# Check center screen reticle hit against projected training drones
	var center := size * 0.5
	for i in range(_drones.size() - 1, -1, -1):
		var d: Dictionary = _drones[i]
		var sp: Vector2 = d.get("screen_pos", Vector2(-999, -999))
		var sr: float = float(d.get("screen_radius", 64.0))
		var dist := center.distance_to(sp)
		if dist <= sr * 1.18:
			_hits += 1
			var is_core := dist <= sr * 0.38
			var sh := int(d["shield"])
			var sh_abs := mini(sh, b.virtual_damage)
			var hp_dmg := b.virtual_damage - sh_abs
			d["shield"] = maxi(0, sh - sh_abs)
			d["hp"] = maxi(0, int(d["hp"]) - hp_dmg)
			var zone := "shield" if (sh_abs > 0 and hp_dmg == 0) else ("core" if is_core else "normal")
			var pts := 10 if zone == "shield" else (20 if zone == "core" else 10)
			_score += pts
			var elim := int(d["hp"]) <= 0
			_hud.ar_overlay.trigger_hit_marker(zone, elim)
			if AudioService:
				AudioService.play_sfx("hit_core" if zone == "core" else ("hit_shield" if zone == "shield" else "hit_normal"))
			if not bodycam_mode:
				_hud.ar_overlay.add_popup("+%d%s" % [pts, " NÚCLEO" if zone == "core" else ""], NexusTheme.C_ORANGE_BRIGHT if zone == "core" else NexusTheme.C_TURQUOISE)
			if elim:
				_drones_cleared += 1
				_score += 100
				if not bodycam_mode:
					_hud.ar_overlay.add_popup("DRONE DESTRUÍDO +100", NexusTheme.C_ORANGE, -86.0, true)
				elif AudioService:
					AudioService.play_sfx("bodycam_radio_beep")
				if is_instance_valid(d["node"]):
					(d["node"] as Node3D).queue_free()
				_drones.remove_at(i)
				if _drones.is_empty():
					_spawn_training_wave()
			break

func _on_reload_pressed() -> void:
	if local_paused or not _alive or _reloading:
		return
	var b := BlasterCatalog.get_blaster(_slots[_active_slot])
	if _ammo[_active_slot] >= b.magazine_capacity:
		return
	_holding_fire = false
	_reloading = true
	_reload_tot = b.reload_time_sec
	_reload_rem = b.reload_time_sec
	_weapon_ctrl.play_reload_animation(_reload_tot)
	if AudioService:
		AudioService.play_sfx("bodycam_reload_eject" if bodycam_mode else "reload_eject")
		if bodycam_mode:
			AudioService.play_sfx("bodycam_radio_beep", 1.0, -5.0)
		AudioService.play_voice("reloading")

func _on_swap_pressed(target_slot: int) -> void:
	if local_paused or not _alive:
		return
	var next := (1 - _active_slot) if target_slot < 0 else clampi(target_slot, 0, 1)
	if next == _active_slot:
		return
	_holding_fire = false
	_reloading = false
	_weapon_ctrl.cancel_reload_visual()
	_active_slot = next
	_weapon_ctrl.load_blaster(_slots[_active_slot], "", true)
	_weapon_ctrl.play_equip_animation()
	if AudioService:
		AudioService.play_sfx("weapon_swap")

func _process(delta: float) -> void:
	if local_paused:
		return
	_elapsed += delta
	if _fire_cd > 0.0:
		_fire_cd = maxf(0.0, _fire_cd - delta)
	if _holding_fire and _fire_cd <= 0.0:
		_fire_training_shot()
	if _protection_sec > 0.0:
		_protection_sec = maxf(0.0, _protection_sec - delta)

	# Reload progress
	if _reloading:
		_reload_rem -= delta
		if _reload_rem <= 0.0:
			_reloading = false
			var b := BlasterCatalog.get_blaster(_slots[_active_slot])
			_ammo[_active_slot] = b.magazine_capacity
			if AudioService:
				AudioService.play_sfx("bodycam_reload_lock" if bodycam_mode else "reload_complete")
				AudioService.vibrate_ms(30)

	# Respawn countdown if eliminated by training drone
	if not _alive:
		_respawn_sec -= delta
		if _respawn_sec <= 0.0:
			_alive = true
			_hp = _max_hp
			_protection_sec = 2.0
			_weapon_ctrl.visible = true
			_weapon_ctrl.play_equip_animation()
			if AudioService: AudioService.play_sfx("respawn")

	# Simulated incoming virtual plasma pulse from drones (so user can practice Damage & Respawn!)
	if _alive and _protection_sec <= 0.0 and not _drones.is_empty():
		_drone_attack_timer -= delta
		if _drone_attack_timer <= 0.0:
			_drone_attack_timer = 7.5 if difficulty == Difficulty.BEGINNER else (4.8 if difficulty == Difficulty.TACTICAL else 3.0)
			var dmg := 15 if difficulty == Difficulty.BEGINNER else (25 if difficulty == Difficulty.TACTICAL else 30)
			_hp = maxi(0, _hp - dmg)
			_hud.trigger_damage_feedback(dmg, str(_drones[0]["nickname"]))
			if bodycam_mode:
				_bodycam_dmg_fx = 1.0
				_punch_rot += Vector3(deg_to_rad(randf_range(-3.8, 3.8)), deg_to_rad(randf_range(-4.2, 4.2)), deg_to_rad(randf_range(-6.5, 6.5)))
				_punch_fov += 3.5
			if _hp > 0 and _hp <= 30 and AudioService:
				AudioService.play_voice("low_hp")
			if _hp <= 0:
				_alive = false
				_holding_fire = false
				_reloading = false
				_respawn_sec = 3.0
				_weapon_ctrl.cancel_reload_visual()
				_weapon_ctrl.visible = false
				if AudioService:
					AudioService.play_sfx("eliminated")
					AudioService.play_voice("eliminated")
					AudioService.vibrate_ms(160)

	# Hardware-fused 6-axis Android sensor tracking (TYPE_GAME_ROTATION_VECTOR via NexusAndroidBridge)
	# with automatic fallback to Godot Input.get_gyroscope() + touch drag offset!
	var sdata := AppState.get_orientation_sensors() if AppState else {"active": false}
	var gyro_rate := Vector3(float(sdata.get("gyro_x", 0.0)), float(sdata.get("gyro_y", 0.0)), float(sdata.get("gyro_z", 0.0)))
	if bool(sdata.get("active", false)):
		var raw_yaw := float(sdata["yaw"])
		var raw_pitch := float(sdata["pitch"])
		var raw_roll := float(sdata["roll"])
		if not _sensor_calibrated:
			_sensor_yaw_zero = raw_yaw
			_sensor_pitch_zero = raw_pitch
			_sensor_calibrated = true
		var dyaw := wrapf(raw_yaw - _sensor_yaw_zero, -PI, PI)
		var dpitch := clampf(raw_pitch - _sensor_pitch_zero, -0.95, 0.95)
		var target_yaw := dyaw + _drag_yaw_offset
		var target_pitch := clampf(dpitch + _drag_pitch_offset, -0.85, 0.85)
		var smooth := minf(1.0, delta * 18.0)
		_cam_yaw = lerp_angle(_cam_yaw, target_yaw, smooth)
		_cam_pitch = lerpf(_cam_pitch, target_pitch, smooth)
		_cam_roll = lerpf(_cam_roll, clampf(raw_roll * 0.25, -0.25, 0.25), smooth)
	else:
		# Fallback to Godot built-in gyroscope (enabled in project.godot!)
		var g := Input.get_gyroscope()
		if g.length_squared() > 0.0001:
			# In landscape-left on Android, Godot raw gyro: g.x = yaw around vertical screen axis, g.y = pitch
			_gyro_yaw_accum = wrapf(_gyro_yaw_accum + g.x * delta * 1.15, -PI, PI)
			_gyro_pitch_accum = clampf(_gyro_pitch_accum + g.y * delta * 1.15, -0.75, 0.75)
			gyro_rate = Vector3(g.y, g.x, g.z)
		_cam_yaw = _gyro_yaw_accum + _drag_yaw_offset
		_cam_pitch = clampf(_gyro_pitch_accum + _drag_pitch_offset, -0.75, 0.75)
		_cam_roll = 0.0

	# Organic bodycam step motion from real phone linear acceleration (accel - gravity)
	var step_bob := Vector3.ZERO
	if bodycam_mode:
		var lin_acc := (Input.get_accelerometer() - Input.get_gravity()).length()
		var target_step := clampf((lin_acc - 0.55) * 0.45, 0.0, 1.0)
		_step_intensity = lerpf(_step_intensity, target_step, minf(1.0, delta * 8.0))
		_step_bob_phase += delta * (7.2 + _step_intensity * 4.5)
		var reduced := StorageService and bool(StorageService.settings.get("reduced_motion", false))
		var b_amp := 0.008 if reduced else (0.012 + _step_intensity * 0.028)
		step_bob = Vector3(sin(_step_bob_phase * 0.5) * b_amp * 0.8, absf(cos(_step_bob_phase)) * -b_amp, 0.0)
		if _step_foley_cd > 0.0:
			_step_foley_cd -= delta
		elif _step_intensity > 0.35 and AudioService:
			_step_foley_cd = 0.42
			AudioService.play_sfx("bodycam_step", randf_range(0.9, 1.12), -8.0)

	# Decay organic lens punch & Bodycam damage post-processing + dynamic lowpass audio muffle
	_punch_rot = _punch_rot.lerp(Vector3.ZERO, minf(1.0, delta * 12.0))
	_punch_fov = lerpf(_punch_fov, 0.0, minf(1.0, delta * 10.0))
	if _bodycam_dmg_fx > 0.0:
		_bodycam_dmg_fx = maxf(0.0, _bodycam_dmg_fx - delta * 0.85)

	var low_hp_ratio := clampf(1.0 - (float(_hp) / float(maxi(1, _max_hp))), 0.0, 1.0)
	if bodycam_mode:
		var reduced := StorageService and bool(StorageService.settings.get("reduced_motion", false))
		if _bodycam_post_mat:
			_bodycam_post_mat.set_shader_parameter("time_sec", _elapsed)
			_bodycam_post_mat.set_shader_parameter("damage_intensity", _bodycam_dmg_fx * (0.5 if reduced else 1.0))
			_bodycam_post_mat.set_shader_parameter("low_hp_desat", smoothstep(0.45, 0.95, low_hp_ratio))
			_bodycam_post_mat.set_shader_parameter("distortion", 0.04 if reduced else 0.085)
		if AudioService:
			var muffle := maxf(_bodycam_dmg_fx * 0.92, smoothstep(0.65, 1.0, low_hp_ratio) * 0.72)
			AudioService.set_combat_muffle(muffle)
		# Dynamic natural lighting adapted continuously from live camera luminance & color temperature!
		if CameraService and _env_3d and _sun_3d:
			var c_est := CameraService.ambient_color_estimate
			var luma := CameraService.ambient_luma_estimate
			_env_3d.ambient_light_color = _env_3d.ambient_light_color.lerp(c_est, minf(1.0, delta * 4.0))
			_env_3d.ambient_light_energy = lerpf(_env_3d.ambient_light_energy, clampf(luma * 1.15, 0.25, 1.35), minf(1.0, delta * 4.0))
			_sun_3d.light_color = _sun_3d.light_color.lerp(c_est.lightened(0.2), minf(1.0, delta * 4.0))
			_sun_3d.light_energy = lerpf(_sun_3d.light_energy, clampf(luma * 2.1, 0.35, 2.4), minf(1.0, delta * 4.0))
			if _weapon_ctrl:
				# Auto-boost rail-mounted tactical flashlight in dim rooms
				var flash_e := clampf((0.55 - luma) * 7.0, 0.6, 4.2)
				_weapon_ctrl.set_tactical_flashlight_energy(flash_e)

	# Drive both 3D camera aim (with organic step bounce & recoil punch) AND realistic 3D blaster inertia/sway!
	if _world_cam:
		_world_cam.rotation = Vector3(_cam_pitch, _cam_yaw, _cam_roll) + _punch_rot + Vector3(step_bob.y * 0.6, step_bob.x * 0.4, step_bob.x * 0.9)
		_world_cam.fov = (66.0 if bodycam_mode else 52.0) + _punch_fov
	if _weapon_ctrl:
		_weapon_ctrl.apply_sensor_motion(gyro_rate, _cam_roll, delta, step_bob)
	var proj_list: Array = []
	for d in _drones:
		var node: Node3D = d["node"]
		if not is_instance_valid(node):
			continue
		var bp: Vector3 = d["base_pos"]
		var t := _elapsed * float(d["speed"]) + float(d["phase"])
		node.position = Vector3(bp.x + sin(t) * float(d["amp_x"]), bp.y + cos(t * 1.3) * 0.28, bp.z)
		node.look_at(_world_cam.global_position, Vector3.UP)
		if not _world_cam.is_position_behind(node.global_position):
			var vp_pos := _world_cam.unproject_position(node.global_position)
			# Scale from SubViewport coords to control coords
			var svp_sz := Vector2(_world_cam.get_viewport().get_visible_rect().size)
			var scr := Vector2(vp_pos.x * (size.x / maxf(1.0, svp_sz.x)), vp_pos.y * (size.y / maxf(1.0, svp_sz.y)))
			var dist := _world_cam.global_position.distance_to(node.global_position)
			var rad := clampf(320.0 / maxf(1.0, dist), 40.0, 120.0)
			d["screen_pos"] = scr
			d["screen_radius"] = rad
			proj_list.append(d)
	_hud.ar_overlay.training_targets = proj_list

	# Sync HUD
	var nick := str(StorageService.profile.get("nickname", "OPERADOR")) if StorageService else "OPERADOR"
	var fake_c := {
		"peer_id": 1, "nickname": nick, "team": 0, "alive": _alive,
		"hp": _hp, "max_hp": _max_hp, "shield": 0, "protection_sec": _protection_sec,
		"respawn_sec": _respawn_sec, "slots": _slots, "active_slot": _active_slot,
		"ammo": _ammo, "reserve": [-1, -1], "reloading": _reloading,
		"reload_remaining_sec": _reload_rem, "reload_total_sec": _reload_tot,
		"points": _score, "eliminations": _drones_cleared, "assists": 0, "deaths": 0,
		"hits": _hits, "shots": _shots,
		"last_killer_name": "DRONE DE TREINO", "last_killer_blaster": "pulse",
	}
	_hud.update_from_combatant(fake_c, {0: _score, 1: 0}, _elapsed, 1, MatchRulesResource.GameMode.TRAINING, false, {1: fake_c})
