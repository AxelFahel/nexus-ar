class_name MatchHUD
extends Control

signal fire_pressed()
signal fire_released()
signal reload_pressed()
signal swap_pressed(target_slot: int)
signal settings_pressed()
signal pause_pressed()
signal leave_confirmed()
signal spectator_toggled(active: bool)

var ar_overlay: ArOverlayCanvas
var is_training: bool = false
var hud_editor_active: bool = false
var bodycam_mode: bool = false

# Bodycam minimalist overlay refs
var _bodycam_stamp_box: VBoxContainer
var _bodycam_rec_dot: Label
var _bodycam_rec_lbl: Label
var _bodycam_unit_lbl: Label
var _bodycam_ammo_minimal: Label
var _bodycam_hp_minimal: Label
var _tc_wrap: HBoxContainer
var _tr_net_pill: PanelContainer
var _sb_btn: Button
var _cfg_btn: Button
var _bodycam_blink_t: float = 0.0

# Core layout refs
var _top_left_bar: PanelContainer
var _nick_lbl: Label
var _team_icon: TextureRect
var _team_score_left_panel: PanelContainer
var _team_score_left_lbl: Label
var _clock_lbl: Label
var _round_lbl: Label
var _team_score_right_panel: PanelContainer
var _team_score_right_lbl: Label
var _net_lbl: Label
var _wifi_icon: TextureRect
var _warning_banner: PanelContainer
var _warning_lbl: Label
var _caption_banner: PanelContainer
var _caption_lbl: Label
var _caption_timer: float = 0.0

# Bottom-left Health / Shield / Protection
var _health_panel: PanelContainer
var _hp_val_lbl: Label
var _hp_icon: TextureRect
var _hp_segments: Array[Panel] = []
var _shield_bar: ProgressBar
var _protection_pill: PanelContainer
var _protection_lbl: Label

# Bottom-right Ammo + Action Buttons
var _ammo_panel: PanelContainer
var _weapon_name_lbl: Label
var _ammo_val_lbl: Label
var _reserve_lbl: Label
var _fire_btn: Button
var _reload_btn: Button
var _swap_btn: Button

# Overlays (Damage, Elimination, Scoreboard, Pause, HUD Editor)
var _damage_rect: ColorRect
var _damage_mat: ShaderMaterial
var _damage_attacker_lbl: Label
var _damage_timer: float = 0.0
var _crit_pulse_t: float = 0.0
var _crit_sfx_timer: float = 0.0

var _elim_layer: Control
var _elim_desat_rect: ColorRect
var _elim_desat_mat: ShaderMaterial
var _elim_killer_lbl: Label
var _elim_countdown_lbl: Label
var _elim_spectator_btn: Button
var _elim_active: bool = false
var _spectator_mode: bool = false

var _scoreboard_overlay: Control
var _scoreboard_rows: VBoxContainer
var _pause_overlay: Control
var _pause_title_lbl: Label
var _hud_editor_panel: PanelContainer
var _exit_modal: Control

var _ammo_press_time: float = 0.0
var _ammo_holding: bool = false
var _hud_drag_target: Control = null
var _hud_drag_key: String = ""
var _hud_drag_start: Vector2 = Vector2.ZERO
var _hud_ctrl_start: Vector2 = Vector2.ZERO
var _selected_editor_key: String = "fire_btn"
var _editor_scale_slider: HSlider
var _editor_opacity_slider: HSlider

func _ready() -> void:
	theme = NexusTheme.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_hud()
	apply_hud_layout()
	if AudioService:
		AudioService.voice_caption_requested.connect(_on_voice_caption)
	if StorageService:
		StorageService.hud_layout_changed.connect(func(_l): apply_hud_layout())

