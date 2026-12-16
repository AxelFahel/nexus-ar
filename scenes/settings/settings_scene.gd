extends Control

# Complete Settings, Accessibility, Graphics Profiles, Live Telemetry & Local Data Erase (Sections 17, 18, 19).

var _s: Dictionary = {}
var _dirty: bool = false
var _diag_lbl: Label

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_s = StorageService.settings.duplicate(true) if StorageService else {}
	_build_ui()
	if AppState:
		AppState.perf_stats_updated.connect(_on_perf_updated)
		AppState.register_back_handler(_on_back_requested)

func _exit_tree() -> void:
	if AppState and AppState.perf_stats_updated.is_connected(_on_perf_updated):
		AppState.perf_stats_updated.disconnect(_on_perf_updated)

func _build_ui() -> void:
	var bg := ColorRect.new(); bg.color = NexusTheme.C_DEEP_BLUE; bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var root_vb := VBoxContainer.new(); root_vb.set_anchors_preset(Control.PRESET_FULL_RECT); root_vb.add_theme_constant_override("separation", 10); add_child(root_vb)

	root_vb.add_child(NexusTheme.build_top_header("CONFIGURAÇÕES E ACESSIBILIDADE", _on_back_requested))

	var m := MarginContainer.new(); m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 24); m.add_theme_constant_override("margin_right", 24); m.add_theme_constant_override("margin_bottom", 14)
	root_vb.add_child(m)

	var outer_vb := VBoxContainer.new(); outer_vb.add_theme_constant_override("separation", 10); m.add_child(outer_vb)

	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; outer_vb.add_child(scroll)
	var grid := GridContainer.new(); grid.columns = 2; grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18); grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)

	# Card 1: Audio & Haptics
	var c_audio := _make_section_card("ÁUDIO E VIBRAÇÃO")
	grid.add_child(c_audio[0])
	var avb: VBoxContainer = c_audio[1]
	_add_slider_row(avb, "Volume Geral", "master_volume", 0.0, 1.0, 0.05)
	_add_slider_row(avb, "Música", "music_volume", 0.0, 1.0, 0.05)
	_add_slider_row(avb, "Efeitos Sonoros", "sfx_volume", 0.0, 1.0, 0.05)
	_add_slider_row(avb, "Locução PT-BR", "voice_volume", 0.0, 1.0, 0.05)
	_add_toggle_row(avb, "Locução em Português Ativa", "voice_enabled")
	_add_toggle_row(avb, "Vibração Tátil", "vibration_enabled")
	_add_toggle_row(avb, "Alerta Sonoro em Vida Crítica", "critical_hp_sound")

	# Card 2: Graphics & Performance
	var c_gfx := _make_section_card("GRÁFICOS E DESEMPENHO")
	grid.add_child(c_gfx[0])
	var gvb: VBoxContainer = c_gfx[1]
	_add_choice_row(gvb, "Perfil Gráfico", "graphics_profile", [["low", "BAIXO"], ["medium", "MÉDIO"], ["high", "ALTO"], ["ultra", "ULTRA"]])
	_add_choice_row(gvb, "Limite de FPS", "fps_limit", [[30, "30 FPS"], [45, "45 FPS"], [60, "60 FPS"]])
	_add_slider_row(gvb, "Escala de Resolução 3D", "resolution_scale", 0.6, 1.0, 0.05)
	_add_slider_row(gvb, "Brilho da Interface", "brightness", 0.7, 1.25, 0.05)
	_add_toggle_row(gvb, "Economia de Bateria (30 FPS / Visão Econômica)", "battery_saver")

	# Card 3: HUD, Controls & Crosshair
	var c_hud := _make_section_card("CONTROLES E MIRA")
	grid.add_child(c_hud[0])
	var hvb: VBoxContainer = c_hud[1]
	_add_slider_row(hvb, "Opacidade do HUD", "hud_opacity", 0.4, 1.0, 0.05)
	_add_slider_row(hvb, "Tamanho da Mira", "crosshair_size", 0.6, 1.8, 0.1)
	_add_slider_row(hvb, "Escala dos Botões", "button_scale", 0.75, 1.35, 0.05)
	_add_choice_row(hvb, "Cor da Mira", "crosshair_color", [["#00E5EF", "CIANO"], ["#00FF87", "VERDE"], ["#FF650D", "LARANJA"], ["#F5F8FC", "BRANCO"]])
	_add_choice_row(hvb, "Estilo da Mira", "crosshair_style", [[0, "CRUZ"], [1, "ANEL"], [2, "PRECISÃO"]])
	_add_toggle_row(hvb, "Modo Canhoto (Inverter Controles)", "left_handed")
	_add_toggle_row(hvb, "Recarga Automática ao Esvaziar", "auto_reload")

	# Card 4: Accessibility, Diagnostics & Privacy
	var c_acc := _make_section_card("ACESSIBILIDADE, DIAGNÓSTICO E PRIVACIDADE")
	grid.add_child(c_acc[0])
	var acvb: VBoxContainer = c_acc[1]
	_add_choice_row(acvb, "Modo Daltonismo", "colorblind_mode", [["none", "PADRÃO"], ["deuteranopia", "DEUTER."], ["protanopia", "PROTAN."], ["tritanopia", "TRITAN."]])
	_add_toggle_row(acvb, "Redução de Movimento e Efeitos", "reduced_motion")

	_diag_lbl = Label.new()
	_diag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diag_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_diag_lbl.add_theme_font_size_override("font_size", 16)
	_diag_lbl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	acvb.add_child(_diag_lbl)
	_on_perf_updated(AppState.get_device_telemetry() if AppState else {})

	var priv := Label.new()
	priv.text = "Privacidade: imagens da câmera são analisadas apenas localmente em memória e jamais gravadas ou enviadas pela rede."
	priv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	priv.add_theme_font_size_override("font_size", 13)
	priv.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	acvb.add_child(priv)

	var wipe_btn := Button.new()
	wipe_btn.text = "EXCLUIR TODOS OS DADOS LOCAIS"
	wipe_btn.custom_minimum_size = Vector2(0, 44)
	NexusTheme.style_secondary_btn(wipe_btn, NexusTheme.C_RED)
	wipe_btn.pressed.connect(_confirm_wipe_data)
	acvb.add_child(wipe_btn)

	# Bottom save bar
	var foot := HBoxContainer.new(); foot.alignment = BoxContainer.ALIGNMENT_CENTER; foot.add_theme_constant_override("separation", 16); outer_vb.add_child(foot)
	var save_b := Button.new(); save_b.text = "SALVAR ALTERAÇÕES"; save_b.custom_minimum_size = Vector2(280, 52)
	NexusTheme.style_primary_cta(save_b, NexusTheme.C_ORANGE)
	save_b.pressed.connect(_save_and_exit)
	foot.add_child(save_b)

