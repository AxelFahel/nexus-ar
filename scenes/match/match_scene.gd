extends Control

# Live AR Multiplayer Match Scene — faithfully matches all 4 panels of Reference Board 2!
# Full-screen rear camera (single source, aspect-preserving cover transform shared with AR overlay),
# 1st-person 3D WeaponController SubViewport, MarkerTracker AprilTag 36h11 targeting,
# full authoritative sync via MatchManager + NetworkService.

var _camera_rect: TextureRect
var _camera_diag_panel: PanelContainer
var _camera_diag_lbl: Label
var _perm_retry_btn: Button
var _weapon_viewport_c: SubViewportContainer
var _weapon_ctrl: WeaponController
var _hud: MatchHUD
var _tracker: MarkerTracker = MarkerTracker.new()

var _holding_fire: bool = false
var _local_fire_cd: float = 0.0
var _last_loaded_blaster: String = ""
var _match_ended: bool = false

func _ready() -> void:
	theme = NexusTheme.build_theme()
	if AudioService:
		AudioService.stop_menu_music()
	_build_scene()
	_init_session_tracking()
	_connect_signals()
	if CameraService:
		CameraService.acquire_camera(true)
		_on_camera_state_changed(CameraService.get_state_label(), CameraService.diagnostic_message)
	if AudioService:
		AudioService.play_voice("match_start")
	if AppState:
		AppState.register_back_handler(func(): _hud.show_exit_confirmation())

func _exit_tree() -> void:
	_holding_fire = false
	_tracker.invalidate_session()
	if CameraService:
		if CameraService.frame_updated.is_connected(_on_camera_frame): CameraService.frame_updated.disconnect(_on_camera_frame)
		if CameraService.markers_detected.is_connected(_on_markers_detected): CameraService.markers_detected.disconnect(_on_markers_detected)
		if CameraService.camera_state_changed.is_connected(_on_camera_state_changed): CameraService.camera_state_changed.disconnect(_on_camera_state_changed)
		CameraService.release_camera()
	_disconnect_signals()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_holding_fire = false

func _build_scene() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.04, 0.07, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# 1. Live Rear Camera Feed (aspect-preserved cover rect updated identically to AR overlay!)
	_camera_rect = TextureRect.new()
	_camera_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_camera_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_camera_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_camera_rect)

	# Camera diagnostic overlay shown ONLY when hardware/permission prevents live camera feed
	_camera_diag_panel = PanelContainer.new()
	_camera_diag_panel.set_anchors_preset(Control.PRESET_CENTER)
	_camera_diag_panel.offset_left = -310; _camera_diag_panel.offset_right = 310
	_camera_diag_panel.offset_top = -120; _camera_diag_panel.offset_bottom = 120
	_camera_diag_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.03, 0.085, 0.14, 0.92), NexusTheme.C_ORANGE, 2, 12))
	_camera_diag_panel.visible = false
	add_child(_camera_diag_panel)
	var dvb := VBoxContainer.new(); dvb.alignment = BoxContainer.ALIGNMENT_CENTER; dvb.add_theme_constant_override("separation", 10); _camera_diag_panel.add_child(dvb)
	var dt := Label.new(); dt.text = "DIAGNÓSTICO DA CÂMERA TRASEIRA"; dt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dt.add_theme_font_override("font", NexusTheme.font_title()); dt.add_theme_font_size_override("font_size", 20); dt.add_theme_color_override("font_color", NexusTheme.C_ORANGE)
	dvb.add_child(dt)
	_camera_diag_lbl = Label.new(); _camera_diag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _camera_diag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dvb.add_child(_camera_diag_lbl)
	_perm_retry_btn = Button.new(); _perm_retry_btn.text = "SOLICITAR PERMISSÃO DA CÂMERA"; _perm_retry_btn.custom_minimum_size = Vector2(280, 44)
	_perm_retry_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	NexusTheme.style_primary_cta(_perm_retry_btn, NexusTheme.C_CYAN)
	_perm_retry_btn.pressed.connect(func():
		if CameraService: CameraService.request_permission_again()
	)
	dvb.add_child(_perm_retry_btn)

	# 2. First-Person 3D Blaster SubViewport (transparent over live camera, bottom-right combat pose!)
	_weapon_viewport_c = SubViewportContainer.new()
	_weapon_viewport_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weapon_viewport_c.stretch = true
	_weapon_viewport_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_weapon_viewport_c)

	var svp := SubViewport.new()
	svp.transparent_bg = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svp.msaa_3d = Viewport.MSAA_2X
	svp.size = Vector2i(1280, 720)
	_weapon_viewport_c.add_child(svp)

	var w3d := Node3D.new()
	svp.add_child(w3d)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.50, 0.58)
	env.ambient_light_energy = 1.25
	env.glow_enabled = true; env.glow_intensity = 0.65; env.glow_bloom = 0.22
	we.environment = env
	w3d.add_child(we)

	var cam := Camera3D.new()
	cam.fov = 52.0
	w3d.add_child(cam)

	var key := DirectionalLight3D.new()
	key.light_energy = 2.2; key.rotation_degrees = Vector3(-35, 25, 0)
	w3d.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-0.3, 0.2, -0.4); rim.light_color = NexusTheme.C_CYAN; rim.light_energy = 2.2
	w3d.add_child(rim)

	var fp_mount := Node3D.new()
	fp_mount.position = Vector3(0.24, -0.22, -0.54)
	fp_mount.rotation_degrees = Vector3(4.0, 12.0, -4.0)
	w3d.add_child(fp_mount)

	_weapon_ctrl = WeaponController.new()
	fp_mount.add_child(_weapon_ctrl)

	# 3. Complete Multi-Touch Match HUD
	_hud = MatchHUD.new()
	_hud.is_training = false
	_hud.fire_pressed.connect(_on_fire_pressed)
	_hud.fire_released.connect(func(): _holding_fire = false)
	_hud.reload_pressed.connect(_on_reload_pressed)
	_hud.swap_pressed.connect(_on_swap_pressed)
	_hud.pause_pressed.connect(_on_pause_toggled)
	_hud.leave_confirmed.connect(_on_leave_confirmed)
	add_child(_hud)

	_sync_equipped_weapon_mesh()