func _build_hud() -> void:
	# 1. Desaturation backdrop for Elimination (z=5)
	_elim_desat_rect = ColorRect.new()
	_elim_desat_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_elim_desat_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_elim_desat_rect.visible = false
	_elim_desat_mat = ShaderMaterial.new()
	_elim_desat_mat.shader = load("res://effects/shaders/desaturate_eliminated.gdshader")
	_elim_desat_mat.set_shader_parameter("desat_amount", 0.0)
	_elim_desat_mat.set_shader_parameter("darken_amount", 0.0)
	_elim_desat_rect.material = _elim_desat_mat
	add_child(_elim_desat_rect)

	# 2. AR target discs + reticle + reload ring + floating popups canvas (z=10)
	ar_overlay = ArOverlayCanvas.new()
	ar_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ar_overlay)

	# 3. Coral damage edge vignette + digital shards (z=15)
	_damage_rect = ColorRect.new()
	_damage_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_damage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_mat = ShaderMaterial.new()
	_damage_mat.shader = load("res://effects/shaders/damage_vignette.gdshader")
	_damage_mat.set_shader_parameter("intensity", 0.0)
	_damage_rect.material = _damage_mat
	add_child(_damage_rect)

	_damage_attacker_lbl = Label.new()
	_damage_attacker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_attacker_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_damage_attacker_lbl.offset_left = -220; _damage_attacker_lbl.offset_right = 220
	_damage_attacker_lbl.offset_top = 74; _damage_attacker_lbl.offset_bottom = 108
	_damage_attacker_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	_damage_attacker_lbl.add_theme_font_size_override("font_size", 20)
	_damage_attacker_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.65, 1.0))
	_damage_attacker_lbl.visible = false
	add_child(_damage_attacker_lbl)

	# 4. Top-Left Brand + Nickname + Team symbol (matches Board 2 top-left)
	_top_left_bar = PanelContainer.new()
	_top_left_bar.position = Vector2(18, 14)
	_top_left_bar.custom_minimum_size = Vector2(270, 50)
	_top_left_bar.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.075, 0.125, 0.86), Color(0.0, 0.898, 0.937, 0.6), 2, 8))
	add_child(_top_left_bar)
	var tl_hb := HBoxContainer.new()
	tl_hb.add_theme_constant_override("separation", 8)
	_top_left_bar.add_child(tl_hb)
	var mk := TextureRect.new()
	mk.texture = load("res://assets/branding/nexus_mark.png")
	mk.custom_minimum_size = Vector2(28, 28)
	mk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tl_hb.add_child(mk)
	var b_lbl := RichTextLabel.new()
	b_lbl.bbcode_enabled = true; b_lbl.fit_content = true; b_lbl.scroll_active = false; b_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	b_lbl.add_theme_font_override("bold_font", NexusTheme.font_title())
	b_lbl.add_theme_font_size_override("bold_font_size", 18)
	b_lbl.text = "[b][color=#F5F8FC]NEXUS [/color][color=#FF650D]AR[/color][/b]"
	tl_hb.add_child(b_lbl)
	_team_icon = TextureRect.new()
	_team_icon.texture = load("res://assets/icons/icon_team_blue.png")
	_team_icon.custom_minimum_size = Vector2(22, 22)
	_team_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_team_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tl_hb.add_child(_team_icon)
	_nick_lbl = Label.new()
	_nick_lbl.text = "OPERADOR"
	_nick_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	_nick_lbl.add_theme_font_size_override("font_size", 16)
	_nick_lbl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	tl_hb.add_child(_nick_lbl)

	# 5. Top-Center Scoreboard & Match Timer (matches Board 2 top-center: 03 | 02:18 | 02)
	_tc_wrap = HBoxContainer.new()
	var tc_wrap := _tc_wrap
	tc_wrap.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	tc_wrap.offset_left = -168; tc_wrap.offset_right = 168
	tc_wrap.offset_top = 12; tc_wrap.offset_bottom = 68
	tc_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	tc_wrap.add_theme_constant_override("separation", 4)
	add_child(tc_wrap)

	_team_score_left_panel = PanelContainer.new()
	_team_score_left_panel.custom_minimum_size = Vector2(84, 50)
	_team_score_left_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.0, 0.56, 0.66, 0.90), NexusTheme.C_CYAN, 2, 8))
	tc_wrap.add_child(_team_score_left_panel)
	_team_score_left_lbl = Label.new()
	_team_score_left_lbl.text = "00"
	_team_score_left_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_team_score_left_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_team_score_left_lbl.add_theme_font_size_override("font_size", 28)
	_team_score_left_panel.add_child(_team_score_left_lbl)

	var clock_panel := PanelContainer.new()
	clock_panel.custom_minimum_size = Vector2(126, 52)
	clock_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.075, 0.125, 0.92), Color(0.7, 0.85, 0.92, 0.45), 2, 6))
	tc_wrap.add_child(clock_panel)
	var clk_vb := VBoxContainer.new()
	clk_vb.add_theme_constant_override("separation", -4)
	clock_panel.add_child(clk_vb)
	_clock_lbl = Label.new()
	_clock_lbl.text = "05:00"
	_clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_clock_lbl.add_theme_font_size_override("font_size", 26)
	clk_vb.add_child(_clock_lbl)
	_round_lbl = Label.new()
	_round_lbl.text = "RODADA 1"
	_round_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	_round_lbl.add_theme_font_size_override("font_size", 11)
	_round_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	clk_vb.add_child(_round_lbl)

	_team_score_right_panel = PanelContainer.new()
	_team_score_right_panel.custom_minimum_size = Vector2(84, 50)
	_team_score_right_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.84, 0.34, 0.05, 0.90), NexusTheme.C_ORANGE_BRIGHT, 2, 8))
	tc_wrap.add_child(_team_score_right_panel)
	_team_score_right_lbl = Label.new()
	_team_score_right_lbl.text = "00"
	_team_score_right_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_team_score_right_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_team_score_right_lbl.add_theme_font_size_override("font_size", 28)
	_team_score_right_panel.add_child(_team_score_right_lbl)

	# 6. Top-Right Network Latency + Scoreboard + Pause/Settings
	var tr_hb := HBoxContainer.new()
	tr_hb.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tr_hb.offset_left = -264; tr_hb.offset_right = -18
	tr_hb.offset_top = 14; tr_hb.offset_bottom = 62
	tr_hb.alignment = BoxContainer.ALIGNMENT_END
	tr_hb.add_theme_constant_override("separation", 8)
	add_child(tr_hb)

	_tr_net_pill = PanelContainer.new()
	var net_pill := _tr_net_pill
	net_pill.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.075, 0.125, 0.86), Color(0.0, 0.898, 0.937, 0.45), 1, 6))
	tr_hb.add_child(net_pill)
	var nh := HBoxContainer.new()
	nh.add_theme_constant_override("separation", 6)
	net_pill.add_child(nh)
	_wifi_icon = TextureRect.new()
	_wifi_icon.texture = load("res://assets/icons/icon_wifi.png")
	_wifi_icon.custom_minimum_size = Vector2(20, 20)
	_wifi_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wifi_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_wifi_icon.modulate = NexusTheme.C_TURQUOISE
	nh.add_child(_wifi_icon)
	_net_lbl = Label.new()
	_net_lbl.text = "LAN 0ms"
	_net_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_net_lbl.add_theme_font_size_override("font_size", 16)
	nh.add_child(_net_lbl)

	_sb_btn = Button.new()
	_sb_btn.custom_minimum_size = Vector2(44, 44)
	_sb_btn.icon = load("res://assets/icons/icon_scoreboard.png")
	_sb_btn.expand_icon = true; _sb_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NexusTheme.style_secondary_btn(_sb_btn)
	_sb_btn.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_click")
		toggle_scoreboard()
	)
	tr_hb.add_child(_sb_btn)

	_cfg_btn = Button.new()
	_cfg_btn.custom_minimum_size = Vector2(44, 44)
	_cfg_btn.icon = load("res://assets/icons/icon_settings.png")
	_cfg_btn.expand_icon = true; _cfg_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NexusTheme.style_secondary_btn(_cfg_btn)
	_cfg_btn.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_click")
		open_pause_menu()
		settings_pressed.emit()
	)
	tr_hb.add_child(_cfg_btn)

	# Network / Marker status warning banner (below clock)
	_warning_banner = PanelContainer.new()
	_warning_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_warning_banner.offset_left = -240; _warning_banner.offset_right = 240
	_warning_banner.offset_top = 74; _warning_banner.offset_bottom = 110
	_warning_banner.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.32, 0.08, 0.06, 0.90), NexusTheme.C_ORANGE, 1, 6))
	_warning_banner.visible = false
	add_child(_warning_banner)
	_warning_lbl = Label.new()
	_warning_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warning_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	_warning_lbl.add_theme_font_size_override("font_size", 15)
	_warning_banner.add_child(_warning_lbl)

	# Visual accessibility voice caption banner
	_caption_banner = PanelContainer.new()
	_caption_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption_banner.offset_left = -210; _caption_banner.offset_right = 210
	_caption_banner.offset_top = -126; _caption_banner.offset_bottom = -92
	_caption_banner.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.075, 0.125, 0.88), NexusTheme.C_CYAN, 1, 6))
	_caption_banner.visible = false
	add_child(_caption_banner)
	_caption_lbl = Label.new()
	_caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_lbl.add_theme_font_override("font", NexusTheme.font_title())
	_caption_lbl.add_theme_font_size_override("font_size", 18)
	_caption_lbl.add_theme_color_override("font_color", NexusTheme.C_TURQUOISE)
	_caption_banner.add_child(_caption_lbl)

	# 7. Bottom-Left Segmented Health + Shield + Protection (matches Board 2 bottom-left: + 100 PV [8 segs])
	_health_panel = PanelContainer.new()
	_health_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_health_panel.offset_left = 20; _health_panel.offset_right = 310
	_health_panel.offset_top = -104; _health_panel.offset_bottom = -20
	_health_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.075, 0.125, 0.88), NexusTheme.C_CYAN, 2, 10))
	add_child(_health_panel)
	var hp_vb := VBoxContainer.new()
	hp_vb.add_theme_constant_override("separation", 5)
	_health_panel.add_child(hp_vb)

	var hp_top := HBoxContainer.new()
	hp_top.add_theme_constant_override("separation", 10)
	hp_vb.add_child(hp_top)
	_hp_icon = TextureRect.new()
	_hp_icon.texture = load("res://assets/icons/icon_health.png")
	_hp_icon.custom_minimum_size = Vector2(24, 24)
	_hp_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hp_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hp_icon.modulate = NexusTheme.C_TURQUOISE
	hp_top.add_child(_hp_icon)
	_hp_val_lbl = Label.new()
	_hp_val_lbl.text = "100 PV"
	_hp_val_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_hp_val_lbl.add_theme_font_size_override("font_size", 28)
	hp_top.add_child(_hp_val_lbl)

	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hp_top.add_child(sp)
	_protection_pill = PanelContainer.new()
	_protection_pill.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.0, 0.42, 0.45, 0.9), NexusTheme.C_TURQUOISE, 1, 6))
	_protection_pill.visible = false
	hp_top.add_child(_protection_pill)
	_protection_lbl = Label.new()
	_protection_lbl.text = "ESC 2,0 s"
	_protection_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_protection_lbl.add_theme_font_size_override("font_size", 14)
	_protection_pill.add_child(_protection_lbl)

	var seg_hb := HBoxContainer.new()
	seg_hb.add_theme_constant_override("separation", 5)
	hp_vb.add_child(seg_hb)
	_hp_segments.clear()
	for _i in range(8):
		var s := Panel.new()
		s.custom_minimum_size = Vector2(22, 14)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_TURQUOISE, NexusTheme.C_WHITE, 1, 2))
		seg_hb.add_child(s)
		_hp_segments.append(s)

	_shield_bar = ProgressBar.new()
	_shield_bar.custom_minimum_size = Vector2(0, 8)
	_shield_bar.show_percentage = false
	_shield_bar.max_value = 100
	_shield_bar.value = 0
	_shield_bar.visible = false
	hp_vb.add_child(_shield_bar)

	# 8. Bottom-Right Ammo & Weapon Swap Indicator (matches Board 2: III PULSE 24/24)
	_ammo_panel = PanelContainer.new()
	_ammo_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo_panel.offset_left = -286; _ammo_panel.offset_right = -20
	_ammo_panel.offset_top = -94; _ammo_panel.offset_bottom = -20
	_ammo_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.075, 0.125, 0.90), NexusTheme.C_CYAN, 2, 10))
	_ammo_panel.gui_input.connect(_on_ammo_panel_input)
	add_child(_ammo_panel)
	var am_hb := HBoxContainer.new()
	am_hb.add_theme_constant_override("separation", 10)
	_ammo_panel.add_child(am_hb)
	var am_ic := TextureRect.new()
	am_ic.texture = load("res://assets/icons/icon_ammo.png")
	am_ic.custom_minimum_size = Vector2(30, 36)
	am_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	am_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	am_ic.modulate = NexusTheme.C_CYAN
	am_hb.add_child(am_ic)
	var am_vb := VBoxContainer.new()
	am_vb.add_theme_constant_override("separation", -4)
	am_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	am_hb.add_child(am_vb)
	var top_w := HBoxContainer.new()
	am_vb.add_child(top_w)
	_weapon_name_lbl = Label.new()
	_weapon_name_lbl.text = "PULSE"
	_weapon_name_lbl.add_theme_font_override("font", NexusTheme.font_title())
	_weapon_name_lbl.add_theme_font_size_override("font_size", 18)
	_weapon_name_lbl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	top_w.add_child(_weapon_name_lbl)
	var wsp := Control.new(); wsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top_w.add_child(wsp)
	_reserve_lbl = Label.new()
	_reserve_lbl.text = "∞"
	_reserve_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_reserve_lbl.add_theme_font_size_override("font_size", 18)
	_reserve_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	top_w.add_child(_reserve_lbl)
	_ammo_val_lbl = Label.new()
	_ammo_val_lbl.text = "24/24"
	_ammo_val_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_ammo_val_lbl.add_theme_font_size_override("font_size", 32)
	am_vb.add_child(_ammo_val_lbl)

	# 9. Multi-touch Circular FIRE (orange), RELOAD (cyan), and SWAP buttons on right edge (Board 2!)
	_fire_btn = _make_round_action_btn("res://assets/icons/icon_fire.png", NexusTheme.C_ORANGE, 94)
	_fire_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_fire_btn.offset_left = -118; _fire_btn.offset_right = -24
	_fire_btn.offset_top = -318; _fire_btn.offset_bottom = -224
	_fire_btn.button_down.connect(func():
		if not hud_editor_active: fire_pressed.emit()
	)
	_fire_btn.button_up.connect(func():
		if not hud_editor_active: fire_released.emit()
	)
	_fire_btn.focus_exited.connect(func(): fire_released.emit())
	add_child(_fire_btn)

	_reload_btn = _make_round_action_btn("res://assets/icons/icon_reload.png", NexusTheme.C_CYAN, 74)
	_reload_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_reload_btn.offset_left = -108; _reload_btn.offset_right = -34
	_reload_btn.offset_top = -208; _reload_btn.offset_bottom = -134
	_reload_btn.pressed.connect(func():
		if not hud_editor_active: reload_pressed.emit()
	)
	add_child(_reload_btn)

	_swap_btn = _make_round_action_btn("res://assets/icons/icon_swap.png", NexusTheme.C_TURQUOISE, 56)
	_swap_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_swap_btn.offset_left = -208; _swap_btn.offset_right = -152
	_swap_btn.offset_top = -172; _swap_btn.offset_bottom = -116
	_swap_btn.pressed.connect(func():
		if not hud_editor_active: swap_pressed.emit(-1)
	)
	add_child(_swap_btn)

	# Wire drag-editing on all editable HUD controls
	for pair in [
		["fire_btn", _fire_btn], ["reload_btn", _reload_btn], ["swap_btn", _swap_btn],
		["health_panel", _health_panel], ["ammo_panel", _ammo_panel],
	]:
		var key: String = pair[0]
		var ctrl: Control = pair[1]
		ctrl.gui_input.connect(func(ev: InputEvent): _on_editable_control_input(ev, key, ctrl))

	_build_elimination_overlay()
	_build_scoreboard_overlay()
	_build_pause_overlay()
	_build_hud_editor_panel()
	_build_bodycam_minimal_overlay()