func _make_section_card(title: String) -> Array:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, Color(0.0, 0.898, 0.937, 0.45), 2, 10))
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 8); p.add_child(vb)
	var t := Label.new(); t.text = title; t.add_theme_font_override("font", NexusTheme.font_title()); t.add_theme_font_size_override("font_size", 19); t.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	vb.add_child(t)
	return [p, vb]

func _add_slider_row(parent: VBoxContainer, label_txt: String, key: String, mn: float, mx: float, step: float) -> void:
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 10); parent.add_child(hb)
	var l := Label.new(); l.text = label_txt; l.custom_minimum_size = Vector2(180, 0); l.add_theme_font_size_override("font_size", 15); hb.add_child(l)
	var sl := HSlider.new(); sl.min_value = mn; sl.max_value = mx; sl.step = step; sl.value = float(_s.get(key, mn))
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vl := Label.new(); vl.text = "%.0f%%" % (sl.value * 100.0) if mx <= 1.5 else "%.1f" % sl.value
	vl.custom_minimum_size = Vector2(54, 0); vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sl.value_changed.connect(func(v: float):
		_s[key] = v
		_dirty = true
		vl.text = "%.0f%%" % (v * 100.0) if mx <= 1.5 else "%.1f" % v
		if StorageService:
			StorageService.settings[key] = v
			AudioService.apply_volume_settings(StorageService.settings)
	)
	hb.add_child(sl); hb.add_child(vl)

func _add_toggle_row(parent: VBoxContainer, label_txt: String, key: String) -> void:
	var chk := CheckButton.new()
	chk.text = label_txt
	chk.button_pressed = bool(_s.get(key, false))
	chk.toggled.connect(func(on: bool):
		_s[key] = on
		_dirty = true
		if key == "left_handed" and StorageService:
			StorageService.hud_layout["left_handed"] = on
	)
	parent.add_child(chk)