func _init_session_tracking() -> void:
	if not MatchManager:
		return
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	var local_c: Dictionary = MatchManager.combatants.get(local_peer, {})
	var my_tag := int(local_c.get("tag_id", -1))
	var tag_map: Dictionary = {}
	for pid in MatchManager.combatants.keys():
		var tid := int(MatchManager.combatants[pid].get("tag_id", -1))
		if tid >= 0:
			tag_map[tid] = int(pid)
	_tracker.reset_session(MatchManager.session_id, my_tag, tag_map)

func _connect_signals() -> void:
	if CameraService:
		CameraService.frame_updated.connect(_on_camera_frame)
		CameraService.markers_detected.connect(_on_markers_detected)
		CameraService.camera_state_changed.connect(_on_camera_state_changed)
	if MatchManager:
		MatchManager.state_updated.connect(_on_state_updated)
		MatchManager.hit_confirmed.connect(_on_hit_confirmed)
		MatchManager.damage_received.connect(_on_damage_received)
		MatchManager.player_eliminated.connect(_on_player_eliminated)
		MatchManager.player_respawned.connect(_on_player_respawned)
		MatchManager.reload_state_changed.connect(_on_reload_state_changed)
		MatchManager.weapon_swapped.connect(_on_weapon_swapped)
		MatchManager.round_changed.connect(_on_round_changed)
		MatchManager.pause_state_changed.connect(_on_pause_state_changed)
		MatchManager.match_finished.connect(_on_match_finished)
	if NetworkService:
		NetworkService.connection_warning.connect(_on_connection_warning)
		NetworkService.session_closed.connect(_on_session_closed)

func _disconnect_signals() -> void:
	if MatchManager:
		for pair in [
			["state_updated", _on_state_updated], ["hit_confirmed", _on_hit_confirmed],
			["damage_received", _on_damage_received], ["player_eliminated", _on_player_eliminated],
			["player_respawned", _on_player_respawned], ["reload_state_changed", _on_reload_state_changed],
			["weapon_swapped", _on_weapon_swapped], ["round_changed", _on_round_changed],
			["pause_state_changed", _on_pause_state_changed], ["match_finished", _on_match_finished],
		]:
			if MatchManager.is_connected(pair[0], pair[1]): MatchManager.disconnect(pair[0], pair[1])
	if NetworkService:
		if NetworkService.connection_warning.is_connected(_on_connection_warning): NetworkService.connection_warning.disconnect(_on_connection_warning)
		if NetworkService.session_closed.is_connected(_on_session_closed): NetworkService.session_closed.disconnect(_on_session_closed)

