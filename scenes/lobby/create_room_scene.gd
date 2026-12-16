extends Control

# Configurar Partida / Criar Sala — faithfully mirrors Reference Board 1 Panel 4!
# Supports both creating a new LAN room and editing rules of an active Lobby (host).

var _rules: MatchRulesResource = MatchRulesResource.new()
var _edit_existing: bool = false

var _room_name_edit: LineEdit
var _password_edit: LineEdit
var _mode_btns: Dictionary = {}
var _team_btns: Dictionary = {}
var _team_row: HBoxContainer
var _duel_row: HBoxContainer
var _duel_btns: Dictionary = {}
var _dur_lbl: Label
var _hp_lbl: Label
var _maxp_lbl: Label
var _target_lbl: Label
var _respawn_lbl: Label
var _prot_lbl: Label
var _victory_hint_lbl: Label
var _error_lbl: Label

var _chk_sound: CheckButton
var _chk_vibe: CheckButton
var _chk_limited: CheckButton
var _chk_team_sw: CheckButton
var _chk_ff: CheckButton
var _blaster_toggles: Dictionary = {}

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_edit_existing = bool(AppState.active_transition_context.get("edit_rules", false)) if AppState else false
	if _edit_existing and NetworkService and NetworkService.is_host:
		_rules = MatchRulesResource.from_dict(NetworkService.current_rules.to_dict())
	else:
		_rules = MatchRulesResource.new()
		_rules.mode = MatchRulesResource.GameMode.TEAMS
		_rules.team_count = 2
		_rules.duration_sec = 300
		_rules.initial_hp = 100
		_rules.respawn_delay_sec = 3
		_rules.spawn_protection_sec = 2.0
		_rules.friendly_fire = false
	_build_ui()
	_refresh_ui()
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

	root_vb.add_child(NexusTheme.build_top_header(
		"EDITAR REGRAS DA SALA" if _edit_existing else "CONFIGURAR PARTIDA",
		_go_back, true, func(): AppState.go_to("profile"), func(): AppState.go_to("settings")
	))

	var body_m := MarginContainer.new()
	body_m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_m.add_theme_constant_override("margin_left", 36)
	body_m.add_theme_constant_override("margin_right", 36)
	body_m.add_theme_constant_override("margin_bottom", 14)
	root_vb.add_child(body_m)

	var outer_vb := VBoxContainer.new()
	outer_vb.add_theme_constant_override("separation", 12)
	body_m.add_child(outer_vb)

	# Main dark glass settings container (Board 1 Panel 4 centerpiece!)
	var card := PanelContainer.new()
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.032, 0.095, 0.155, 0.94), Color(0.0, 0.898, 0.937, 0.55), 2, 12))
	outer_vb.add_child(card)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	scroll.add_child(vb)

	# Row 1: MODO (Segmented cyan pills matching Board 1 Panel 4)
	var r_mode := _make_setting_row("res://assets/icons/icon_training.png", "MODO")
	vb.add_child(r_mode)
	for pair in [
		[MatchRulesResource.GameMode.FFA, "TODOS CONTRA TODOS"],
		[MatchRulesResource.GameMode.TEAMS, "EQUIPES"],
		[MatchRulesResource.GameMode.LAST_STANDING, "SOBREVIVENTE"],
		[MatchRulesResource.GameMode.DUEL, "DUELO"],
	]:
		var m_val: int = pair[0]
		var mb := Button.new()
		mb.text = str(pair[1])
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(0, 42)
		mb.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			_rules.mode = m_val as MatchRulesResource.GameMode
			_rules.enforce_mode_constraints()
			_refresh_ui()
		)
		r_mode.add_child(mb)
		_mode_btns[m_val] = mb

	# Row 2: EQUIPES (2 / 4)
	_team_row = _make_setting_row("res://assets/icons/icon_join_room.png", "EQUIPES")
	vb.add_child(_team_row)
	for tc in [2, 4]:
		var tb := Button.new()
		tb.text = "%d EQUIPES" % tc
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 42)
		tb.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			_rules.team_count = tc
			_rules.enforce_mode_constraints()
			_refresh_ui()
		)
		_team_row.add_child(tb)
		_team_btns[tc] = tb

	# Row 2b: DUELO Melhor de 3 / 5
	_duel_row = _make_setting_row("res://assets/icons/icon_damage.png", "RODADAS (DUELO)")
	vb.add_child(_duel_row)
	for bo in [3, 5]:
		var db := Button.new()
		db.text = "MELHOR DE %d" % bo
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.custom_minimum_size = Vector2(0, 42)
		db.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			_rules.duel_best_of = bo
			_refresh_ui()
		)
		_duel_row.add_child(db)
		_duel_btns[bo] = db

	# Row 3: DURAÇÃO (< 5 MIN >) & PONTOS DE VIDA (< 100 PV >)
	var r_dur := _make_setting_row("res://assets/icons/icon_history.png", "DURAÇÃO")
	vb.add_child(r_dur)
	_dur_lbl = _add_stepper(r_dur, func(): _rules.duration_sec = maxi(60, _rules.duration_sec - 60); _refresh_ui(), func(): _rules.duration_sec = mini(900, _rules.duration_sec + 60); _refresh_ui())

	var r_hp := _make_setting_row("res://assets/icons/icon_health.png", "PONTOS DE VIDA")
	vb.add_child(r_hp)
	_hp_lbl = _add_stepper(r_hp, func(): _rules.initial_hp = maxi(50, _rules.initial_hp - 25); _refresh_ui(), func(): _rules.initial_hp = mini(250, _rules.initial_hp + 25); _refresh_ui())

	# Row 4: JOGADORES (2..12) & META DE PONTOS
	var grid2 := GridContainer.new()
	grid2.columns = 2
	grid2.add_theme_constant_override("h_separation", 24)
	grid2.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid2)

	var r_maxp := _make_setting_row("res://assets/icons/icon_profile.png", "LIMITE JOGADORES", 160)
	grid2.add_child(r_maxp)
	_maxp_lbl = _add_stepper(r_maxp, func(): _rules.max_players = maxi(2, _rules.max_players - 1); _rules.enforce_mode_constraints(); _refresh_ui(), func(): _rules.max_players = mini(12, _rules.max_players + 1); _rules.enforce_mode_constraints(); _refresh_ui())

	var r_tgt := _make_setting_row("res://assets/icons/icon_precision.png", "META DE PONTOS", 160)
	grid2.add_child(r_tgt)
	_target_lbl = _add_stepper(r_tgt, func(): _rules.score_target = maxi(0, _rules.score_target - 500); _refresh_ui(), func(): _rules.score_target = mini(10000, _rules.score_target + 500); _refresh_ui())

	var r_resp := _make_setting_row("res://assets/icons/icon_reload.png", "RETORNO (RESPAWN)", 160)
	grid2.add_child(r_resp)
	_respawn_lbl = _add_stepper(r_resp, func(): _rules.respawn_delay_sec = maxi(1, _rules.respawn_delay_sec - 1); _refresh_ui(), func(): _rules.respawn_delay_sec = mini(10, _rules.respawn_delay_sec + 1); _refresh_ui())

	var r_prot := _make_setting_row("res://assets/icons/icon_shield.png", "PROTEÇÃO PÓS-RETORNO", 160)
	grid2.add_child(r_prot)
	_prot_lbl = _add_stepper(r_prot, func(): _rules.spawn_protection_sec = maxf(0.0, _rules.spawn_protection_sec - 0.5); _refresh_ui(), func(): _rules.spawn_protection_sec = minf(5.0, _rules.spawn_protection_sec + 0.5); _refresh_ui())

	# Row 5: Room name + optional password (only when creating room)
	if not _edit_existing:
		var r_id := HBoxContainer.new()
		r_id.add_theme_constant_override("separation", 14)
		vb.add_child(r_id)
		var l1 := Label.new(); l1.text = "NOME DA SALA:"; l1.custom_minimum_size = Vector2(140, 0); r_id.add_child(l1)
		_room_name_edit = LineEdit.new()
		_room_name_edit.text = _rules.room_name
		_room_name_edit.max_length = 28
		_room_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_id.add_child(_room_name_edit)
		var l2 := Label.new(); l2.text = "SENHA (OPCIONAL):"; l2.custom_minimum_size = Vector2(150, 0); r_id.add_child(l2)
		_password_edit = LineEdit.new()
		_password_edit.placeholder_text = "Sem senha"
		_password_edit.secret = true
		_password_edit.max_length = 16
		_password_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_id.add_child(_password_edit)

	# Row 6: Quick Toggles (SOM, VIBRAÇÃO matching Board 1 Panel 4 + match rule toggles)
	var t_row := HBoxContainer.new()
	t_row.add_theme_constant_override("separation", 18)
	vb.add_child(t_row)

	_chk_sound = CheckButton.new(); _chk_sound.text = "SOM"
	_chk_sound.button_pressed = float(StorageService.settings.get("master_volume", 0.9)) > 0.05 if StorageService else true
	_chk_sound.toggled.connect(func(on: bool):
		if StorageService:
			StorageService.settings["master_volume"] = 0.9 if on else 0.0
			StorageService.save_settings()
	)
	t_row.add_child(_chk_sound)

	_chk_vibe = CheckButton.new(); _chk_vibe.text = "VIBRAÇÃO"
	_chk_vibe.button_pressed = bool(StorageService.settings.get("vibration_enabled", true)) if StorageService else true
	_chk_vibe.toggled.connect(func(on: bool):
		if StorageService:
			StorageService.settings["vibration_enabled"] = on
			StorageService.save_settings()
	)
	t_row.add_child(_chk_vibe)

	_chk_limited = CheckButton.new(); _chk_limited.text = "CARGAS LIMITADAS (3 REC.)"
	_chk_limited.toggled.connect(func(on: bool): _rules.limited_ammo = on)
	t_row.add_child(_chk_limited)

	_chk_team_sw = CheckButton.new(); _chk_team_sw.text = "TROCA DE EQUIPE"
	_chk_team_sw.toggled.connect(func(on: bool): _rules.allow_team_switch = on)
	t_row.add_child(_chk_team_sw)

	_chk_ff = CheckButton.new(); _chk_ff.text = "DANO ENTRE ALIADOS"
	_chk_ff.toggled.connect(func(on: bool): _rules.friendly_fire = on)
	t_row.add_child(_chk_ff)

	# Row 7: Allowed Blasters checklist
	var bl_row := HBoxContainer.new()
	bl_row.add_theme_constant_override("separation", 8)
	vb.add_child(bl_row)
	var bl_lbl := Label.new(); bl_lbl.text = "ARSENAL LIBERADO:"; bl_lbl.custom_minimum_size = Vector2(180, 0); bl_row.add_child(bl_lbl)
	for b in BlasterCatalog.get_all():
		var cb := Button.new()
		cb.text = b.display_name
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.pressed.connect(func():
			var cur := Array(_rules.allowed_blasters)
			if cur.has(b.id):
				if cur.size() > 1:
					cur.erase(b.id)
			else:
				cur.append(b.id)
			_rules.allowed_blasters = PackedStringArray(cur)
			_refresh_ui()
		)
		bl_row.add_child(cb)
		_blaster_toggles[b.id] = cb

	# Victory condition summary strip
	_victory_hint_lbl = Label.new()
	_victory_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_hint_lbl.add_theme_color_override("font_color", NexusTheme.C_TURQUOISE)
	_victory_hint_lbl.add_theme_font_size_override("font_size", 16)
	vb.add_child(_victory_hint_lbl)

	_error_lbl = Label.new()
	_error_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_lbl.add_theme_color_override("font_color", NexusTheme.C_RED)
	outer_vb.add_child(_error_lbl)

	# Bottom centered glowing orange CTA (CRIAR SALA — matching Board 1 Panel 4!)
	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	outer_vb.add_child(cta_row)
	var cta := Button.new()
	cta.text = "  APLICAR REGRAS NA SALA" if _edit_existing else "  CRIAR SALA"
	cta.icon = load("res://assets/icons/icon_create_room.png")
	cta.expand_icon = true
	cta.custom_minimum_size = Vector2(460, 62)
	NexusTheme.style_primary_cta(cta, NexusTheme.C_ORANGE)
	cta.pressed.connect(_on_submit)
	cta_row.add_child(cta)

