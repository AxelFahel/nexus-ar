extends Control

# Arsenal screen faithfully matching Reference Board 1 Panel 3:
# Interactive 3D blaster hovering over cyan holographic pedestal (drag rotate + zoom),
# right stats card (name, category, segmented cyan stat bars, real specs, 3 finishes, slot 1/2, EQUIPAR CTA),
# bottom scrollable horizontal carousel of all 6 blasters with thumbnails & equipped checkmarks.

var _selected_id: String = "pulse"
var _active_slot_edit: int = 0 # 0 = Primário, 1 = Secundário
var _from_lobby: bool = false

var _weapon_pivot: Node3D
var _weapon_ctrl: WeaponController
var _pedestal_node: Node3D
var _cam_3d: Camera3D
var _rim_light: OmniLight3D
var _dragging: bool = false
var _last_pos: Vector2 = Vector2.ZERO
var _yaw: float = -1.22
var _pitch: float = 0.06
var _zoom_z: float = 1.24
var _float_t: float = 0.0

var _name_lbl: Label
var _cat_lbl: Label
var _desc_lbl: Label
var _stats_box: VBoxContainer
var _specs_lbl: Label
var _finish_row: HBoxContainer
var _slot0_btn: Button
var _slot1_btn: Button
var _equip_btn: Button
var _restrict_lbl: Label
var _carousel_cards: Dictionary = {}

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_from_lobby = bool(AppState.active_transition_context.get("from_lobby", false)) if AppState else false
	_selected_id = str(StorageService.profile.get("primary_blaster", "pulse")) if StorageService else "pulse"
	_build_ui()
	_select_blaster(_selected_id, false)
	if AppState:
		AppState.register_back_handler(_go_back)

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = NexusTheme.C_DEEP_BLUE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root_vb := VBoxContainer.new()
	root_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vb.add_theme_constant_override("separation", 10)
	add_child(root_vb)

	root_vb.add_child(NexusTheme.build_top_header("ARSENAL", _go_back, false, func(): AppState.go_to("profile"), func(): AppState.go_to("settings")))

	# Main split area: Left 3D Turntable + Right Stats Card
	var main_hb := HBoxContainer.new()
	main_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_hb.add_theme_constant_override("separation", 16)
	var m_wrap := MarginContainer.new()
	m_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m_wrap.add_theme_constant_override("margin_left", 20)
	m_wrap.add_theme_constant_override("margin_right", 20)
	m_wrap.add_child(main_hb)
	root_vb.add_child(m_wrap)

	# 3D Pedestal Showcase Viewport
	var vp_frame := PanelContainer.new()
	vp_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vp_frame.size_flags_stretch_ratio = 1.35
	vp_frame.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.08, 0.135, 0.92), Color(0.0, 0.898, 0.937, 0.35), 2, 12))
	main_hb.add_child(vp_frame)

	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vpc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vpc.gui_input.connect(_on_turntable_input)
	vp_frame.add_child(vpc)

	var svp := SubViewport.new()
	svp.transparent_bg = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svp.msaa_3d = Viewport.MSAA_2X
	svp.size = Vector2i(720, 440)
	vpc.add_child(svp)

	var w3d := Node3D.new()
	svp.add_child(w3d)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.44, 0.56)
	env.ambient_light_energy = 1.25
	env.glow_enabled = true; env.glow_intensity = 0.7; env.glow_bloom = 0.25
	we.environment = env
	w3d.add_child(we)

	_cam_3d = Camera3D.new()
	_cam_3d.position = Vector3(0.0, 0.22, _zoom_z)
	_cam_3d.fov = 38.0
	w3d.add_child(_cam_3d)
	_cam_3d.look_at(Vector3(0.0, -0.03, 0.0))

	var key := DirectionalLight3D.new()
	key.light_energy = 2.3; key.rotation_degrees = Vector3(-32, 38, 0)
	w3d.add_child(key)
	_rim_light = OmniLight3D.new()
	_rim_light.position = Vector3(-0.7, 0.4, -0.5)
	_rim_light.light_color = NexusTheme.C_CYAN; _rim_light.light_energy = 3.5; _rim_light.omni_range = 4.0
	w3d.add_child(_rim_light)

	if ResourceLoader.exists("res://assets/models/hologram_pedestal.glb"):
		var ped_s := load("res://assets/models/hologram_pedestal.glb") as PackedScene
		if ped_s:
			_pedestal_node = ped_s.instantiate() as Node3D
			_pedestal_node.position = Vector3(0.0, -0.26, 0.0)
			_pedestal_node.scale = Vector3(0.85, 0.85, 0.85)
			w3d.add_child(_pedestal_node)

	_weapon_pivot = Node3D.new()
	_weapon_pivot.position = Vector3(0.0, 0.06, 0.0)
	w3d.add_child(_weapon_pivot)
	_weapon_ctrl = WeaponController.new()
	_weapon_pivot.add_child(_weapon_ctrl)

	# Right Info & Stats Panel (matches Board 1 Panel 3 right card!)
	var stats_card := PanelContainer.new()
	stats_card.custom_minimum_size = Vector2(440, 0)
	stats_card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.035, 0.105, 0.165, 0.94), NexusTheme.C_CYAN, 2, 12))
	main_hb.add_child(stats_card)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 8)
	stats_card.add_child(svb)

	var slot_hb := HBoxContainer.new()
	slot_hb.add_theme_constant_override("separation", 8)
	svb.add_child(slot_hb)
	_slot0_btn = Button.new(); _slot0_btn.text = "ESPAÇO 1 (PRIMÁRIO)"; _slot0_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot0_btn.pressed.connect(func(): _active_slot_edit = 0; _refresh_equip_ui())
	slot_hb.add_child(_slot0_btn)
	_slot1_btn = Button.new(); _slot1_btn.text = "ESPAÇO 2 (SECUNDÁRIO)"; _slot1_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot1_btn.pressed.connect(func(): _active_slot_edit = 1; _refresh_equip_ui())
	slot_hb.add_child(_slot1_btn)

	_name_lbl = Label.new()
	_name_lbl.add_theme_font_override("font", NexusTheme.font_title())
	_name_lbl.add_theme_font_size_override("font_size", 34)
	svb.add_child(_name_lbl)

	_cat_lbl = Label.new()
	_cat_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	_cat_lbl.add_theme_font_size_override("font_size", 15)
	_cat_lbl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	svb.add_child(_cat_lbl)

	_desc_lbl = Label.new()
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_lbl.add_theme_font_size_override("font_size", 14)
	_desc_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	svb.add_child(_desc_lbl)

	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 6)
	svb.add_child(_stats_box)

	_specs_lbl = Label.new()
	_specs_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_specs_lbl.add_theme_font_size_override("font_size", 17)
	_specs_lbl.add_theme_color_override("font_color", NexusTheme.C_WHITE)
	svb.add_child(_specs_lbl)

	var fin_lbl := Label.new()
	fin_lbl.text = "ACABAMENTO"
	fin_lbl.add_theme_font_size_override("font_size", 13)
	fin_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	svb.add_child(fin_lbl)
	_finish_row = HBoxContainer.new()
	_finish_row.add_theme_constant_override("separation", 6)
	svb.add_child(_finish_row)

	_restrict_lbl = Label.new()
	_restrict_lbl.add_theme_color_override("font_color", NexusTheme.C_ORANGE)
	_restrict_lbl.add_theme_font_size_override("font_size", 14)
	_restrict_lbl.visible = false
	svb.add_child(_restrict_lbl)

	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; svb.add_child(sp)

	_equip_btn = Button.new()
	_equip_btn.text = "✓ EQUIPAR"
	_equip_btn.custom_minimum_size = Vector2(0, 52)
	NexusTheme.style_primary_cta(_equip_btn, NexusTheme.C_ORANGE)
	_equip_btn.pressed.connect(_on_equip_pressed)
	svb.add_child(_equip_btn)

	# Bottom Scrollable Carousel of all 6 Blasters (Board 1 Panel 3 bottom strip!)
	var car_margin := MarginContainer.new()
	car_margin.custom_minimum_size = Vector2(0, 152)
	car_margin.add_theme_constant_override("margin_left", 20)
	car_margin.add_theme_constant_override("margin_right", 20)
	car_margin.add_theme_constant_override("margin_bottom", 14)
	root_vb.add_child(car_margin)

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	car_margin.add_child(scroll)

	var car_hb := HBoxContainer.new()
	car_hb.add_theme_constant_override("separation", 14)
	scroll.add_child(car_hb)

	for b in BlasterCatalog.get_all():
		var card_btn := Button.new()
		card_btn.custom_minimum_size = Vector2(215, 134)
		card_btn.pressed.connect(func(): _select_blaster(b.id, true))
		car_hb.add_child(card_btn)

		var cvb := VBoxContainer.new()
		cvb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.alignment = BoxContainer.ALIGNMENT_CENTER
		card_btn.add_child(cvb)

		var th := TextureRect.new()
		th.texture = load(b.thumbnail_path)
		th.custom_minimum_size = Vector2(180, 86)
		th.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		th.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		th.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(th)

		var nm := Label.new()
		nm.name = "CardLabel"
		nm.text = b.display_name
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_override("font", NexusTheme.font_title())
		nm.add_theme_font_size_override("font_size", 19)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(nm)

		_carousel_cards[b.id] = card_btn