func _on_camera_frame(tex: ImageTexture, _fsize: Vector2i) -> void:
	_camera_rect.texture = tex
	_update_camera_cover_rect()

func _update_camera_cover_rect() -> void:
	if not CameraService:
		return
	CameraService.compute_cover_transform(size)
	_camera_rect.position = CameraService.display_rect.position
	_camera_rect.size = CameraService.display_rect.size

func _on_camera_state_changed(_state_label: String, diag: String) -> void:
	var ok := CameraService.current_state in [CameraService.CameraState.RUNNING_HARDWARE, CameraService.CameraState.RUNNING_SIMULATION]
	_camera_diag_panel.visible = not ok
	_camera_diag_lbl.text = diag
	_perm_retry_btn.visible = (CameraService.current_state == CameraService.CameraState.PERMISSION_DENIED)

func _on_markers_detected(detections: Array[Dictionary]) -> void:
	var now_sec := Time.get_ticks_msec() / 1000.0
	var bonus_tid := MatchManager.active_bonus_tag_id if MatchManager else -1
	var res := _tracker.update_detections(detections, now_sec, bonus_tid)
	_hud.ar_overlay.tracked_targets = res["active"]
	if not _tracker.last_rejection_reason.is_empty():
		_hud.set_warning_banner(true, _tracker.last_rejection_reason)
	elif not (NetworkService and NetworkService._network_warning_active):
		_hud.set_warning_banner(false)

func _sync_equipped_weapon_mesh() -> void:
	var lc := MatchManager.get_local_combatant() if MatchManager else {}
	var bid := "pulse"
	if not lc.is_empty():
		var slot := int(lc.get("active_slot", 0))
		bid = str(lc["slots"][slot])
	elif StorageService:
		bid = str(StorageService.profile.get("primary_blaster", "pulse"))
	if bid != _last_loaded_blaster:
		_last_loaded_blaster = bid
		_weapon_ctrl.load_blaster(bid, "", true)
		_weapon_ctrl.play_equip_animation()

func _on_fire_pressed() -> void:
	if _match_ended or not MatchManager or not MatchManager.active or MatchManager.paused:
		return
	var lc := MatchManager.get_local_combatant()
	if lc.is_empty() or not bool(lc.get("alive", true)) or bool(lc.get("reloading", false)):
		return
	var b := BlasterCatalog.get_blaster(str(lc["slots"][int(lc["active_slot"])]))
	if b.fire_mode == BlasterResource.FireMode.CONTINUOUS:
		_holding_fire = true
	_attempt_single_shot()

func _attempt_single_shot() -> void:
	if _local_fire_cd > 0.0 or not MatchManager or not MatchManager.active or MatchManager.paused:
		return
	var lc := MatchManager.get_local_combatant()
	if lc.is_empty() or not bool(lc.get("alive", true)) or bool(lc.get("reloading", false)):
		_holding_fire = false
		return
	var slot := int(lc.get("active_slot", 0))
	var b := BlasterCatalog.get_blaster(str(lc["slots"][slot]))
	var ammo := int(lc["ammo"][slot])
	if ammo <= 0:
		if AudioService: AudioService.play_sfx("dry_fire")
		_holding_fire = false
		if StorageService and bool(StorageService.settings.get("auto_reload", true)):
			_on_reload_pressed()
		return

	_local_fire_cd = b.fire_interval_sec
	_weapon_ctrl.play_fire_animation()
	_hud.ar_overlay.trigger_reticle_pulse(b.reticle_spread_px)
	if AudioService:
		AudioService.play_sfx(b.fire_sfx_key)
		AudioService.vibrate_ms(22)

	# Evaluate live center reticle against tracked AprilTag discs using identical CameraService transform!
	var reticle_frame_norm := CameraService.map_screen_to_frame_norm(size * 0.5) if CameraService else Vector2(0.5, 0.5)
	var shields: Dictionary = {}
	for pid in MatchManager.combatants.keys():
		shields[int(pid)] = int(MatchManager.combatants[pid].get("shield", 0))
	var aim := _tracker.evaluate_reticle_hit(reticle_frame_norm, Time.get_ticks_msec() / 1000.0, shields)

	MatchManager.submit_fire_action({
		"target_peer_id": int(aim["peer_id"]),
		"target_tag_id": int(aim["tag_id"]),
		"hit_zone": str(aim["zone"]) if bool(aim["hit"]) else "none",
		"confidence": float(aim["confidence"]),
	})

