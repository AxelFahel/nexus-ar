extends Control

# AprilTag tag36h11 Card Studio, Live Camera Test Reader, Export PNG & Binding (Section 08).

var _selected_tag: int = 0
var _from_lobby: bool = false
var _card_preview: TextureRect
var _card_title_lbl: Label
var _cam_preview: TextureRect
var _detect_lbl: Label
var _export_lbl: Label
var _tag_btns: Array[Button] = []

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_from_lobby = bool(AppState.active_transition_context.get("from_lobby", false)) if AppState else false
	if StorageService and int(StorageService.profile.get("preferred_tag_id", -1)) >= 0:
		_selected_tag = clampi(int(StorageService.profile["preferred_tag_id"]), 0, 15)
	_build_ui()
	_select_tag(_selected_tag)
	if CameraService:
		CameraService.frame_updated.connect(_on_cam_frame)
		CameraService.markers_detected.connect(_on_markers_detected)
		CameraService.acquire_camera(true)
	if AppState:
		AppState.register_back_handler(_go_back)

func _exit_tree() -> void:
	if CameraService:
		if CameraService.frame_updated.is_connected(_on_cam_frame): CameraService.frame_updated.disconnect(_on_cam_frame)
		if CameraService.markers_detected.is_connected(_on_markers_detected): CameraService.markers_detected.disconnect(_on_markers_detected)
		CameraService.release_camera()