func _build_bodycam_minimal_overlay() -> void:
	# Authentic AXON / Tactical Bodycam timestamp & unit watermark (top-right, just below minimal menu icons)
	_bodycam_stamp_box = VBoxContainer.new()
	_bodycam_stamp_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_bodycam_stamp_box.offset_left = -430; _bodycam_stamp_box.offset_right = -126
	_bodycam_stamp_box.offset_top = 14; _bodycam_stamp_box.offset_bottom = 70
	_bodycam_stamp_box.add_theme_constant_override("separation", -2)
	_bodycam_stamp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bodycam_stamp_box.visible = false
	add_child(_bodycam_stamp_box)

	var rec_row := HBoxContainer.new()
	rec_row.alignment = BoxContainer.ALIGNMENT_END
	rec_row.add_theme_constant_override("separation", 6)
	rec_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bodycam_stamp_box.add_child(rec_row)

	_bodycam_rec_dot = Label.new()
	_bodycam_rec_dot.text = "●"
	_bodycam_rec_dot.add_theme_font_override("font", NexusTheme.font_numbers())
	_bodycam_rec_dot.add_theme_font_size_override("font_size", 20)
	_bodycam_rec_dot.add_theme_color_override("font_color", Color(0.95, 0.18, 0.15, 0.96))
	_bodycam_rec_dot.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_bodycam_rec_dot.add_theme_constant_override("shadow_offset_x", 1)
	_bodycam_rec_dot.add_theme_constant_override("shadow_offset_y", 1)
	rec_row.add_child(_bodycam_rec_dot)

	_bodycam_rec_lbl = Label.new()
	_bodycam_rec_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bodycam_rec_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_bodycam_rec_lbl.add_theme_font_size_override("font_size", 22)
	_bodycam_rec_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.97, 0.92))
	_bodycam_rec_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_bodycam_rec_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_bodycam_rec_lbl.add_theme_constant_override("shadow_offset_y", 1)
	rec_row.add_child(_bodycam_rec_lbl)

	_bodycam_unit_lbl = Label.new()
	_bodycam_unit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bodycam_unit_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_bodycam_unit_lbl.add_theme_font_size_override("font_size", 16)
	_bodycam_unit_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.90, 0.78))
	_bodycam_unit_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_bodycam_unit_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_bodycam_unit_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_bodycam_stamp_box.add_child(_bodycam_unit_lbl)

	# Ultra-minimal bottom telemetry readouts (bare translucent white typography, zero neon chrome)
	_bodycam_hp_minimal = Label.new()
	_bodycam_hp_minimal.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_bodycam_hp_minimal.offset_left = 24; _bodycam_hp_minimal.offset_right = 240
	_bodycam_hp_minimal.offset_top = -52; _bodycam_hp_minimal.offset_bottom = -18
	_bodycam_hp_minimal.add_theme_font_override("font", NexusTheme.font_numbers())
	_bodycam_hp_minimal.add_theme_font_size_override("font_size", 24)
	_bodycam_hp_minimal.add_theme_color_override("font_color", Color(0.94, 0.96, 0.97, 0.78))
	_bodycam_hp_minimal.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_bodycam_hp_minimal.add_theme_constant_override("shadow_offset_x", 1)
	_bodycam_hp_minimal.add_theme_constant_override("shadow_offset_y", 1)
	_bodycam_hp_minimal.visible = false
	add_child(_bodycam_hp_minimal)

	_bodycam_ammo_minimal = Label.new()
	_bodycam_ammo_minimal.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_bodycam_ammo_minimal.offset_left = -260; _bodycam_ammo_minimal.offset_right = -24
	_bodycam_ammo_minimal.offset_top = -52; _bodycam_ammo_minimal.offset_bottom = -18
	_bodycam_ammo_minimal.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bodycam_ammo_minimal.add_theme_font_override("font", NexusTheme.font_numbers())
	_bodycam_ammo_minimal.add_theme_font_size_override("font_size", 24)
	_bodycam_ammo_minimal.add_theme_color_override("font_color", Color(0.94, 0.96, 0.97, 0.78))
	_bodycam_ammo_minimal.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_bodycam_ammo_minimal.add_theme_constant_override("shadow_offset_x", 1)
	_bodycam_ammo_minimal.add_theme_constant_override("shadow_offset_y", 1)
	_bodycam_ammo_minimal.visible = false
	add_child(_bodycam_ammo_minimal)

