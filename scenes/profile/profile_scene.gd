extends Control

var _nick_edit: LineEdit
var _selected_avatar: String = "avatar_01"
var _selected_color: String = "#00E5EF"
var _avatar_btns: Dictionary = {}
var _color_btns: Dictionary = {}
var _preview_avatar: TextureRect
var _id_lbl: Label
var _error_lbl: Label
var _first_run: bool = false
var _dirty: bool = false

const ACCENT_CHOICES := ["#00E5EF", "#FF650D", "#00FFD0", "#00FF87", "#B25CFF", "#FF3434"]

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_first_run = bool(AppState.active_transition_context.get("first_run", false)) if AppState else false
	var p := StorageService.profile if StorageService else {}
	_selected_avatar = str(p.get("avatar_id", "avatar_01"))
	_selected_color = str(p.get("accent_color", "#00E5EF"))
	_build_ui()
	if AppState:
		AppState.register_back_handler(_on_back_requested)

func _build_ui() -> void:
	var bg := TextureRect.new()
	bg.texture = load("res://assets/textures/bg_fortaleza_terrace.png")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)

	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.06, 0.11, 0.80)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var root_vb := VBoxContainer.new()
	root_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vb.add_theme_constant_override("separation", 12)
	add_child(root_vb)

	var hdr := NexusTheme.build_top_header(
		"CRIAR PERFIL LOCAL" if _first_run else "PERFIL DO OPERADOR",
		Callable() if _first_run else Callable(self, "_on_back_requested"),
		false, Callable(), Callable() if _first_run else func(): AppState.go_to("settings")
	)
	root_vb.add_child(hdr)

	var margin := MarginContainer.new()
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 20)
	root_vb.add_child(margin)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	margin.add_child(cols)

	# Left column: Identity preview + aggregate stats
	var left_card := PanelContainer.new()
	left_card.custom_minimum_size = Vector2(360, 0)
	left_card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, NexusTheme.C_CYAN, 2, 12))
	cols.add_child(left_card)
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 12)
	lvb.alignment = BoxContainer.ALIGNMENT_CENTER
	left_card.add_child(lvb)

	_preview_avatar = TextureRect.new()
	_preview_avatar.texture = load("res://assets/avatars/%s.png" % _selected_avatar)
	_preview_avatar.custom_minimum_size = Vector2(168, 168)
	_preview_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lvb.add_child(_preview_avatar)

	var p := StorageService.profile if StorageService else {}
	_id_lbl = Label.new()
	_id_lbl.text = "ID LOCAL: %s" % str(p.get("player_id", "NX-0000"))
	_id_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_id_lbl.add_theme_font_override("font", NexusTheme.font_numbers())
	_id_lbl.add_theme_font_size_override("font_size", 20)
	_id_lbl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	lvb.add_child(_id_lbl)

	var priv_lbl := Label.new()
	priv_lbl.text = "Perfil 100% local e anônimo. Sem telefone, documento, foto ou conta online."
	priv_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	priv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	priv_lbl.add_theme_font_size_override("font_size", 14)
	priv_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	lvb.add_child(priv_lbl)

	var stats: Dictionary = p.get("stats", {})
	var tstats: Dictionary = p.get("training_stats", {})
	var fav := BlasterCatalog.get_blaster(str(p.get("favorite_blaster", "pulse")))
	var stat_box := PanelContainer.new()
	stat_box.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.04, 0.12, 0.18, 0.9), Color(0.0, 0.898, 0.937, 0.35), 1, 8))
	lvb.add_child(stat_box)
	var st_lbl := Label.new()
	st_lbl.text = "MULTIJOGADOR\nPartidas: %d  •  V/D/E: %d/%d/%d\nPontos: %d  •  Precisão: %.0f%%\nBlaster favorito: %s\n\nTREINAMENTO (SEPARADO)\nMelhor pontuação: %d  •  Drones: %d" % [
		int(stats.get("matches_played", 0)),
		int(stats.get("wins", 0)), int(stats.get("losses", 0)), int(stats.get("draws", 0)),
		int(stats.get("total_points", 0)),
		StorageService.get_local_accuracy_percent() if StorageService else 0.0,
		fav.display_name,
		int(tstats.get("best_score", 0)),
		int(tstats.get("drones_cleared", 0)),
	]
	st_lbl.add_theme_font_size_override("font_size", 15)
	stat_box.add_child(st_lbl)

	# Right column: Edit nickname, avatar grid, accent color, save CTA
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, Color(0.0, 0.898, 0.937, 0.45), 2, 12))
	cols.add_child(right_card)

	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 14)
	right_card.add_child(rvb)

	var n_hdr := Label.new()
	n_hdr.text = "APELIDO NA ARENA (2 A 16 CARACTERES)"
	n_hdr.add_theme_font_override("font", NexusTheme.font_title())
	n_hdr.add_theme_font_size_override("font_size", 18)
	n_hdr.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	rvb.add_child(n_hdr)

	_nick_edit = LineEdit.new()
	_nick_edit.text = str(p.get("nickname", "OPERADOR"))
	_nick_edit.max_length = 16
	_nick_edit.placeholder_text = "Digite seu apelido..."
	_nick_edit.custom_minimum_size = Vector2(0, 48)
	_nick_edit.text_changed.connect(func(_t): _dirty = true)
	rvb.add_child(_nick_edit)

	var av_hdr := Label.new()
	av_hdr.text = "AVATAR TÁTICO ORIGINAL"
	av_hdr.add_theme_font_override("font", NexusTheme.font_title())
	av_hdr.add_theme_font_size_override("font_size", 18)
	av_hdr.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	rvb.add_child(av_hdr)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	rvb.add_child(grid)
	for i in range(1, 9):
		var aid := "avatar_%02d" % i
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(100, 100)
		btn.icon = load("res://assets/avatars/%s.png" % aid)
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			_selected_avatar = aid
			_dirty = true
			_preview_avatar.texture = load("res://assets/avatars/%s.png" % aid)
			_refresh_selection_highlights()
		)
		grid.add_child(btn)
		_avatar_btns[aid] = btn

	var col_hdr := Label.new()
	col_hdr.text = "COR DE IDENTIFICAÇÃO"
	col_hdr.add_theme_font_override("font", NexusTheme.font_title())
	col_hdr.add_theme_font_size_override("font_size", 18)
	col_hdr.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	rvb.add_child(col_hdr)

	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 12)
	rvb.add_child(crow)
	for hex in ACCENT_CHOICES:
		var cb := Button.new()
		cb.custom_minimum_size = Vector2(64, 42)
		cb.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			_selected_color = hex
			_dirty = true
			_refresh_selection_highlights()
		)
		crow.add_child(cb)
		_color_btns[hex] = cb

	_error_lbl = Label.new()
	_error_lbl.add_theme_color_override("font_color", NexusTheme.C_RED)
	_error_lbl.text = ""
	rvb.add_child(_error_lbl)

	var spacer := Control.new(); spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL; rvb.add_child(spacer)

	var save_btn := Button.new()
	save_btn.text = "COMEÇAR NO NEXUS AR" if _first_run else "SALVAR PERFIL"
	save_btn.custom_minimum_size = Vector2(0, 56)
	NexusTheme.style_primary_cta(save_btn, NexusTheme.C_ORANGE)
	save_btn.pressed.connect(_on_save_pressed)
	rvb.add_child(save_btn)

	_refresh_selection_highlights()