func _on_reload_pressed() -> void:
	if not MatchManager or not MatchManager.active or MatchManager.paused:
		return
	_holding_fire = false
	MatchManager.request_reload()

func _on_swap_pressed(target_slot: int) -> void:
	if not MatchManager or not MatchManager.active or MatchManager.paused:
		return
	_holding_fire = false
	MatchManager.request_swap_weapon(target_slot)

func _on_pause_toggled() -> void:
	if MatchManager and MatchManager.is_authority():
		MatchManager.host_set_global_pause(not MatchManager.paused)

func _on_leave_confirmed() -> void:
	if MatchManager:
		MatchManager.stop_match_cleanly()
	if NetworkService:
		NetworkService.leave_room(false)
	AppState.go_to("menu", {}, false)

func _on_state_updated(_snap: Dictionary) -> void:
	_refresh_hud_snapshot()

func _refresh_hud_snapshot() -> void:
	if not MatchManager:
		return
	var lc := MatchManager.get_local_combatant()
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	var pmeta: Dictionary = {}
	var seeking_tags: PackedStringArray = PackedStringArray()
	for pid in MatchManager.combatants.keys():
		var c: Dictionary = MatchManager.combatants[pid]
		pmeta[int(pid)] = {
			"nickname": str(c.get("nickname", "")),
			"team": int(c.get("team", 0)),
			"hp": int(c.get("hp", 100)),
			"max_hp": int(c.get("max_hp", 100)),
			"shield": int(c.get("shield", 0)),
			"protected": float(c.get("protection_sec", 0.0)) > 0.05,
		}
		if int(pid) != local_peer and bool(c.get("alive", true)) and int(c.get("tag_id", -1)) >= 0:
			seeking_tags.append("%s (#%02d)" % [str(c.get("nickname", "")), int(c["tag_id"]) + 1])
	_hud.ar_overlay.peer_meta = pmeta
	if seeking_tags.is_empty():
		_hud.ar_overlay.ar_scan_status = "RA ATIVA • AGUARDANDO OPONENTES NA ARENA"
	else:
		_hud.ar_overlay.ar_scan_status = "RA ATIVA • PROCURANDO NA CÂMERA: " + ", ".join(seeking_tags)
	_hud.update_from_combatant(
		lc, MatchManager.team_scores, MatchManager.time_remaining_sec,
		MatchManager.round_index, int(MatchManager.rules.mode),
		MatchManager.rules.limited_ammo, MatchManager.combatants
	)
	_weapon_viewport_c.visible = bool(lc.get("alive", true))

func _on_hit_confirmed(ev: Dictionary) -> void:
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	if int(ev.get("shooter_peer_id", -1)) != local_peer:
		return
	var zone := str(ev.get("hit_zone", "miss"))
	if zone == "miss":
		return
	var elim := bool(ev.get("eliminated", false))
	var pts := int(ev.get("points_awarded", 0))
	_hud.ar_overlay.trigger_hit_marker(zone, elim)
	match zone:
		"core":
			if AudioService: AudioService.play_sfx("hit_core")
			_hud.ar_overlay.add_popup("+%d NÚCLEO" % pts, NexusTheme.C_ORANGE_BRIGHT)
		"shield":
			if AudioService: AudioService.play_sfx("hit_shield")
			_hud.ar_overlay.add_popup("+%d ESCUDO" % pts, NexusTheme.C_CYAN)
		"bonus":
			if AudioService: AudioService.play_sfx("hit_core")
			_hud.ar_overlay.add_popup("+%d BÔNUS!" % pts, NexusTheme.C_YELLOW)
		"normal":
			if AudioService: AudioService.play_sfx("hit_normal")
			if pts > 0:
				_hud.ar_overlay.add_popup("+%d" % pts, NexusTheme.C_TURQUOISE)
		"protected":
			if AudioService: AudioService.play_sfx("hit_invalid")
			_hud.ar_overlay.add_popup("ALVO PROTEGIDO", NexusTheme.C_GRAY)
		"friendly_blocked":
			if AudioService: AudioService.play_sfx("hit_invalid")
			_hud.ar_overlay.add_popup("ALIADO", NexusTheme.C_GRAY)
		_:
			if AudioService: AudioService.play_sfx("hit_invalid")
	if elim:
		_hud.ar_overlay.add_popup("ELIMINAÇÃO +%d" % MatchManager.scoring.elimination_points, NexusTheme.C_ORANGE, -86.0, true)