func _make_setting_row(icon_path: String, label_txt: String, lbl_w: int = 200) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var ic := TextureRect.new()
	ic.texture = load(icon_path)
	ic.custom_minimum_size = Vector2(22, 22)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.modulate = NexusTheme.C_CYAN
	hb.add_child(ic)
	var l := Label.new()
	l.text = label_txt
	l.custom_minimum_size = Vector2(lbl_w, 0)
	l.add_theme_font_override("font", NexusTheme.font_ui_bold())
	l.add_theme_font_size_override("font_size", 17)
	hb.add_child(l)
	return hb

func _add_stepper(parent: HBoxContainer, on_dec: Callable, on_inc: Callable) -> Label:
	var box := PanelContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.04, 0.11, 0.17, 0.9), Color(0.0, 0.898, 0.937, 0.4), 1, 6))
	parent.add_child(box)
	var hb := HBoxContainer.new()
	box.add_child(hb)
	var b_dec := Button.new(); b_dec.text = "‹"; b_dec.custom_minimum_size = Vector2(44, 34)
	NexusTheme.style_secondary_btn(b_dec)
	b_dec.pressed.connect(func(): if AudioService: AudioService.play_sfx("ui_click"); on_dec.call())
	hb.add_child(b_dec)
	var val := Label.new(); val.size_flags_horizontal = Control.SIZE_EXPAND_FILL; val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.add_theme_font_override("font", NexusTheme.font_numbers()); val.add_theme_font_size_override("font_size", 22)
	hb.add_child(val)
	var b_inc := Button.new(); b_inc.text = "›"; b_inc.custom_minimum_size = Vector2(44, 34)
	NexusTheme.style_secondary_btn(b_inc)
	b_inc.pressed.connect(func(): if AudioService: AudioService.play_sfx("ui_click"); on_inc.call())
	hb.add_child(b_inc)
	return val