func set_bodycam_mode(enabled: bool) -> void:
	bodycam_mode = enabled
	if ar_overlay:
		ar_overlay.bodycam_minimal_mode = enabled
	_top_left_bar.visible = not enabled
	_tc_wrap.visible = not enabled
	_tr_net_pill.visible = not enabled
	_health_panel.visible = not enabled
	_ammo_panel.visible = not enabled
	_bodycam_stamp_box.visible = enabled
	_bodycam_hp_minimal.visible = enabled
	_bodycam_ammo_minimal.visible = enabled

	# Restyle multi-touch & top-right buttons + voice caption banner: ultra-clean monochrome hairlines in Bodycam vs neon in Classic
	if enabled:
		_restyle_round_btn(_fire_btn, Color(0.92, 0.94, 0.96, 0.55), Color(0.04, 0.05, 0.06, 0.34), 94)
		_restyle_round_btn(_reload_btn, Color(0.92, 0.94, 0.96, 0.45), Color(0.04, 0.05, 0.06, 0.30), 74)
		_restyle_round_btn(_swap_btn, Color(0.92, 0.94, 0.96, 0.40), Color(0.04, 0.05, 0.06, 0.28), 56)
		var min_btn_sb := NexusTheme.make_panel_style(Color(0.05, 0.06, 0.07, 0.46), Color(0.88, 0.90, 0.92, 0.42), 1, 6)
		for b in [_sb_btn, _cfg_btn]:
			if b:
				b.add_theme_stylebox_override("normal", min_btn_sb)
				b.add_theme_stylebox_override("hover", NexusTheme.make_panel_style(Color(0.14, 0.16, 0.18, 0.65), Color.WHITE, 1, 6))
				b.add_theme_stylebox_override("pressed", NexusTheme.make_panel_style(Color(0.24, 0.26, 0.28, 0.75), Color.WHITE, 1, 6))
		if _caption_banner:
			_caption_banner.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.04, 0.05, 0.06, 0.58), Color(0.88, 0.90, 0.92, 0.32), 1, 4))
		if _caption_lbl:
			_caption_lbl.add_theme_color_override("font_color", Color(0.93, 0.95, 0.96, 0.92))
	else:
		_restyle_round_btn(_fire_btn, NexusTheme.C_ORANGE, Color(NexusTheme.C_ORANGE.r * 0.25, NexusTheme.C_ORANGE.g * 0.25, NexusTheme.C_ORANGE.b * 0.25, 0.72), 94, 10)
		_restyle_round_btn(_reload_btn, NexusTheme.C_CYAN, Color(NexusTheme.C_CYAN.r * 0.25, NexusTheme.C_CYAN.g * 0.25, NexusTheme.C_CYAN.b * 0.25, 0.72), 74, 10)
		_restyle_round_btn(_swap_btn, NexusTheme.C_TURQUOISE, Color(NexusTheme.C_TURQUOISE.r * 0.25, NexusTheme.C_TURQUOISE.g * 0.25, NexusTheme.C_TURQUOISE.b * 0.25, 0.72), 56, 10)
		for b in [_sb_btn, _cfg_btn]:
			if b:
				NexusTheme.style_secondary_btn(b)
		if _caption_banner:
			_caption_banner.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.025, 0.075, 0.125, 0.88), NexusTheme.C_CYAN, 1, 6))
		if _caption_lbl:
			_caption_lbl.add_theme_color_override("font_color", NexusTheme.C_TURQUOISE)

func _restyle_round_btn(btn: Button, border_col: Color, bg_col: Color, diameter: int, glow: int = 0) -> void:
	var rad := int(diameter / 2)
	var mk := func(bg: Color, border: Color, bw: int, gl: int) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg; sb.border_color = border
		sb.border_width_left = bw; sb.border_width_right = bw; sb.border_width_top = bw; sb.border_width_bottom = bw
		sb.corner_radius_top_left = rad; sb.corner_radius_top_right = rad
		sb.corner_radius_bottom_left = rad; sb.corner_radius_bottom_right = rad
		sb.corner_detail = 12
		sb.content_margin_left = 14; sb.content_margin_right = 14; sb.content_margin_top = 14; sb.content_margin_bottom = 14
		if gl > 0:
			sb.shadow_color = Color(border.r, border.g, border.b, 0.45); sb.shadow_size = gl
		return sb
	btn.add_theme_stylebox_override("normal", mk.call(bg_col, border_col, 2 if glow == 0 else 3, glow))
	btn.add_theme_stylebox_override("hover", mk.call(bg_col.lightened(0.12), Color.WHITE, 2 if glow == 0 else 3, glow))
	btn.add_theme_stylebox_override("pressed", mk.call(Color(0.85, 0.88, 0.90, 0.42), Color.WHITE, 3, glow))

func _make_round_action_btn(icon_path: String, col: Color, diameter: int) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(diameter, diameter)
	btn.icon = load(icon_path)
	btn.expand_icon = true
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	var rad := int(diameter / 2)
	var mk := func(bg: Color, border: Color, bw: int, glow: int) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.border_width_left = bw; sb.border_width_right = bw; sb.border_width_top = bw; sb.border_width_bottom = bw
		sb.corner_radius_top_left = rad; sb.corner_radius_top_right = rad
		sb.corner_radius_bottom_left = rad; sb.corner_radius_bottom_right = rad
		sb.corner_detail = 12
		sb.content_margin_left = 14; sb.content_margin_right = 14; sb.content_margin_top = 14; sb.content_margin_bottom = 14
		if glow > 0:
			sb.shadow_color = Color(border.r, border.g, border.b, 0.45)
			sb.shadow_size = glow
		return sb
	btn.add_theme_stylebox_override("normal", mk.call(Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.72), col, 3, 10))
	btn.add_theme_stylebox_override("hover", mk.call(Color(col.r * 0.38, col.g * 0.38, col.b * 0.38, 0.85), col.lightened(0.25), 3, 14))
	btn.add_theme_stylebox_override("pressed", mk.call(Color(col.r * 0.65, col.g * 0.65, col.b * 0.65, 0.92), NexusTheme.C_WHITE, 4, 18))
	return btn

func _build_elimination_overlay() -> void:
	# Matches Board 2 Panel 4: Cracked coral hex >> emblem, bold ELIMINADO, Retorno em 3 s, VER PLACAR + ESPECTADOR!
	_elim_layer = Control.new()
	_elim_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_elim_layer.visible = false
	add_child(_elim_layer)

	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_elim_layer.add_child(cc)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	cc.add_child(vb)

	var emb := TextureRect.new()
	emb.texture = load("res://assets/icons/icon_eliminated_emblem.png")
	emb.custom_minimum_size = Vector2(156, 156)
	emb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(emb)

	var title := Label.new()
	title.text = "ELIMINADO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", NexusTheme.font_title())
	title.add_theme_font_size_override("font_size", 62)
	title.add_theme_color_override("font_color", NexusTheme.C_WHITE)
	title.add_theme_color_override("font_shadow_color", NexusTheme.C_RED)
	title.add_theme_constant_override("shadow_offset_y", 3)
	vb.add_child(title)

	_elim_killer_lbl = Label.new()
	_elim_killer_lbl.text = "Eliminado por OPERADOR • PULSE"
	_elim_killer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_elim_killer_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	_elim_killer_lbl.add_theme_font_size_override("font_size", 20)
	_elim_killer_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.62))
	vb.add_child(_elim_killer_lbl)

	_elim_countdown_lbl = Label.new()
	_elim_countdown_lbl.text = "Retorno em 3 s"
	_elim_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_elim_countdown_lbl.add_theme_font_override("font", NexusTheme.font_title())
	_elim_countdown_lbl.add_theme_font_size_override("font_size", 32)
	_elim_countdown_lbl.add_theme_color_override("font_color", NexusTheme.C_ORANGE_BRIGHT)
	vb.add_child(_elim_countdown_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vb.add_child(btn_row)

	var view_sb := Button.new()
	view_sb.text = "VER PLACAR"
	view_sb.custom_minimum_size = Vector2(220, 52)
	NexusTheme.style_primary_cta(view_sb, NexusTheme.C_TURQUOISE)
	view_sb.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_click")
		toggle_scoreboard()
	)
	btn_row.add_child(view_sb)

	_elim_spectator_btn = Button.new()
	_elim_spectator_btn.text = "ESPECTADOR"
	_elim_spectator_btn.custom_minimum_size = Vector2(180, 52)
	NexusTheme.style_secondary_btn(_elim_spectator_btn, NexusTheme.C_CYAN)
	_elim_spectator_btn.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_click")
		_spectator_mode = not _spectator_mode
		_elim_spectator_btn.text = "VOLTAR À TELA" if _spectator_mode else "ESPECTADOR"
		spectator_toggled.emit(_spectator_mode)
		_scoreboard_overlay.visible = _spectator_mode
	)
	btn_row.add_child(_elim_spectator_btn)

