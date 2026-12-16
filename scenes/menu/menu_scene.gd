extends Control

# Main Menu faithfully matching Reference Board 1 Panel 1:
# Futuristic Fortaleza sunset terrace + interactive 3D illuminated equipped blaster with touch drag rotation
# + left dark navy sidebar with >> NEXUS AR, orange CTA CRIAR SALA, glass buttons ENTRAR NA SALA, TREINO, ARSENAL
# + quick access to HISTÓRICO, CARTÕES, PERFIL, CONFIGURAÇÕES, and real Wi-Fi LAN status.

var _weapon_pivot: Node3D
var _weapon_ctrl: WeaponController
var _dragging: bool = false
var _last_drag_x: float = 0.0
var _target_yaw: float = -1.22
var _current_yaw: float = -1.22
var _float_t: float = 0.0
var _wifi_lbl: Label
var _wifi_icon: TextureRect
var _wifi_timer: float = 0.0

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_build_ui()
	if AudioService:
		AudioService.play_menu_music()

func _build_ui() -> void:
	# 1. Futuristic Fortaleza coastal rooftop backdrop at golden-purple twilight
	var bg := TextureRect.new()
	bg.texture = load("res://assets/textures/bg_fortaleza_terrace.png")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)

	# Subtle dark gradient on left sidebar for crisp typography contrast
	var left_grad := ColorRect.new()
	left_grad.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_grad.offset_right = 395
	left_grad.color = Color(0.024, 0.068, 0.112, 0.88)
	add_child(left_grad)

	var left_border := ColorRect.new()
	left_border.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_border.offset_left = 394; left_border.offset_right = 396
	left_border.color = Color(0.0, 0.898, 0.937, 0.55)
	add_child(left_border)

	# 2. Interactive 3D Floating Equipped Blaster on the right showcase area (touch/mouse drag to rotate!)
	var vp_container := SubViewportContainer.new()
	vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp_container.offset_left = 396
	vp_container.stretch = true
	vp_container.gui_input.connect(_on_3d_showcase_input)
	add_child(vp_container)

	var svp := SubViewport.new()
	svp.transparent_bg = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svp.msaa_3d = Viewport.MSAA_2X
	svp.size = Vector2i(884, 720)
	vp_container.add_child(svp)

	var world_root := Node3D.new()
	svp.add_child(world_root)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.32, 0.45, 0.62)
	e.ambient_light_energy = 1.15
	e.glow_enabled = true
	e.glow_intensity = 0.65
	e.glow_bloom = 0.25
	env.environment = e
	world_root.add_child(env)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.06, 1.18)
	cam.fov = 36.0
	world_root.add_child(cam)

	# Sunset warm key + Fortaleza cyan rim lighting
	var sun_l := DirectionalLight3D.new()
	sun_l.light_color = Color(1.0, 0.72, 0.52)
	sun_l.light_energy = 2.4
	sun_l.rotation_degrees = Vector3(-28, 35, 0)
	world_root.add_child(sun_l)

	var rim_l := OmniLight3D.new()
	rim_l.position = Vector3(-0.75, 0.45, -0.55)
	rim_l.light_color = NexusTheme.C_CYAN
	rim_l.light_energy = 3.2
	rim_l.omni_range = 4.0
	world_root.add_child(rim_l)

	var warm_fill := OmniLight3D.new()
	warm_fill.position = Vector3(0.85, -0.2, 0.65)
	warm_fill.light_color = NexusTheme.C_ORANGE
	warm_fill.light_energy = 1.6
	warm_fill.omni_range = 3.5
	world_root.add_child(warm_fill)

	_weapon_pivot = Node3D.new()
	_weapon_pivot.position = Vector3(0.02, 0.05, 0.0)
	_weapon_pivot.rotation = Vector3(deg_to_rad(8.0), _current_yaw, deg_to_rad(-8.0))
	world_root.add_child(_weapon_pivot)

	_weapon_ctrl = WeaponController.new()
	_weapon_pivot.add_child(_weapon_ctrl)
	var eq_id := str(StorageService.profile.get("primary_blaster", "pulse")) if StorageService else "pulse"
	_weapon_ctrl.load_blaster(eq_id, "", false)

	# Drag hint badge at bottom-right
	var eq_res := BlasterCatalog.get_blaster(eq_id)
	var drag_pill := PanelContainer.new()
	drag_pill.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	drag_pill.offset_left = -332; drag_pill.offset_right = -20
	drag_pill.offset_top = -62; drag_pill.offset_bottom = -18
	drag_pill.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.075, 0.125, 0.80), Color(0.0, 0.898, 0.937, 0.45), 1, 8))
	add_child(drag_pill)
	var dl := Label.new()
	dl.text = "%s EQUIPADO  •  ARRASTE PARA GIRAR 3D" % eq_res.display_name
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	dl.add_theme_font_size_override("font_size", 14)
	dl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	drag_pill.add_child(dl)

	# 3. Left Navigation Sidebar (Board 1 Panel 1 layout!)
	var side_margin := MarginContainer.new()
	side_margin.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	side_margin.offset_right = 394
	side_margin.add_theme_constant_override("margin_left", 24)
	side_margin.add_theme_constant_override("margin_right", 24)
	side_margin.add_theme_constant_override("margin_top", 22)
	side_margin.add_theme_constant_override("margin_bottom", 20)
	add_child(side_margin)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 12)
	side_margin.add_child(svb)

	# Iconic twin orange chevron + NEXUS AR stacked brand lockup
	var mark := TextureRect.new()
	mark.texture = load("res://assets/branding/nexus_mark.png")
	mark.custom_minimum_size = Vector2(76, 76)
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	svb.add_child(mark)

	var brand := RichTextLabel.new()
	brand.bbcode_enabled = true; brand.fit_content = true; brand.scroll_active = false; brand.autowrap_mode = TextServer.AUTOWRAP_OFF
	brand.add_theme_font_override("bold_font", NexusTheme.font_title())
	brand.add_theme_font_size_override("bold_font_size", 46)
	brand.text = "[b][color=#F5F8FC]NEXUS [/color][color=#FF650D]AR[/color][/b]"
	svb.add_child(brand)

	var sp_top := Control.new(); sp_top.custom_minimum_size = Vector2(0, 6); svb.add_child(sp_top)

	# Primary Orange CTA: CRIAR SALA >
	var btn_create := _make_menu_btn("CRIAR SALA", "res://assets/icons/icon_create_room.png", true)
	btn_create.pressed.connect(func(): AppState.go_to("create_room"))
	svb.add_child(btn_create)

	var btn_join := _make_menu_btn("ENTRAR NA SALA", "res://assets/icons/icon_join_room.png", false)
	btn_join.pressed.connect(func(): AppState.go_to("find_room"))
	svb.add_child(btn_join)

	var btn_train := _make_menu_btn("TREINAMENTO", "res://assets/icons/icon_training.png", false)
	btn_train.pressed.connect(func(): AppState.go_to("training"))
	svb.add_child(btn_train)

	var btn_arsenal := _make_menu_btn("ARSENAL", "res://assets/icons/icon_arsenal.png", false)
	btn_arsenal.pressed.connect(func(): AppState.go_to("arsenal"))
	svb.add_child(btn_arsenal)

	var sp_mid := Control.new(); sp_mid.size_flags_vertical = Control.SIZE_EXPAND_FILL; svb.add_child(sp_mid)

	# Secondary utility buttons: HISTÓRICO | CARTÕES | PERFIL
	var util_hb := HBoxContainer.new()
	util_hb.add_theme_constant_override("separation", 8)
	svb.add_child(util_hb)
	for item in [
		["HISTÓRICO", "res://assets/icons/icon_history.png", "history"],
		["CARTÕES", "res://assets/icons/icon_tag.png", "cards"],
		["PERFIL", "res://assets/icons/icon_profile.png", "profile"],
	]:
		var ub := Button.new()
		ub.text = str(item[0])
		ub.icon = load(str(item[1]))
		ub.expand_icon = true
		ub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ub.custom_minimum_size = Vector2(0, 44)
		NexusTheme.style_secondary_btn(ub, Color(0.0, 0.898, 0.937, 0.55))
		ub.add_theme_font_size_override("font_size", 14)
		var target := str(item[2])
		ub.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			AppState.go_to(target)
		)
		util_hb.add_child(ub)

	# Operator mini badge at sidebar bottom
	var nick := str(StorageService.profile.get("nickname", "OPERADOR")) if StorageService else "OPERADOR"
	var op_lbl := Label.new()
	op_lbl.text = "OPERADOR: %s  •  v%s" % [nick, AppState.APP_VERSION]
	op_lbl.add_theme_font_size_override("font_size", 13)
	op_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	svb.add_child(op_lbl)

	# 4. Top-Right Status Pill: FORTALEZA, CE | Real Wi-Fi LAN | Profile | Settings (Board 1 Panel 1!)
	var tr_panel := PanelContainer.new()
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.offset_left = -520; tr_panel.offset_right = -18
	tr_panel.offset_top = 14; tr_panel.offset_bottom = 60
	tr_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.075, 0.125, 0.88), Color(0.0, 0.898, 0.937, 0.5), 1, 8))
	add_child(tr_panel)

	var tr_hb := HBoxContainer.new()
	tr_hb.add_theme_constant_override("separation", 10)
	tr_panel.add_child(tr_hb)

	var loc_ic := TextureRect.new()
	loc_ic.texture = load("res://assets/icons/icon_location.png")
	loc_ic.custom_minimum_size = Vector2(18, 18)
	loc_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	loc_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	loc_ic.modulate = NexusTheme.C_CYAN
	tr_hb.add_child(loc_ic)

	var loc_lbl := Label.new()
	loc_lbl.text = "FORTALEZA, CE"
	loc_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	loc_lbl.add_theme_font_size_override("font_size", 15)
	tr_hb.add_child(loc_lbl)

	var div := Label.new(); div.text = "//"; div.add_theme_color_override("font_color", NexusTheme.C_GRAY); tr_hb.add_child(div)

	_wifi_icon = TextureRect.new()
	_wifi_icon.texture = load("res://assets/icons/icon_wifi.png")
	_wifi_icon.custom_minimum_size = Vector2(20, 20)
	_wifi_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wifi_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_hb.add_child(_wifi_icon)

	_wifi_lbl = Label.new()
	_wifi_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wifi_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	_wifi_lbl.add_theme_font_size_override("font_size", 14)
	tr_hb.add_child(_wifi_lbl)

	var p_btn := Button.new()
	p_btn.custom_minimum_size = Vector2(36, 34)
	p_btn.icon = load("res://assets/icons/icon_profile.png")
	p_btn.expand_icon = true; p_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NexusTheme.style_secondary_btn(p_btn)
	p_btn.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_click")
		AppState.go_to("profile")
	)
	tr_hb.add_child(p_btn)

	var s_btn := Button.new()
	s_btn.custom_minimum_size = Vector2(36, 34)
	s_btn.icon = load("res://assets/icons/icon_settings.png")
	s_btn.expand_icon = true; s_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NexusTheme.style_secondary_btn(s_btn)
	s_btn.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_click")
		AppState.go_to("settings")
	)
	tr_hb.add_child(s_btn)

	_refresh_wifi_status()