func _select_blaster(blaster_id: String, play_audio: bool) -> void:
	_selected_id = blaster_id
	var b := BlasterCatalog.get_blaster(blaster_id)
	_weapon_ctrl.load_blaster(b.id, "", false)
	if _rim_light:
		_rim_light.light_color = b.accent_color
	if play_audio and AudioService:
		AudioService.play_sfx(b.fire_sfx_key, 1.0, -7.0)

	_name_lbl.text = "%s  ///" % b.display_name
	_cat_lbl.text = "%s • %s" % [b.category_label, b.profile_label.to_upper()]
	_cat_lbl.add_theme_color_override("font_color", b.accent_color)
	_desc_lbl.text = b.description

	for ch in _stats_box.get_children():
		ch.queue_free()
	_stats_box.add_child(NexusTheme.build_stat_bar_row("res://assets/icons/icon_damage.png", "DANO", b.stat_damage_ui, b.accent_color))
	_stats_box.add_child(NexusTheme.build_stat_bar_row("res://assets/icons/icon_precision.png", "PRECISÃO", b.stat_precision_ui, b.accent_color))
	_stats_box.add_child(NexusTheme.build_stat_bar_row("res://assets/icons/icon_firerate.png", "CADÊNCIA", b.stat_firerate_ui, b.accent_color))
	_stats_box.add_child(NexusTheme.build_stat_bar_row("res://assets/icons/icon_range.png", "ALCANCE", b.stat_range_ui, b.accent_color))

	var fm := "Contínuo" if b.fire_mode == BlasterResource.FireMode.CONTINUOUS else "Toque único"
	_specs_lbl.text = "Cargas: %d  •  Dano: %d PV  •  Recarga: %s s  •  Cadência: %s s (%s)" % [
		b.magazine_capacity, b.virtual_damage,
		("%.1f" % b.reload_time_sec).replace(".", ","),
		("%.2f" % b.fire_interval_sec).replace(".", ","),
		fm,
	]

	for ch in _finish_row.get_children():
		ch.queue_free()
	var fin_map: Dictionary = StorageService.profile.get("blaster_finishes", {}) if StorageService else {}
	var cur_fin := str(fin_map.get(b.id, "tactical_white"))
	for fin in b.finishes:
		var fid := str(fin["id"])
		var fb := Button.new()
		fb.text = str(fin["name"])
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		NexusTheme.style_pill_toggle(fb, fid == cur_fin, b.accent_color)
		fb.add_theme_font_size_override("font_size", 14)
		fb.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			if StorageService:
				StorageService.profile["blaster_finishes"][b.id] = fid
				StorageService.save_profile()
			_weapon_ctrl.apply_finish(fid)
			_select_blaster(b.id, false)
		)
		_finish_row.add_child(fb)

	_refresh_equip_ui()