func _add_choice_row(parent: VBoxContainer, label_txt: String, key: String, choices: Array) -> void:
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 4); parent.add_child(vb)
	var l := Label.new(); l.text = label_txt; l.add_theme_font_size_override("font_size", 14); l.add_theme_color_override("font_color", NexusTheme.C_GRAY); vb.add_child(l)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 6); vb.add_child(hb)
	var btns: Array = []
	for pair in choices:
		var b := Button.new()
		b.text = str(pair[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var val: Variant = pair[0]
		btns.append([b, val])
		b.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			_s[key] = val
			_dirty = true
			for item in btns:
				NexusTheme.style_pill_toggle(item[0], str(item[1]) == str(val), NexusTheme.C_TURQUOISE)
				(item[0] as Button).add_theme_font_size_override("font_size", 13)
		)
		hb.add_child(b)
	for item in btns:
		NexusTheme.style_pill_toggle(item[0], str(item[1]) == str(_s.get(key, "")), NexusTheme.C_TURQUOISE)
		(item[0] as Button).add_theme_font_size_override("font_size", 13)

func _on_perf_updated(st: Dictionary) -> void:
	if _diag_lbl == null: return
	var cam_st := CameraService.get_state_label() if CameraService else "—"
	var bat := ("%d%%" % int(st.get("battery_pct", -1))) if int(st.get("battery_pct", -1)) >= 0 else "N/D"
	_diag_lbl.text = "TELEMETRIA REAL: %d FPS (%.1f ms) • RAM %.0f MB • Visão %.1f Hz\nCâmera: %s • Térmico: %s • Bateria: %s" % [
		int(st.get("fps", 0)), float(st.get("frame_ms", 0.0)), float(st.get("memory_mb", 0.0)),
		float(st.get("vision_hz", 0.0)), cam_st, str(st.get("thermal_status", "—")), bat,
	]

func _confirm_wipe_data() -> void:
	var overlay := ColorRect.new(); overlay.color = Color(0.015, 0.04, 0.075, 0.86); overlay.set_anchors_preset(Control.PRESET_FULL_RECT); overlay.z_index = 90
	add_child(overlay)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); overlay.add_child(cc)
	var card := PanelContainer.new(); card.custom_minimum_size = Vector2(480, 220)
	card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.04, 0.09, 0.14, 0.96), NexusTheme.C_RED, 2, 12))
	cc.add_child(card)
	var vb := VBoxContainer.new(); vb.alignment = BoxContainer.ALIGNMENT_CENTER; vb.add_theme_constant_override("separation", 14); card.add_child(vb)
	var t := Label.new(); t.text = "EXCLUIR TODOS OS DADOS LOCAIS?"; t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", NexusTheme.font_title()); t.add_theme_font_size_override("font_size", 22); t.add_theme_color_override("font_color", NexusTheme.C_RED)
	vb.add_child(t)
	var d := Label.new(); d.text = "Isso apagará perfil, histórico de partidas, estatísticas e ajustes salvos neste aparelho."; d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(d)
	var hb := HBoxContainer.new(); hb.alignment = BoxContainer.ALIGNMENT_CENTER; hb.add_theme_constant_override("separation", 14); vb.add_child(hb)
	var b1 := Button.new(); b1.text = "CANCELAR"; NexusTheme.style_secondary_btn(b1); b1.pressed.connect(func(): overlay.queue_free()); hb.add_child(b1)
	var b2 := Button.new(); b2.text = "APAGAR TUDO"; NexusTheme.style_primary_cta(b2, NexusTheme.C_RED)
	b2.pressed.connect(func():
		if StorageService: StorageService.erase_all_local_data()
		overlay.queue_free()
		AppState.go_to("profile", {"first_run": true}, false)
	)
	hb.add_child(b2)

func _save_and_exit() -> void:
	if StorageService:
		StorageService.settings = _s.duplicate(true)
		StorageService.save_settings()
		StorageService.save_hud_layout()
	_dirty = false
	if AudioService: AudioService.play_sfx("ui_confirm")
	AppState.go_to("menu", {}, false)

func _on_back_requested() -> void:
	if _dirty:
		_save_and_exit()
	else:
		AppState.go_to("menu", {}, false)