func _build_scoreboard_overlay() -> void:
	_scoreboard_overlay = ColorRect.new()
	_scoreboard_overlay.color = Color(0.015, 0.045, 0.08, 0.78)
	_scoreboard_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scoreboard_overlay.visible = false
	add_child(_scoreboard_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scoreboard_overlay.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(980, 480)
	card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.03, 0.09, 0.145, 0.94), NexusTheme.C_CYAN, 2, 12))
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var ttl := Label.new()
	ttl.text = "PLACAR DA PARTIDA"
	ttl.add_theme_font_override("font", NexusTheme.font_title())
	ttl.add_theme_font_size_override("font_size", 26)
	ttl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	hdr.add_child(ttl)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hdr.add_child(sp)
	var close_b := Button.new()
	close_b.text = "FECHAR"
	close_b.custom_minimum_size = Vector2(120, 40)
	NexusTheme.style_secondary_btn(close_b)
	close_b.pressed.connect(func(): _scoreboard_overlay.visible = false)
	hdr.add_child(close_b)

	# Column header
	var col_hdr := HBoxContainer.new()
	for pair in [["#", 38], ["JOGADOR", 220], ["EQUIPE", 120], ["PONTOS", 95], ["ELIM", 70], ["ASSIS", 70], ["SOFR", 70], ["PREC.", 85], ["PING", 70]]:
		var l := Label.new()
		l.text = str(pair[0])
		l.custom_minimum_size = Vector2(int(pair[1]), 0)
		l.add_theme_font_override("font", NexusTheme.font_ui_bold())
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_color_override("font_color", NexusTheme.C_GRAY)
		col_hdr.add_child(l)
	vb.add_child(col_hdr)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)
	_scoreboard_rows = VBoxContainer.new()
	_scoreboard_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scoreboard_rows.add_theme_constant_override("separation", 6)
	sc.add_child(_scoreboard_rows)

func _build_pause_overlay() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.color = Color(0.015, 0.04, 0.075, 0.80)
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false
	add_child(_pause_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 390)
	card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.035, 0.095, 0.155, 0.96), NexusTheme.C_CYAN, 2, 12))
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_pause_title_lbl = Label.new()
	_pause_title_lbl.text = "MENU DA PARTIDA"
	_pause_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_title_lbl.add_theme_font_override("font", NexusTheme.font_title())
	_pause_title_lbl.add_theme_font_size_override("font_size", 26)
	_pause_title_lbl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	vb.add_child(_pause_title_lbl)

	var note := Label.new()
	note.text = "Abrir este painel não pausa outros jogadores na rede."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	note.add_theme_font_size_override("font_size", 15)
	vb.add_child(note)

	var resume_btn := Button.new()
	resume_btn.text = "CONTINUAR"
	resume_btn.custom_minimum_size = Vector2(0, 48)
	NexusTheme.style_primary_cta(resume_btn, NexusTheme.C_TURQUOISE)
	resume_btn.pressed.connect(func():
		_pause_overlay.visible = false
		if is_training:
			pause_pressed.emit()
	)
	vb.add_child(resume_btn)

	var host_pause_btn := Button.new()
	host_pause_btn.name = "HostPauseBtn"
	host_pause_btn.text = "PAUSAR PARTIDA (ANFITRIÃO)"
	host_pause_btn.custom_minimum_size = Vector2(0, 46)
	NexusTheme.style_secondary_btn(host_pause_btn, NexusTheme.C_ORANGE)
	host_pause_btn.pressed.connect(func(): pause_pressed.emit())
	vb.add_child(host_pause_btn)

	var edit_hud_btn := Button.new()
	edit_hud_btn.text = "EDITAR POSIÇÃO DOS CONTROLES (HUD)"
	edit_hud_btn.custom_minimum_size = Vector2(0, 46)
	NexusTheme.style_secondary_btn(edit_hud_btn)
	edit_hud_btn.pressed.connect(func():
		_pause_overlay.visible = false
		set_hud_editor_active(true)
	)
	vb.add_child(edit_hud_btn)

	var leave_btn := Button.new()
	leave_btn.text = "SAIR DA PARTIDA"
	leave_btn.custom_minimum_size = Vector2(0, 48)
	NexusTheme.style_secondary_btn(leave_btn, NexusTheme.C_RED)
	leave_btn.pressed.connect(func():
		_pause_overlay.visible = false
		show_exit_confirmation()
	)
	vb.add_child(leave_btn)

func _build_hud_editor_panel() -> void:
	_hud_editor_panel = PanelContainer.new()
	_hud_editor_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hud_editor_panel.offset_left = -330; _hud_editor_panel.offset_right = 330
	_hud_editor_panel.offset_top = 80; _hud_editor_panel.offset_bottom = 264
	_hud_editor_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.03, 0.085, 0.14, 0.96), NexusTheme.C_ORANGE, 2, 10))
	_hud_editor_panel.visible = false
	add_child(_hud_editor_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_hud_editor_panel.add_child(vb)

	var ttl := Label.new()
	ttl.text = "EDITOR DE HUD — ARRASTE OS CONTROLES E AJUSTE ABAIXO"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.add_theme_font_override("font", NexusTheme.font_title())
	ttl.add_theme_font_size_override("font_size", 18)
	ttl.add_theme_color_override("font_color", NexusTheme.C_ORANGE)
	vb.add_child(ttl)

	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 12)
	vb.add_child(srow)
	var sl1 := Label.new(); sl1.text = "Tamanho:"; srow.add_child(sl1)
	_editor_scale_slider = HSlider.new(); _editor_scale_slider.min_value = 0.7; _editor_scale_slider.max_value = 1.4; _editor_scale_slider.step = 0.05; _editor_scale_slider.value = 1.0
	_editor_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_scale_slider.value_changed.connect(func(v: float):
		if StorageService:
			StorageService.hud_layout["controls"][_selected_editor_key]["scale"] = v
			apply_hud_layout()
	)
	srow.add_child(_editor_scale_slider)

	var sl2 := Label.new(); sl2.text = "Opacidade:"; srow.add_child(sl2)
	_editor_opacity_slider = HSlider.new(); _editor_opacity_slider.min_value = 0.35; _editor_opacity_slider.max_value = 1.0; _editor_opacity_slider.step = 0.05; _editor_opacity_slider.value = 0.92
	_editor_opacity_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_opacity_slider.value_changed.connect(func(v: float):
		if StorageService:
			StorageService.hud_layout["controls"][_selected_editor_key]["opacity"] = v
			apply_hud_layout()
	)
	srow.add_child(_editor_opacity_slider)

	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 10)
	vb.add_child(brow)

	var lh_btn := Button.new()
	lh_btn.text = "MODO CANHOTO"
	NexusTheme.style_secondary_btn(lh_btn)
	lh_btn.pressed.connect(func():
		if StorageService:
			var cur := bool(StorageService.hud_layout.get("left_handed", false))
			StorageService.hud_layout["left_handed"] = not cur
			StorageService.settings["left_handed"] = not cur
			apply_hud_layout()
	)
	brow.add_child(lh_btn)

	var reset_btn := Button.new()
	reset_btn.text = "RESTAURAR PADRÃO"
	NexusTheme.style_secondary_btn(reset_btn, NexusTheme.C_GRAY)
	reset_btn.pressed.connect(func():
		if StorageService:
			StorageService.reset_hud_layout()
			apply_hud_layout()
	)
	brow.add_child(reset_btn)

	var save_btn := Button.new()
	save_btn.text = "SALVAR HUD"
	NexusTheme.style_primary_cta(save_btn, NexusTheme.C_TURQUOISE)
	save_btn.pressed.connect(func():
		if StorageService:
			StorageService.save_hud_layout()
			StorageService.save_settings()
		set_hud_editor_active(false)
	)
	brow.add_child(save_btn)