func _build_ui() -> void:
	var bg := ColorRect.new(); bg.color = NexusTheme.C_DEEP_BLUE; bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var root_vb := VBoxContainer.new(); root_vb.set_anchors_preset(Control.PRESET_FULL_RECT); root_vb.add_theme_constant_override("separation", 10); add_child(root_vb)

	root_vb.add_child(NexusTheme.build_top_header("CARTÕES APRILTAG (tag36h11) E LEITURA DE TESTE", _go_back))

	var m := MarginContainer.new(); m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 24); m.add_theme_constant_override("margin_right", 24); m.add_theme_constant_override("margin_bottom", 16)
	root_vb.add_child(m)

	var cols := HBoxContainer.new(); cols.add_theme_constant_override("separation", 18); m.add_child(cols)

	# Left: 16 numbered cards selector + preview + export/bind
	var left_p := PanelContainer.new(); left_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, NexusTheme.C_CYAN, 2, 12))
	cols.add_child(left_p)
	var lvb := VBoxContainer.new(); lvb.add_theme_constant_override("separation", 10); left_p.add_child(lvb)

	var grid := GridContainer.new(); grid.columns = 8; grid.add_theme_constant_override("h_separation", 6); grid.add_theme_constant_override("v_separation", 6); lvb.add_child(grid)
	for tid in range(16):
		var b := Button.new(); b.text = "#%02d" % (tid + 1); b.custom_minimum_size = Vector2(0, 38); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := tid
		b.pressed.connect(func(): _select_tag(idx))
		grid.add_child(b); _tag_btns.append(b)

	var prev_hb := HBoxContainer.new(); prev_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL; prev_hb.add_theme_constant_override("separation", 16); lvb.add_child(prev_hb)
	_card_preview = TextureRect.new()
	_card_preview.custom_minimum_size = Vector2(260, 310)
	_card_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	prev_hb.add_child(_card_preview)

	var pinfo := VBoxContainer.new(); pinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL; pinfo.add_theme_constant_override("separation", 10); prev_hb.add_child(pinfo)
	_card_title_lbl = Label.new(); _card_title_lbl.add_theme_font_override("font", NexusTheme.font_title()); _card_title_lbl.add_theme_font_size_override("font_size", 28); _card_title_lbl.add_theme_color_override("font_color", NexusTheme.C_TURQUOISE)
	pinfo.add_child(_card_title_lbl)

	var note := Label.new()
	note.text = "Cada participante usa um cartão distinto (TAG #01 a #16) impresso em papel fosco ou exibido em um segundo visor de teste.\n\nO celular usado para jogar precisa ficar com a câmera apontada para os outros jogadores — nunca dependa de exibir o próprio cartão na mesma tela."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; note.add_theme_font_size_override("font_size", 14); note.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	pinfo.add_child(note)

	var bind_btn := Button.new(); bind_btn.text = "VINCULAR ESTE CARTÃO AO MEU PERFIL"; bind_btn.custom_minimum_size = Vector2(0, 48)
	NexusTheme.style_primary_cta(bind_btn, NexusTheme.C_ORANGE)
	bind_btn.pressed.connect(_on_bind_selected)
	pinfo.add_child(bind_btn)

	var exp_btn := Button.new(); exp_btn.text = "EXPORTAR PNG IMPRIMÍVEL LOCAL"; exp_btn.custom_minimum_size = Vector2(0, 44)
	NexusTheme.style_secondary_btn(exp_btn, NexusTheme.C_TURQUOISE)
	exp_btn.pressed.connect(_on_export_png)
	pinfo.add_child(exp_btn)

	var fs_btn := Button.new(); fs_btn.text = "EXIBIR EM TELA CHEIA (2º VISOR DE TESTE)"; fs_btn.custom_minimum_size = Vector2(0, 44)
	NexusTheme.style_secondary_btn(fs_btn, NexusTheme.C_CYAN)
	fs_btn.pressed.connect(_show_fullscreen_card_visor)
	pinfo.add_child(fs_btn)

	_export_lbl = Label.new(); _export_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _export_lbl.add_theme_font_size_override("font_size", 13); _export_lbl.add_theme_color_override("font_color", NexusTheme.C_TURQUOISE)
	pinfo.add_child(_export_lbl)

	# Right: Live Camera Verification & AprilTag Detector Test
	var right_p := PanelContainer.new()
	right_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_p.size_flags_stretch_ratio = 0.78
	right_p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, NexusTheme.C_TURQUOISE, 2, 12))
	cols.add_child(right_p)
	var rvb := VBoxContainer.new(); rvb.add_theme_constant_override("separation", 10); right_p.add_child(rvb)

	var rt := Label.new(); rt.text = "LEITURA DE TESTE AO VIVO (CÂMERA)"; rt.add_theme_font_override("font", NexusTheme.font_title()); rt.add_theme_font_size_override("font_size", 19); rt.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	rvb.add_child(rt)

	_cam_preview = TextureRect.new()
	_cam_preview.custom_minimum_size = Vector2(400, 240)
	_cam_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cam_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cam_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rvb.add_child(_cam_preview)

	_detect_lbl = Label.new()
	_detect_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detect_lbl.text = CameraService.diagnostic_message if CameraService else "Aguardando câmera..."
	_detect_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	_detect_lbl.add_theme_font_size_override("font_size", 16)
	rvb.add_child(_detect_lbl)

	var self_test_btn := Button.new(); self_test_btn.text = "TESTAR LEITURA (SIMULAÇÃO)"; self_test_btn.custom_minimum_size = Vector2(0, 44)
	NexusTheme.style_secondary_btn(self_test_btn, NexusTheme.C_CYAN)
	self_test_btn.pressed.connect(_run_synthetic_decode_test)
	rvb.add_child(self_test_btn)

func _select_tag(tid: int) -> void:
	_selected_tag = clampi(tid, 0, 15)
	for i in range(_tag_btns.size()):
		NexusTheme.style_pill_toggle(_tag_btns[i], i == _selected_tag, NexusTheme.C_TURQUOISE)
		_tag_btns[i].add_theme_font_size_override("font_size", 14)
	var img := AprilTag36h11.generate_tag_image(_selected_tag, 320, true)
	_card_preview.texture = ImageTexture.create_from_image(img)
	_card_title_lbl.text = "CARTÃO TAG #%02d (ID %d)" % [_selected_tag + 1, _selected_tag]
	if AudioService: AudioService.play_sfx("ui_click")

func _on_bind_selected() -> void:
	if StorageService:
		StorageService.profile["preferred_tag_id"] = _selected_tag
		StorageService.save_profile()
	if NetworkService and NetworkService.is_connected_to_room:
		NetworkService.request_bind_tag(_selected_tag)
	if AudioService: AudioService.play_sfx("ui_confirm")
	_export_lbl.text = "Cartão TAG #%02d vinculado ao seu perfil!" % (_selected_tag + 1)