func _refresh_selection_highlights() -> void:
	for aid in _avatar_btns.keys():
		var sel: bool = (str(aid) == _selected_avatar)
		(_avatar_btns[aid] as Button).add_theme_stylebox_override("normal", NexusTheme.make_panel_style(
			Color(0.06, 0.22, 0.30, 0.95) if sel else Color(0.04, 0.10, 0.16, 0.85),
			NexusTheme.C_TURQUOISE if sel else Color(0.25, 0.4, 0.5, 0.45),
			3 if sel else 1, 8
		))
	for hex in _color_btns.keys():
		var c := Color.html(str(hex))
		var sel: bool = (str(hex) == _selected_color)
		(_color_btns[hex] as Button).add_theme_stylebox_override("normal", NexusTheme.make_panel_style(
			c, NexusTheme.C_WHITE if sel else c.darkened(0.3), 3 if sel else 1, 6
		))

func _on_save_pressed() -> void:
	var nick := _nick_edit.text.strip_edges()
	if nick.length() < 2:
		if AudioService: AudioService.play_sfx("ui_error")
		_error_lbl.text = "Informe um apelido com pelo menos 2 caracteres."
		return
	if StorageService:
		StorageService.profile["nickname"] = nick.to_upper()
		StorageService.profile["avatar_id"] = _selected_avatar
		StorageService.profile["accent_color"] = _selected_color
		StorageService.profile["initialized"] = true
		StorageService.save_profile()
	_dirty = false
	if AudioService: AudioService.play_sfx("ui_confirm")
	AppState.go_to("menu", {}, false)

func _on_back_requested() -> void:
	if _first_run:
		return
	if _dirty:
		_on_save_pressed()
		return
	AppState.go_to("menu", {}, false)