func _refresh_ui() -> void:
	for mv in _mode_btns.keys():
		NexusTheme.style_pill_toggle(_mode_btns[mv], int(_rules.mode) == int(mv), NexusTheme.C_TURQUOISE)
	_team_row.visible = (_rules.mode == MatchRulesResource.GameMode.TEAMS)
	for tc in _team_btns.keys():
		NexusTheme.style_pill_toggle(_team_btns[tc], _rules.team_count == int(tc), NexusTheme.C_TURQUOISE)
	_duel_row.visible = (_rules.mode == MatchRulesResource.GameMode.DUEL)
	for bo in _duel_btns.keys():
		NexusTheme.style_pill_toggle(_duel_btns[bo], _rules.duel_best_of == int(bo), NexusTheme.C_TURQUOISE)

	_dur_lbl.text = "%d MIN" % int(_rules.duration_sec / 60)
	_hp_lbl.text = "%d PV" % _rules.initial_hp
	_maxp_lbl.text = "%d JOGADORES" % _rules.max_players
	_target_lbl.text = ("%d PTS" % _rules.score_target) if _rules.score_target > 0 else "SEM META"
	_respawn_lbl.text = ("%d s" % _rules.respawn_delay_sec) if _rules.respawn_enabled else "DESATIVADO"
	_prot_lbl.text = ("%.1f s" % _rules.spawn_protection_sec).replace(".", ",")

	_chk_limited.set_pressed_no_signal(_rules.limited_ammo)
	_chk_team_sw.set_pressed_no_signal(_rules.allow_team_switch)
	_chk_ff.set_pressed_no_signal(_rules.friendly_fire)
	_chk_ff.disabled = (_rules.mode != MatchRulesResource.GameMode.TEAMS)
	_chk_team_sw.disabled = (_rules.mode != MatchRulesResource.GameMode.TEAMS)

	for bid in _blaster_toggles.keys():
		var b := BlasterCatalog.get_blaster(bid)
		NexusTheme.style_pill_toggle(_blaster_toggles[bid], _rules.allowed_blasters.has(bid), b.accent_color)

	_victory_hint_lbl.text = "Condição de vitória: " + _rules.get_victory_condition_text()

func _on_submit() -> void:
	if _room_name_edit != null:
		_rules.room_name = _room_name_edit.text.strip_edges()
		if _rules.room_name.is_empty():
			_rules.room_name = "Arena NEXUS"
	_rules.enforce_mode_constraints()

	if _edit_existing and NetworkService and NetworkService.is_host:
		NetworkService.host_update_rules(_rules)
		if AudioService: AudioService.play_sfx("ui_confirm")
		AppState.go_to("lobby", {}, false)
		return

	var pw := _password_edit.text.strip_edges() if _password_edit != null else ""
	var res := NetworkService.host_room(_rules, pw)
	if not bool(res.get("ok", false)):
		if AudioService: AudioService.play_sfx("ui_error")
		_error_lbl.text = str(res.get("error", "Falha ao abrir sala local."))
		return
	if AudioService: AudioService.play_sfx("ui_confirm")
	AppState.go_to("lobby", {}, true)

func _go_back() -> void:
	if _edit_existing and NetworkService and NetworkService.is_connected_to_room:
		AppState.go_to("lobby", {}, false)
	else:
		AppState.go_to("menu", {}, false)