func set_hud_editor_active(on: bool) -> void:
	hud_editor_active = on
	_hud_editor_panel.visible = on

func apply_hud_layout() -> void:
	if not StorageService:
		return
	var layout: Dictionary = StorageService.hud_layout
	var lh := bool(layout.get("left_handed", StorageService.settings.get("left_handed", false)))
	var g_op := float(StorageService.settings.get("hud_opacity", 0.92))
	var g_sc := float(StorageService.settings.get("button_scale", 1.0))
	var ctrls: Dictionary = layout.get("controls", {})

	# Left-handed layout flips combat buttons to left side & health to right side cleanly
	if lh:
		_health_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_health_panel.offset_left = -310; _health_panel.offset_right = -20
		_health_panel.offset_top = -104; _health_panel.offset_bottom = -20
		_ammo_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_ammo_panel.offset_left = 20; _ammo_panel.offset_right = 286
		_ammo_panel.offset_top = -94; _ammo_panel.offset_bottom = -20
		_fire_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_fire_btn.offset_left = 24; _fire_btn.offset_right = 118
		_fire_btn.offset_top = -318; _fire_btn.offset_bottom = -224
		_reload_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_reload_btn.offset_left = 34; _reload_btn.offset_right = 108
		_reload_btn.offset_top = -208; _reload_btn.offset_bottom = -134
		_swap_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_swap_btn.offset_left = 148; _swap_btn.offset_right = 204
		_swap_btn.offset_top = -172; _swap_btn.offset_bottom = -116
	else:
		_health_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_health_panel.offset_left = 20; _health_panel.offset_right = 310
		_health_panel.offset_top = -104; _health_panel.offset_bottom = -20
		_ammo_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_ammo_panel.offset_left = -286; _ammo_panel.offset_right = -20
		_ammo_panel.offset_top = -94; _ammo_panel.offset_bottom = -20
		_fire_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_fire_btn.offset_left = -118; _fire_btn.offset_right = -24
		_fire_btn.offset_top = -318; _fire_btn.offset_bottom = -224
		_reload_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_reload_btn.offset_left = -108; _reload_btn.offset_right = -34
		_reload_btn.offset_top = -208; _reload_btn.offset_bottom = -134
		_swap_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_swap_btn.offset_left = -208; _swap_btn.offset_right = -152
		_swap_btn.offset_top = -172; _swap_btn.offset_bottom = -116

	var map := {
		"fire_btn": _fire_btn, "reload_btn": _reload_btn, "swap_btn": _swap_btn,
		"health_panel": _health_panel, "ammo_panel": _ammo_panel,
	}
	for k in map.keys():
		var c: Control = map[k]
		var cfg: Dictionary = ctrls.get(k, {})
		var off: Array = cfg.get("offset", [0.0, 0.0])
		var sc := float(cfg.get("scale", 1.0)) * g_sc
		var op := clampf(float(cfg.get("opacity", 0.95)) * g_op, 0.3, 1.0)
		c.offset_left += float(off[0]); c.offset_right += float(off[0])
		c.offset_top += float(off[1]); c.offset_bottom += float(off[1])
		c.scale = Vector2(sc, sc)
		c.modulate.a = op

func _on_editable_control_input(ev: InputEvent, key: String, ctrl: Control) -> void:
	if not hud_editor_active:
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := ev as InputEventMouseButton
		if mb.pressed:
			_selected_editor_key = key
			_hud_drag_target = ctrl
			_hud_drag_key = key
			_hud_drag_start = mb.global_position
			var cfg: Dictionary = StorageService.hud_layout["controls"].get(key, {})
			var off: Array = cfg.get("offset", [0.0, 0.0])
			_hud_ctrl_start = Vector2(float(off[0]), float(off[1]))
			_editor_scale_slider.set_value_no_signal(float(cfg.get("scale", 1.0)))
			_editor_opacity_slider.set_value_no_signal(float(cfg.get("opacity", 0.95)))
		else:
			_hud_drag_target = null
	elif ev is InputEventMouseMotion and _hud_drag_target == ctrl:
		var delta_pos := (ev as InputEventMouseMotion).global_position - _hud_drag_start
		var next_off := _hud_ctrl_start + delta_pos
		StorageService.hud_layout["controls"][_hud_drag_key]["offset"] = [clampf(next_off.x, -300.0, 300.0), clampf(next_off.y, -240.0, 240.0)]
		apply_hud_layout()

func _on_ammo_panel_input(ev: InputEvent) -> void:
	if hud_editor_active:
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := ev as InputEventMouseButton
		if mb.pressed:
			_ammo_holding = true
			_ammo_press_time = 0.0
		else:
			if ar_overlay.radial_open:
				var chosen := ar_overlay.radial_hover_slot
				ar_overlay.radial_open = false
				if chosen >= 0:
					swap_pressed.emit(chosen)
			elif _ammo_holding and _ammo_press_time < 0.32:
				swap_pressed.emit(-1)
			_ammo_holding = false
	elif ev is InputEventMouseMotion and ar_overlay.radial_open:
		var mm := ev as InputEventMouseMotion
		var dy := mm.position.y - ar_overlay.radial_center.y
		var dist := mm.position.distance_to(ar_overlay.radial_center)
		if dist < 24.0:
			ar_overlay.radial_hover_slot = -1 # Cancel gesture in deadzone
		else:
			ar_overlay.radial_hover_slot = 0 if dy < 0.0 else 1

func open_pause_menu() -> void:
	_pause_overlay.visible = true
	var hp_btn := _pause_overlay.find_child("HostPauseBtn", true, false) as Button
	if hp_btn:
		hp_btn.visible = is_training or (MatchManager and MatchManager.is_authority())
		hp_btn.text = "PAUSAR TREINO" if is_training else ("RETOMAR PARTIDA (ANFITRIÃO)" if (MatchManager and MatchManager.paused) else "PAUSAR PARTIDA (ANFITRIÃO)")

func toggle_scoreboard() -> void:
	_scoreboard_overlay.visible = not _scoreboard_overlay.visible

func show_exit_confirmation() -> void:
	if _exit_modal != null and is_instance_valid(_exit_modal):
		return
	var overlay := ColorRect.new()
	overlay.color = Color(0.015, 0.04, 0.075, 0.85)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 95
	add_child(overlay)
	_exit_modal = overlay
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); overlay.add_child(cc)
	var card := PanelContainer.new(); card.custom_minimum_size = Vector2(460, 220)
	card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.035, 0.095, 0.155, 0.96), NexusTheme.C_RED, 2, 12))
	cc.add_child(card)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 14); card.add_child(vb)
	var t := Label.new(); t.text = "SAIR DA PARTIDA?"; t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", NexusTheme.font_title()); t.add_theme_font_size_override("font_size", 24)
	vb.add_child(t)
	var d := Label.new()
	d.text = "Se você for o anfitrião, a sessão será encerrada para todos os participantes." if (NetworkService and NetworkService.is_host and not is_training) else "Você retornará ao menu principal."
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(d)
	var hb := HBoxContainer.new(); hb.alignment = BoxContainer.ALIGNMENT_CENTER; hb.add_theme_constant_override("separation", 16); vb.add_child(hb)
	var b1 := Button.new(); b1.text = "CANCELAR"; b1.custom_minimum_size = Vector2(150, 46); NexusTheme.style_secondary_btn(b1)
	b1.pressed.connect(func(): overlay.queue_free())
	hb.add_child(b1)
	var b2 := Button.new(); b2.text = "CONFIRMAR SAÍDA"; b2.custom_minimum_size = Vector2(180, 46); NexusTheme.style_primary_cta(b2, NexusTheme.C_RED)
	b2.pressed.connect(func():
		overlay.queue_free()
		leave_confirmed.emit()
	)
	hb.add_child(b2)