func _make_menu_btn(label_txt: String, icon_path: String, primary: bool) -> Button:
	var btn := Button.new()
	btn.text = "  %s   ›" % label_txt
	btn.icon = load(icon_path)
	btn.expand_icon = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, 62 if primary else 56)
	if primary:
		NexusTheme.style_primary_cta(btn, NexusTheme.C_ORANGE)
	else:
		NexusTheme.style_secondary_btn(btn, NexusTheme.C_CYAN)
	btn.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_confirm" if primary else "ui_click")
	)
	return btn

func _refresh_wifi_status() -> void:
	var wifi := AppState.get_local_wifi_info() if AppState else {"connected": false, "ip": "", "label": "OFFLINE"}
	var ok := bool(wifi.get("connected", false))
	var ip := str(wifi.get("ip", ""))
	_wifi_icon.modulate = NexusTheme.C_TURQUOISE if ok else NexusTheme.C_ORANGE
	_wifi_lbl.text = ("WI-FI %s" % ip) if ok else "SEM WI-FI (TREINO OK)"
	_wifi_lbl.add_theme_color_override("font_color", NexusTheme.C_TURQUOISE if ok else NexusTheme.C_ORANGE)

func _on_3d_showcase_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_dragging = (ev as InputEventMouseButton).pressed
		_last_drag_x = (ev as InputEventMouseButton).position.x
	elif ev is InputEventMouseMotion and _dragging:
		var dx := (ev as InputEventMouseMotion).position.x - _last_drag_x
		_last_drag_x = (ev as InputEventMouseMotion).position.x
		_target_yaw += dx * 0.012
	elif ev is InputEventScreenDrag:
		_target_yaw += (ev as InputEventScreenDrag).relative.x * 0.012

func _process(delta: float) -> void:
	_float_t += delta
	if _weapon_pivot:
		if not _dragging:
			_target_yaw += delta * 0.16
		_current_yaw = lerpf(_current_yaw, _target_yaw, minf(1.0, delta * 9.0))
		_weapon_pivot.rotation.y = _current_yaw
		var reduced := StorageService and bool(StorageService.settings.get("reduced_motion", false))
		_weapon_pivot.position.y = 0.05 + (0.0 if reduced else sin(_float_t * 1.8) * 0.016)
	_wifi_timer += delta
	if _wifi_timer >= 3.0:
		_wifi_timer = 0.0
		_refresh_wifi_status()