func _refresh_equip_ui() -> void:
	var p := StorageService.profile if StorageService else {}
	var s0 := str(p.get("primary_blaster", "pulse"))
	var s1 := str(p.get("secondary_blaster", "orbit"))
	NexusTheme.style_pill_toggle(_slot0_btn, _active_slot_edit == 0, NexusTheme.C_CYAN)
	NexusTheme.style_pill_toggle(_slot1_btn, _active_slot_edit == 1, NexusTheme.C_CYAN)
	_slot0_btn.text = "ESPAÇO 1: %s" % s0.to_upper()
	_slot1_btn.text = "ESPAÇO 2: %s" % s1.to_upper()

	# Room restriction check when opened from an active Lobby
	var restricted := false
	if _from_lobby and NetworkService and NetworkService.is_connected_to_room:
		restricted = not NetworkService.current_rules.allowed_blasters.has(_selected_id)
	_restrict_lbl.visible = restricted
	_restrict_lbl.text = "Este equipamento não está liberado nas regras da sala atual."
	_equip_btn.disabled = restricted

	var already_in_slot := (_active_slot_edit == 0 and s0 == _selected_id) or (_active_slot_edit == 1 and s1 == _selected_id)
	_equip_btn.text = "✓ EQUIPADO NO ESPAÇO %d" % (_active_slot_edit + 1) if already_in_slot else "✓ EQUIPAR NO ESPAÇO %d" % (_active_slot_edit + 1)

	for bid in _carousel_cards.keys():
		var cb: Button = _carousel_cards[bid]
		var sel: bool = (str(bid) == _selected_id)
		var b := BlasterCatalog.get_blaster(bid)
		var tag := ""
		if bid == s0: tag = "  [1]"
		elif bid == s1: tag = "  [2]"
		var lbl := cb.find_child("CardLabel", true, false) as Label
		if lbl:
			lbl.text = b.display_name + tag
			lbl.add_theme_color_override("font_color", b.accent_color if sel else NexusTheme.C_WHITE)
		cb.add_theme_stylebox_override("normal", NexusTheme.make_panel_style(
			Color(0.05, 0.19, 0.27, 0.96) if sel else Color(0.035, 0.095, 0.15, 0.88),
			b.accent_color if sel else Color(0.24, 0.42, 0.52, 0.45),
			3 if sel else 1, 10,
			Color(b.accent_color.r, b.accent_color.g, b.accent_color.b, 0.42) if sel else Color(0, 0, 0, 0),
			10 if sel else 0
		))