func _on_export_png() -> void:
	var dir_path := "user://exports"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var out_path := "%s/nexus_ar_tag_%02d_id%d.png" % [dir_path, _selected_tag + 1, _selected_tag]
	var img := AprilTag36h11.generate_tag_image(_selected_tag, 900, true)
	var err := img.save_png(out_path)
	if err == OK:
		if AudioService: AudioService.play_sfx("ui_confirm")
		_export_lbl.text = "Exportado com sucesso: %s" % ProjectSettings.globalize_path(out_path)
	else:
		_export_lbl.text = "Falha ao exportar imagem (código %d)." % err

func _on_cam_frame(tex: ImageTexture, _sz: Vector2i) -> void:
	_cam_preview.texture = tex

func _on_markers_detected(detections: Array[Dictionary]) -> void:
	if detections.is_empty():
		_detect_lbl.text = "Câmera ativa — aponte para um cartão AprilTag (tag36h11) impresso."
		_detect_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
		return
	var parts: PackedStringArray = PackedStringArray()
	for d in detections:
		parts.append("TAG #%02d (confiança %.0f%%, hamming %d)" % [int(d["tag_id"]) + 1, float(d["confidence"]) * 100.0, int(d["hamming"])])
	_detect_lbl.text = "DETECTADO AO VIVO: " + ", ".join(parts)
	_detect_lbl.add_theme_color_override("font_color", NexusTheme.C_GREEN)

func _run_synthetic_decode_test() -> void:
	# Explicit clearly-labeled synthetic self-test verifying the AprilTag detector end-to-end!
	var canvas := Image.create(480, 270, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.86, 0.88, 0.90, 1.0))
	var tag_img := AprilTag36h11.generate_tag_image(_selected_tag, 180, false)
	canvas.blit_rect(tag_img, Rect2i(0, 0, tag_img.get_width(), tag_img.get_height()), Vector2i(150, 45))
	_cam_preview.texture = ImageTexture.create_from_image(canvas)
	var dets := AprilTag36h11.detect_in_image(canvas, 240)
	if dets.size() == 1 and int(dets[0]["tag_id"]) == _selected_tag:
		if AudioService: AudioService.play_sfx("hit_core")
		_detect_lbl.text = "[SIMULAÇÃO] Leitura confirmada: TAG #%02d (ID %d, confiança %.0f%%)!" % [_selected_tag + 1, _selected_tag, float(dets[0]["confidence"]) * 100.0]
		_detect_lbl.add_theme_color_override("font_color", NexusTheme.C_TURQUOISE)
	else:
		_detect_lbl.text = "[SIMULAÇÃO] Falha ao decodificar TAG #%02d (%d detecções)." % [_selected_tag + 1, dets.size()]
		_detect_lbl.add_theme_color_override("font_color", NexusTheme.C_RED)

func _show_fullscreen_card_visor() -> void:
	# Pure full-screen high-contrast AprilTag display for using a 2nd screen/phone during live AR camera tests
	var overlay := ColorRect.new()
	overlay.color = Color.WHITE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 95
	add_child(overlay)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(cc)
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(AprilTag36h11.generate_tag_image(_selected_tag, 640, true))
	tr.custom_minimum_size = Vector2(540, 640)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cc.add_child(tr)
	var close_b := Button.new()
	close_b.text = "FECHAR VISOR (TAG #%02d)" % (_selected_tag + 1)
	close_b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close_b.offset_left = -250; close_b.offset_right = -18; close_b.offset_top = 18; close_b.offset_bottom = 64
	NexusTheme.style_primary_cta(close_b, NexusTheme.C_ORANGE)
	close_b.pressed.connect(func(): overlay.queue_free())
	overlay.add_child(close_b)

func _go_back() -> void:
	if _from_lobby and NetworkService and NetworkService.is_connected_to_room:
		AppState.go_to("lobby", {}, false)
	else:
		AppState.go_to("menu", {}, false)