# --- Live HUD State Updates ---

func update_from_combatant(c: Dictionary, team_scores: Dictionary, time_sec: float, round_idx: int, mode: int, limited_ammo: bool, all_combatants: Dictionary = {}) -> void:
	if c.is_empty():
		return
	var tinfo := NexusTheme.get_team_info(int(c.get("team", 0)))
	_nick_lbl.text = str(c.get("nickname", "OPERADOR"))
	_team_icon.texture = load(str(tinfo["icon"]))

	# Clock & Top Scoreboard
	var mins := int(time_sec) / 60
	var secs := int(time_sec) % 60
	_clock_lbl.text = "%02d:%02d" % [mins, secs]
	_round_lbl.text = "TREINO" if is_training else ("RODADA %d" % round_idx)

	if mode == MatchRulesResource.GameMode.TEAMS:
		_team_score_left_panel.visible = true
		_team_score_right_panel.visible = true
		_team_score_left_lbl.text = "%02d" % int(team_scores.get(0, 0))
		_team_score_right_lbl.text = "%02d" % int(team_scores.get(1, 0))
	elif mode == MatchRulesResource.GameMode.DUEL and MatchManager:
		_team_score_left_panel.visible = true
		_team_score_right_panel.visible = true
		var keys := MatchManager.duel_round_wins.keys()
		_team_score_left_lbl.text = "%02d" % (int(MatchManager.duel_round_wins[keys[0]]) if keys.size() > 0 else 0)
		_team_score_right_lbl.text = "%02d" % (int(MatchManager.duel_round_wins[keys[1]]) if keys.size() > 1 else 0)
	else:
		_team_score_left_panel.visible = true
		_team_score_right_panel.visible = false
		_team_score_left_lbl.text = "%d" % int(c.get("points", 0))

	# Health segmented bar (8 segments: turquoise 61-100%, yellow 31-60%, red 1-30%)
	var hp := int(c.get("hp", 100))
	var max_hp := maxi(1, int(c.get("max_hp", 100)))
	var hp_col := NexusTheme.get_hp_color(hp, max_hp)
	_hp_val_lbl.text = "%d PV" % hp
	_hp_val_lbl.add_theme_color_override("font_color", NexusTheme.C_WHITE if hp > int(max_hp * 0.3) else NexusTheme.C_RED)
	_hp_icon.modulate = hp_col
	_health_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(
		Color(0.14, 0.03, 0.04, 0.88) if hp <= int(max_hp * 0.3) else Color(0.025, 0.075, 0.125, 0.88),
		hp_col, 2, 10
	))
	var lit := int(ceil((float(hp) / float(max_hp)) * 8.0))
	for i in range(_hp_segments.size()):
		var on := i < lit and hp > 0
		_hp_segments[i].add_theme_stylebox_override("panel", NexusTheme.make_panel_style(
			hp_col if on else Color(0.06, 0.12, 0.16, 0.55),
			hp_col.lightened(0.2) if on else Color(hp_col.r, hp_col.g, hp_col.b, 0.32),
			1, 2
		))

	var shield := int(c.get("shield", 0))
	_shield_bar.visible = shield > 0
	_shield_bar.value = shield

	var prot := float(c.get("protection_sec", 0.0))
	_protection_pill.visible = prot > 0.05
	if _protection_pill.visible:
		_protection_lbl.text = ("PROTEÇÃO %.1f s" % prot).replace(".", ",")

	# Ammo & Weapon
	var slot := int(c.get("active_slot", 0))
	var slots: Array = c.get("slots", ["pulse", "orbit"])
	var bid := str(slots[slot])
	var b := BlasterCatalog.get_blaster(bid)
	var ammo_arr: Array = c.get("ammo", [b.magazine_capacity, 15])
	var res_arr: Array = c.get("reserve", [-1, -1])
	var cur_ammo := int(ammo_arr[slot])
	_weapon_name_lbl.text = b.display_name
	_weapon_name_lbl.add_theme_color_override("font_color", b.accent_color)
	_ammo_val_lbl.text = "%d/%d" % [cur_ammo, b.magazine_capacity]
	_reserve_lbl.text = ("RES %d" % int(res_arr[slot])) if limited_ammo else "∞"

	if bodycam_mode:
		_bodycam_hp_minimal.text = "COND. %d%%" % int(round(clampf(float(hp) / float(max_hp), 0.0, 1.0) * 100.0))
		_bodycam_hp_minimal.add_theme_color_override("font_color", Color(0.95, 0.32, 0.28, 0.92) if hp <= int(max_hp * 0.3) else Color(0.94, 0.96, 0.97, 0.78))
		_bodycam_ammo_minimal.text = "%s   %02d / %02d" % [b.display_name, cur_ammo, b.magazine_capacity]
		var nick_u := str(c.get("nickname", "OPERADOR")).to_upper()
		var pts_u := int(c.get("points", 0))
		_bodycam_unit_lbl.text = "NEXUS-BODYCAM 01 // %s  •  %d PTS" % [nick_u, pts_u]

	# Populate radial slots data
	ar_overlay.radial_slots.clear()
	for si in range(2):
		var sb := BlasterCatalog.get_blaster(str(slots[si]))
		ar_overlay.radial_slots.append({
			"slot": si,
			"name": sb.display_name,
			"ammo_text": "%d/%d" % [int(ammo_arr[si]), sb.magazine_capacity],
			"accent": sb.accent_color,
		})

	# Reload ring sync
	var reloading := bool(c.get("reloading", false))
	ar_overlay.reload_active = reloading
	if reloading:
		var tot := maxf(0.1, float(c.get("reload_total_sec", b.reload_time_sec)))
		var rem := maxf(0.0, float(c.get("reload_remaining_sec", 0.0)))
		ar_overlay.reload_remaining_sec = rem
		ar_overlay.reload_progress = 1.0 - (rem / tot)
		_reload_btn.modulate = Color(1.2, 1.35, 1.35, 1.0)
	else:
		_reload_btn.modulate = Color.WHITE

	# Elimination / Respawn sync
	var alive := bool(c.get("alive", true))
	if not alive:
		if not _elim_active:
			_show_eliminated(str(c.get("last_killer_name", "ADVERSÁRIO")), str(c.get("last_killer_blaster", "pulse")), float(c.get("respawn_sec", 3.0)), MatchManager.rules.respawn_enabled if MatchManager else true)
		else:
			var rsec := float(c.get("respawn_sec", 0.0))
			if MatchManager and not MatchManager.rules.respawn_enabled:
				_elim_countdown_lbl.text = "Aguardando fim da partida"
			else:
				_elim_countdown_lbl.text = "Retorno em %d s" % maxi(1, int(ceil(rsec)))
	elif _elim_active:
		hide_eliminated()

	# Update network badge
	if is_training:
		_net_lbl.text = "OFFLINE"
		_wifi_icon.modulate = NexusTheme.C_CYAN
	elif NetworkService:
		_net_lbl.text = "LAN %dms" % NetworkService.local_rtt_ms
		_wifi_icon.modulate = NexusTheme.C_TURQUOISE if NetworkService.local_rtt_ms < 80 else NexusTheme.C_ORANGE

	# Refresh translucent scoreboard if open
	if _scoreboard_overlay.visible and not all_combatants.is_empty():
		_refresh_scoreboard(all_combatants)