func _on_equip_pressed() -> void:
	if not StorageService:
		return
	var s0 := str(StorageService.profile.get("primary_blaster", "pulse"))
	var s1 := str(StorageService.profile.get("secondary_blaster", "orbit"))
	if _active_slot_edit == 0:
		if s1 == _selected_id:
			s1 = s0 # swap cleanly so slots never duplicate
		s0 = _selected_id
	else:
		if s0 == _selected_id:
			s0 = s1
		s1 = _selected_id
	StorageService.profile["primary_blaster"] = s0
	StorageService.profile["secondary_blaster"] = s1
	StorageService.save_profile()
	if NetworkService and NetworkService.is_connected_to_room:
		NetworkService.request_update_loadout(s0, s1)
	if AudioService: AudioService.play_sfx("ui_confirm")
	_refresh_equip_ui()

func _on_turntable_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_pos = mb.position
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_z = clampf(_zoom_z - 0.08, 0.68, 1.45)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_z = clampf(_zoom_z + 0.08, 0.68, 1.45)
	elif ev is InputEventMouseMotion and _dragging:
		var delta_p := (ev as InputEventMouseMotion).position - _last_pos
		_last_pos = (ev as InputEventMouseMotion).position
		_yaw += delta_p.x * 0.012
		_pitch = clampf(_pitch + delta_p.y * 0.008, -0.45, 0.55)
	elif ev is InputEventScreenDrag:
		var sd := ev as InputEventScreenDrag
		_yaw += sd.relative.x * 0.012
		_pitch = clampf(_pitch + sd.relative.y * 0.008, -0.45, 0.55)
	elif ev is InputEventMagnifyGesture:
		_zoom_z = clampf(_zoom_z / (ev as InputEventMagnifyGesture).factor, 0.68, 1.45)

func _process(delta: float) -> void:
	_float_t += delta
	if _weapon_pivot:
		if not _dragging:
			_yaw += delta * 0.22
		_weapon_pivot.rotation.y = _yaw
		_weapon_pivot.rotation.x = _pitch
		_weapon_pivot.position.y = 0.06 + sin(_float_t * 2.0) * 0.014
	if _pedestal_node:
		_pedestal_node.rotation.y -= delta * 0.4
	if _cam_3d:
		_cam_3d.position.z = lerpf(_cam_3d.position.z, _zoom_z, minf(1.0, delta * 10.0))

func _go_back() -> void:
	if _from_lobby and NetworkService and NetworkService.is_connected_to_room:
		AppState.go_to("lobby", {}, false)
	else:
		AppState.go_to("menu", {}, false)
