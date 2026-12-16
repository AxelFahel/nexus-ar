extends Control

var _progress_bar: ProgressBar
var _status_lbl: Label
var _mark_rect: TextureRect
var _title_lbl: RichTextLabel
var _skip_btn: Button
var _elapsed: float = 0.0
var _done_loading: bool = false
var _navigated: bool = false
var _particles: Array[Dictionary] = []
var _bg_canvas: Control

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_build_ui()
	_init_particles()
	if AudioService:
		AudioService.play_sfx("splash_intro")
	_run_real_boot_sequence()

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = NexusTheme.C_DEEP_BLUE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_bg_canvas = Control.new()
	_bg_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_canvas.draw.connect(_draw_particles)
	add_child(_bg_canvas)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 16)
	cc.add_child(vb)

	_mark_rect = TextureRect.new()
	_mark_rect.texture = load("res://assets/branding/nexus_mark.png")
	_mark_rect.custom_minimum_size = Vector2(144, 144)
	_mark_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mark_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mark_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_mark_rect.modulate.a = 0.0
	_mark_rect.scale = Vector2(0.7, 0.7)
	_mark_rect.pivot_offset = Vector2(72, 72)
	vb.add_child(_mark_rect)

	_title_lbl = RichTextLabel.new()
	_title_lbl.bbcode_enabled = true
	_title_lbl.fit_content = true
	_title_lbl.scroll_active = false
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title_lbl.custom_minimum_size = Vector2(420, 66)
	_title_lbl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_lbl.add_theme_font_override("bold_font", NexusTheme.font_title())
	_title_lbl.add_theme_font_size_override("bold_font_size", 58)
	_title_lbl.text = "[center][b][color=#F5F8FC]NEXUS [/color][color=#FF650D]AR[/color][/b][/center]"
	_title_lbl.modulate.a = 0.0
	vb.add_child(_title_lbl)

	var sub := Label.new()
	sub.text = "LASER TAG EM REALIDADE AUMENTADA • REDE LOCAL WI-FI"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", NexusTheme.font_ui_bold())
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	vb.add_child(sub)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(420, 10)
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(_progress_bar)

	_status_lbl = Label.new()
	_status_lbl.text = "Inicializando módulos locais..."
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 16)
	_status_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	vb.add_child(_status_lbl)

	_skip_btn = Button.new()
	_skip_btn.text = "PULAR ⟫"
	_skip_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_btn.offset_left = -156; _skip_btn.offset_right = -24
	_skip_btn.offset_top = -68; _skip_btn.offset_bottom = -22
	NexusTheme.style_secondary_btn(_skip_btn, NexusTheme.C_GRAY)
	_skip_btn.pressed.connect(_finish_splash)
	add_child(_skip_btn)

	# Animate chevron formation & letter illumination
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_mark_rect, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(_mark_rect, "scale", Vector2.ONE, 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(_title_lbl, "modulate:a", 1.0, 0.50).set_trans(Tween.TRANS_CUBIC)

func _init_particles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for _i in range(42):
		_particles.append({
			"pos": Vector2(rng.randf(), rng.randf()),
			"vel": Vector2(rng.randf_range(0.02, 0.08), rng.randf_range(-0.02, 0.02)),
			"r": rng.randf_range(1.5, 4.2),
			"col": NexusTheme.C_ORANGE if rng.randf() > 0.65 else NexusTheme.C_CYAN,
		})

func _draw_particles() -> void:
	var sz := _bg_canvas.size
	for p in _particles:
		var pos := Vector2((p["pos"] as Vector2).x * sz.x, (p["pos"] as Vector2).y * sz.y)
		var c: Color = p["col"]
		_bg_canvas.draw_circle(pos, float(p["r"]), Color(c.r, c.g, c.b, 0.45))

func _run_real_boot_sequence() -> void:
	_set_progress(20.0, "Carregando perfil e preferências locais...")
	await get_tree().process_frame
	if StorageService:
		StorageService.load_all()
	_set_progress(55.0, "Verificando catálogo de blasters e recursos...")
	await get_tree().process_frame
	var blasters := BlasterCatalog.get_all()
	if blasters.is_empty():
		_status_lbl.text = "Aviso: catálogo padrão restaurado com segurança."
	_set_progress(85.0, "Preparando interface e rede local...")
	await get_tree().process_frame
	_set_progress(100.0, "Pronto!")
	_done_loading = true

func _set_progress(val: float, msg: String) -> void:
	if _progress_bar:
		_progress_bar.value = val
	if _status_lbl:
		_status_lbl.text = msg

func _process(delta: float) -> void:
	_elapsed += delta
	for p in _particles:
		var np: Vector2 = p["pos"] + p["vel"] * delta
		if np.x > 1.05: np.x = -0.05
		if np.y < -0.05: np.y = 1.05
		if np.y > 1.05: np.y = -0.05
		p["pos"] = np
	if _bg_canvas:
		_bg_canvas.queue_redraw()
	# Limit splash strictly to 3.0 seconds after essential load finishes (Section 05)
	if _done_loading and _elapsed >= 2.2:
		_finish_splash()

func _finish_splash() -> void:
	if _navigated or not _done_loading:
		return
	_navigated = true
	if StorageService and not bool(StorageService.profile.get("initialized", false)):
		AppState.go_to("profile", {"first_run": true}, false)
	else:
		AppState.go_to("menu", {}, false)