func trigger_damage_feedback(damage_amount: int, attacker_name: String) -> void:
	if bodycam_mode:
		# Bodycam mode uses immersive shader shock/aberration/blur + muffled cinematic thump (no arcade -25 PV neon text)
		if AudioService:
			AudioService.play_sfx("bodycam_damage")
			AudioService.vibrate_ms(110)
		return
	_damage_timer = 0.52
	_damage_mat.set_shader_parameter("intensity", 1.0)
	_damage_attacker_lbl.text = "IMPACTO DE %s" % attacker_name.to_upper()
	_damage_attacker_lbl.visible = true
	ar_overlay.add_popup("« −%d PV »" % damage_amount, NexusTheme.C_RED, 34.0, true)
	if AudioService:
		AudioService.play_sfx("damage_taken")
		AudioService.vibrate_ms(85)

func _show_eliminated(killer_name: String, blaster_id: String, respawn_sec: float, can_respawn: bool) -> void:
	_elim_active = true
	ar_overlay.visible = false
	_elim_layer.visible = true
	_elim_desat_rect.visible = true
	_fire_btn.visible = false
	_reload_btn.visible = false
	_swap_btn.visible = false
	_ammo_panel.visible = false
	var b := BlasterCatalog.get_blaster(blaster_id)
	_elim_killer_lbl.text = "Responsável: %s  •  Equipamento: %s" % [killer_name, b.display_name]
	_elim_countdown_lbl.text = ("Retorno em %d s" % maxi(1, int(ceil(respawn_sec)))) if can_respawn else "Sem retorno — aguardando encerramento"
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float): _elim_desat_mat.set_shader_parameter("desat_amount", v), 0.0, 0.92, 0.45)
	tw.tween_method(func(v: float): _elim_desat_mat.set_shader_parameter("darken_amount", v), 0.0, 0.35, 0.45)

func hide_eliminated() -> void:
	_elim_active = false
	_spectator_mode = false
	ar_overlay.visible = true
	_elim_layer.visible = false
	_elim_desat_rect.visible = false
	_elim_desat_mat.set_shader_parameter("desat_amount", 0.0)
	_elim_desat_mat.set_shader_parameter("darken_amount", 0.0)
	_fire_btn.visible = true
	_reload_btn.visible = true
	_swap_btn.visible = true
	_ammo_panel.visible = true if not bodycam_mode else false
	if not bodycam_mode:
		ar_overlay.add_popup("DE VOLTA À ARENA", NexusTheme.C_TURQUOISE, -64.0, true)

func set_warning_banner(visible_flag: bool, text: String = "") -> void:
	_warning_banner.visible = visible_flag
	_warning_lbl.text = text

func _on_voice_caption(text: String) -> void:
	_caption_lbl.text = "▸ " + text.to_upper()
	_caption_banner.visible = true
	_caption_timer = 2.4

func _refresh_scoreboard(all_combatants: Dictionary) -> void:
	for ch in _scoreboard_rows.get_children():
		ch.queue_free()
	var list: Array[Dictionary] = []
	for pid in all_combatants.keys():
		list.append(all_combatants[pid])
	list.sort_custom(func(a, b): return int(a.get("points", 0)) > int(b.get("points", 0)))
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	var rank := 1
	for c in list:
		var is_local := int(c.get("peer_id", -1)) == local_peer
		var tinfo := NexusTheme.get_team_info(int(c.get("team", 0)))
		var row_p := PanelContainer.new()
		row_p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(
			Color(0.0, 0.28, 0.36, 0.72) if is_local else Color(0.04, 0.11, 0.17, 0.78),
			NexusTheme.C_TURQUOISE if is_local else Color(0.25, 0.42, 0.52, 0.35),
			2 if is_local else 1, 6
		))
		var hb := HBoxContainer.new()
		row_p.add_child(hb)
		var shots := int(c.get("shots", 0))
		var acc := 0.0 if shots <= 0 else (float(c.get("hits", 0)) / float(shots)) * 100.0
		var rtt := int(NetworkService.players.get(int(c.get("peer_id", 1)), {}).get("rtt_ms", 0)) if NetworkService else 0
		var cols := [
			[str(rank), 38, NexusTheme.C_CYAN],
			[str(c.get("nickname", "JOGADOR")) + (" (VOCÊ)" if is_local else ""), 220, NexusTheme.C_WHITE],
			["%s %s" % [tinfo["symbol"], tinfo["short"]], 120, tinfo["color"]],
			[str(int(c.get("points", 0))), 95, NexusTheme.C_TURQUOISE],
			[str(int(c.get("eliminations", 0))), 70, NexusTheme.C_WHITE],
			[str(int(c.get("assists", 0))), 70, NexusTheme.C_WHITE],
			[str(int(c.get("deaths", 0))), 70, NexusTheme.C_GRAY],
			["%.0f%%" % acc, 85, NexusTheme.C_WHITE],
			["%dms" % rtt, 70, NexusTheme.C_GRAY],
		]
		for item in cols:
			var l := Label.new()
			l.text = str(item[0])
			l.custom_minimum_size = Vector2(int(item[1]), 0)
			l.add_theme_font_override("font", NexusTheme.font_ui_bold())
			l.add_theme_font_size_override("font_size", 16)
			l.add_theme_color_override("font_color", item[2])
			hb.add_child(l)
		_scoreboard_rows.add_child(row_p)
		rank += 1

func _process(delta: float) -> void:
	if bodycam_mode and _bodycam_rec_lbl:
		_bodycam_blink_t += delta
		var dot_on := fmod(_bodycam_blink_t, 1.4) < 0.90
		if _bodycam_rec_dot:
			_bodycam_rec_dot.modulate.a = 1.0 if dot_on else 0.22
		var dt := Time.get_datetime_dict_from_system()
		_bodycam_rec_lbl.text = "REC  %04d-%02d-%02d  %02d:%02d:%02d" % [
			int(dt["year"]), int(dt["month"]), int(dt["day"]),
			int(dt["hour"]), int(dt["minute"]), int(dt["second"])
		]
	# Long-press radial weapon wheel trigger
	if _ammo_holding and not ar_overlay.radial_open:
		_ammo_press_time += delta
		if _ammo_press_time >= 0.34:
			ar_overlay.radial_open = true
			ar_overlay.radial_center = _ammo_panel.global_position + _ammo_panel.size * 0.5 - Vector2(0, 72)
			ar_overlay.radial_hover_slot = -1

	# Damage vignette decay (300..600 ms, gentle fade without harsh strobing)
	if _damage_timer > 0.0:
		_damage_timer = maxf(0.0, _damage_timer - delta)
		var reduced := StorageService and bool(StorageService.settings.get("reduced_motion", false))
		var mult := 0.55 if reduced else 1.0
		_damage_mat.set_shader_parameter("intensity", clampf(_damage_timer / 0.52, 0.0, 1.0) * mult)
		_damage_mat.set_shader_parameter("time_sec", Time.get_ticks_msec() / 1000.0)
		if _damage_timer <= 0.0:
			_damage_attacker_lbl.visible = false

	# Voice caption fade timer
	if _caption_timer > 0.0:
		_caption_timer -= delta
		if _caption_timer <= 0.0:
			_caption_banner.visible = false

	# Critical HP subtle pulse & optional gentle heartbeat sound
	if not _elim_active and MatchManager and MatchManager.active:
		var lc := MatchManager.get_local_combatant()
		var hp := int(lc.get("hp", 100))
		var mhp := maxi(1, int(lc.get("max_hp", 100)))
		if hp > 0 and float(hp) / float(mhp) <= 0.30:
			_crit_pulse_t += delta * 4.0
			var reduced := StorageService and bool(StorageService.settings.get("reduced_motion", false))
			if not reduced:
				_hp_icon.modulate.a = 0.65 + 0.35 * sin(_crit_pulse_t)
			_crit_sfx_timer -= delta
			if _crit_sfx_timer <= 0.0:
				_crit_sfx_timer = 2.6
				if StorageService and bool(StorageService.settings.get("critical_hp_sound", true)) and AudioService:
					AudioService.play_sfx("hp_critical", 1.0, -6.0)
		else:
			_hp_icon.modulate.a = 1.0