func _on_damage_received(ev: Dictionary) -> void:
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	if int(ev.get("target_peer_id", -1)) != local_peer:
		return
	var dmg := int(ev.get("damage", 0))
	if dmg > 0:
		_hud.trigger_damage_feedback(dmg, str(ev.get("attacker_name", "ADVERSÁRIO")))
		var hp_after := int(ev.get("hp_after", 100))
		var max_hp := maxi(1, MatchManager.rules.initial_hp)
		if hp_after > 0 and float(hp_after) / float(max_hp) <= 0.30 and AudioService:
			AudioService.play_voice("low_hp")

func _on_player_eliminated(ev: Dictionary) -> void:
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	var assists: Array = ev.get("assists", [])
	if assists.has(local_peer):
		_hud.ar_overlay.add_popup("ASSISTÊNCIA +%d" % MatchManager.scoring.assist_points, NexusTheme.C_CYAN, -110.0)
	if int(ev.get("victim_peer_id", -1)) == local_peer:
		_holding_fire = false
		_weapon_ctrl.cancel_reload_visual()
		_weapon_viewport_c.visible = false
		if AudioService:
			AudioService.play_sfx("eliminated")
			AudioService.play_voice("eliminated")
			AudioService.vibrate_ms(180)
	_refresh_hud_snapshot()

func _on_player_respawned(peer_id: int, _prot: float) -> void:
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	if peer_id == local_peer:
		_weapon_viewport_c.visible = true
		_weapon_ctrl.play_equip_animation()
		if AudioService:
			AudioService.play_sfx("respawn")
	_refresh_hud_snapshot()

func _on_reload_state_changed(peer_id: int, reloading: bool, dur: float) -> void:
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	if peer_id != local_peer:
		return
	if reloading:
		_holding_fire = false
		_weapon_ctrl.play_reload_animation(dur)
		if AudioService:
			AudioService.play_sfx("reload_eject")
			AudioService.play_voice("reloading")
	else:
		if AudioService:
			AudioService.play_sfx("reload_complete")
			AudioService.vibrate_ms(30)

func _on_weapon_swapped(peer_id: int, _slot: int, blaster_id: String) -> void:
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	if peer_id != local_peer:
		return
	_weapon_ctrl.cancel_reload_visual()
	_last_loaded_blaster = blaster_id
	_weapon_ctrl.load_blaster(blaster_id, "", true)
	_weapon_ctrl.play_equip_animation()
	if AudioService:
		AudioService.play_sfx("weapon_swap")

func _on_round_changed(_r: int, msg: String) -> void:
	_hud.ar_overlay.add_popup(msg, NexusTheme.C_ORANGE, -74.0, true)

func _on_pause_state_changed(p: bool, by_name: String) -> void:
	_holding_fire = false
	_hud.set_warning_banner(p, "PARTIDA PAUSADA PELO ANFITRIÃO (%s)" % by_name if p else "")

func _on_connection_warning(lost: bool, msg: String) -> void:
	_hud.set_warning_banner(lost, msg)

func _on_session_closed(_code: String, msg: String) -> void:
	_match_ended = true
	if MatchManager:
		MatchManager.stop_match_cleanly()
	AppState.go_to("menu", {"notice": msg}, false)

func _on_match_finished(_summary: Dictionary) -> void:
	_match_ended = true
	_holding_fire = false
	AppState.go_to("results", {}, false)

func _process(delta: float) -> void:
	_update_camera_cover_rect()
	if _weapon_ctrl and AppState:
		var sdata := AppState.get_orientation_sensors()
		var gyro_rate := Vector3(float(sdata.get("gyro_x", 0.0)), float(sdata.get("gyro_y", 0.0)), float(sdata.get("gyro_z", 0.0)))
		_weapon_ctrl.apply_sensor_motion(gyro_rate, float(sdata.get("roll", 0.0)), delta)
	if _local_fire_cd > 0.0:
		_local_fire_cd = maxf(0.0, _local_fire_cd - delta)
	if _holding_fire and _local_fire_cd <= 0.0:
		_attempt_single_shot()
	if MatchManager and MatchManager.active:
		_refresh_hud_snapshot()
