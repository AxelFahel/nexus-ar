extends Control

# Lobby — faithfully mirrors Reference Board 1 Panel 2 ("SALA 4821"):
# EQUIPE AZUL & EQUIPE LARANJA (plus EQUIPE VERDE & EQUIPE VIOLETA when 4 teams),
# helmet avatars, nicknames, blaster badges, RTT ping, bound TAG #XX, green PRONTO status,
# switch team, open Arsenal, bind/verify AprilTag card (with physical card/2nd screen explanation),
# QR invite modal (NO password embedded), host rule editor & kick, and glowing orange ▶ INICIAR + 5s countdown!

var _room_title_lbl: Label
var _mode_info_lbl: Label
var _teams_grid: GridContainer
var _status_lbl: Label
var _ready_btn: Button
var _start_btn: Button
var _rules_btn: Button
var _team_switch_btn: Button
var _countdown_overlay: Control
var _countdown_num_lbl: Label
var _countdown_cancel_btn: Button
var _qr_modal: Control
var _card_modal: Control

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_build_ui()
	if NetworkService:
		NetworkService.lobby_updated.connect(_on_lobby_updated)
		NetworkService.countdown_updated.connect(_on_countdown_updated)
		NetworkService.session_closed.connect(_on_session_closed)
	if MatchManager:
		MatchManager.match_started.connect(_on_match_started)
	_refresh_lobby()
	if AppState:
		AppState.register_back_handler(_on_leave_pressed)

func _exit_tree() -> void:
	if NetworkService:
		if NetworkService.lobby_updated.is_connected(_on_lobby_updated): NetworkService.lobby_updated.disconnect(_on_lobby_updated)
		if NetworkService.countdown_updated.is_connected(_on_countdown_updated): NetworkService.countdown_updated.disconnect(_on_countdown_updated)
		if NetworkService.session_closed.is_connected(_on_session_closed): NetworkService.session_closed.disconnect(_on_session_closed)
	if MatchManager and MatchManager.match_started.is_connected(_on_match_started):
		MatchManager.match_started.disconnect(_on_match_started)

func _build_ui() -> void:
	var bg := ColorRect.new(); bg.color = NexusTheme.C_DEEP_BLUE; bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)

	var root_vb := VBoxContainer.new()
	root_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vb.add_theme_constant_override("separation", 8)
	add_child(root_vb)

	root_vb.add_child(NexusTheme.build_top_header("", _on_leave_pressed, true, _show_qr_invite_modal, func(): AppState.go_to("settings")))

	# Centered room banner ("SALA 4821") matching Board 1 Panel 2!
	_room_title_lbl = Label.new()
	_room_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_title_lbl.add_theme_font_override("font", NexusTheme.font_title())
	_room_title_lbl.add_theme_font_size_override("font_size", 36)
	_room_title_lbl.add_theme_color_override("font_color", NexusTheme.C_WHITE)
	root_vb.add_child(_room_title_lbl)

	_mode_info_lbl = Label.new()
	_mode_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_info_lbl.add_theme_font_size_override("font_size", 15)
	_mode_info_lbl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	root_vb.add_child(_mode_info_lbl)

	# Team Panels Grid
	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 24); m.add_theme_constant_override("margin_right", 24)
	root_vb.add_child(m)

	_teams_grid = GridContainer.new()
	_teams_grid.columns = 2
	_teams_grid.add_theme_constant_override("h_separation", 18)
	_teams_grid.add_theme_constant_override("v_separation", 14)
	m.add_child(_teams_grid)

	# Card requirement notice + validation status strip
	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	_status_lbl.add_theme_font_size_override("font_size", 16)
	_status_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	root_vb.add_child(_status_lbl)

	# Action buttons bar + big glowing orange ▶ INICIAR CTA (Board 1 Panel 2!)
	var foot_m := MarginContainer.new()
	foot_m.add_theme_constant_override("margin_left", 24); foot_m.add_theme_constant_override("margin_right", 24); foot_m.add_theme_constant_override("margin_bottom", 14)
	root_vb.add_child(foot_m)

	var f_vb := VBoxContainer.new(); f_vb.add_theme_constant_override("separation", 10); foot_m.add_child(f_vb)

	var util_hb := HBoxContainer.new(); util_hb.alignment = BoxContainer.ALIGNMENT_CENTER; util_hb.add_theme_constant_override("separation", 10); f_vb.add_child(util_hb)

	_team_switch_btn = Button.new(); _team_switch_btn.text = "TROCAR EQUIPE"; _team_switch_btn.custom_minimum_size = Vector2(160, 44)
	NexusTheme.style_secondary_btn(_team_switch_btn)
	_team_switch_btn.pressed.connect(_on_switch_team)
	util_hb.add_child(_team_switch_btn)

	var ars_btn := Button.new(); ars_btn.text = "ARSENAL"; ars_btn.icon = load("res://assets/icons/icon_arsenal.png"); ars_btn.expand_icon = true; ars_btn.custom_minimum_size = Vector2(150, 44)
	NexusTheme.style_secondary_btn(ars_btn)
	ars_btn.pressed.connect(func(): AppState.go_to("arsenal", {"from_lobby": true}))
	util_hb.add_child(ars_btn)

	var card_btn := Button.new(); card_btn.text = "CARTÃO APRILTAG"; card_btn.icon = load("res://assets/icons/icon_tag.png"); card_btn.expand_icon = true; card_btn.custom_minimum_size = Vector2(190, 44)
	NexusTheme.style_secondary_btn(card_btn, NexusTheme.C_TURQUOISE)
	card_btn.pressed.connect(_show_bind_card_modal)
	util_hb.add_child(card_btn)

	var qr_btn := Button.new(); qr_btn.text = "CONVITE QR / IP"; qr_btn.icon = load("res://assets/icons/icon_qr.png"); qr_btn.expand_icon = true; qr_btn.custom_minimum_size = Vector2(175, 44)
	NexusTheme.style_secondary_btn(qr_btn)
	qr_btn.pressed.connect(_show_qr_invite_modal)
	util_hb.add_child(qr_btn)

	_rules_btn = Button.new(); _rules_btn.text = "REGRAS"; _rules_btn.custom_minimum_size = Vector2(120, 44)
	NexusTheme.style_secondary_btn(_rules_btn)
	_rules_btn.pressed.connect(func():
		if NetworkService and NetworkService.is_host:
			AppState.go_to("create_room", {"edit_rules": true})
	)
	util_hb.add_child(_rules_btn)

	var cta_hb := HBoxContainer.new(); cta_hb.alignment = BoxContainer.ALIGNMENT_CENTER; cta_hb.add_theme_constant_override("separation", 18); f_vb.add_child(cta_hb)

	_ready_btn = Button.new(); _ready_btn.text = "✓ MARCAR PRONTO"; _ready_btn.custom_minimum_size = Vector2(260, 58)
	NexusTheme.style_primary_cta(_ready_btn, NexusTheme.C_TURQUOISE)
	_ready_btn.pressed.connect(_on_toggle_ready)
	cta_hb.add_child(_ready_btn)

	_start_btn = Button.new(); _start_btn.text = "  INICIAR"; _start_btn.icon = load("res://assets/icons/icon_play.png"); _start_btn.expand_icon = true; _start_btn.custom_minimum_size = Vector2(300, 58)
	NexusTheme.style_primary_cta(_start_btn, NexusTheme.C_ORANGE)
	_start_btn.pressed.connect(_on_start_pressed)
	cta_hb.add_child(_start_btn)

	# Synchronized 5-second countdown overlay
	_countdown_overlay = ColorRect.new()
	_countdown_overlay.color = Color(0.015, 0.045, 0.08, 0.86)
	_countdown_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_countdown_overlay.visible = false
	add_child(_countdown_overlay)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); _countdown_overlay.add_child(cc)
	var cvb := VBoxContainer.new(); cvb.alignment = BoxContainer.ALIGNMENT_CENTER; cvb.add_theme_constant_override("separation", 12); cc.add_child(cvb)
	var cttl := Label.new(); cttl.text = "INICIANDO PARTIDA EM"; cttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cttl.add_theme_font_override("font", NexusTheme.font_title()); cttl.add_theme_font_size_override("font_size", 28); cttl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	cvb.add_child(cttl)
	_countdown_num_lbl = Label.new(); _countdown_num_lbl.text = "5"; _countdown_num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_num_lbl.add_theme_font_override("font", NexusTheme.font_numbers()); _countdown_num_lbl.add_theme_font_size_override("font_size", 120); _countdown_num_lbl.add_theme_color_override("font_color", NexusTheme.C_ORANGE)
	cvb.add_child(_countdown_num_lbl)
	_countdown_cancel_btn = Button.new(); _countdown_cancel_btn.text = "CANCELAR CONTAGEM"; _countdown_cancel_btn.custom_minimum_size = Vector2(240, 48)
	NexusTheme.style_secondary_btn(_countdown_cancel_btn, NexusTheme.C_RED)
	_countdown_cancel_btn.pressed.connect(func():
		if NetworkService and NetworkService.is_host: NetworkService.cancel_countdown("Cancelada pelo anfitrião.")
		else: NetworkService.request_set_ready(false)
	)
	cvb.add_child(_countdown_cancel_btn)

func _on_lobby_updated(_players: Dictionary, _rules: Dictionary) -> void:
	_refresh_lobby()

func _refresh_lobby() -> void:
	if not NetworkService:
		return
	var rules := NetworkService.current_rules
	_room_title_lbl.text = "SALA %s  —  %s" % [NetworkService.room_code, rules.room_name.to_upper()]
	_mode_info_lbl.text = "%s  •  %d PV  •  %d min  •  %s  •  IP %s:%d" % [
		rules.get_mode_name(), rules.initial_hp, int(rules.duration_sec / 60),
		rules.get_victory_condition_text(), NetworkService.host_ip, NetworkService.host_port,
	]

	for ch in _teams_grid.get_children():
		ch.queue_free()

	var is_team_mode := (rules.mode == MatchRulesResource.GameMode.TEAMS or rules.mode == MatchRulesResource.GameMode.DUEL)
	var team_count := rules.team_count if is_team_mode else 1
	_teams_grid.columns = 2 if team_count >= 2 else 1

	var per_team_cap := maxi(1, int(ceil(float(rules.max_players) / float(team_count))))
	for t in range(team_count):
		var tinfo := NexusTheme.get_team_info(t) if is_team_mode else {"name": "PARTICIPANTES DA ARENA", "color": NexusTheme.C_CYAN, "symbol": "◆"}
		var col: Color = tinfo["color"]
		var team_players: Array[Dictionary] = []
		for pid in NetworkService.players.keys():
			var p: Dictionary = NetworkService.players[pid]
			if not is_team_mode or int(p.get("team", 0)) == t:
				team_players.append(p)

		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.032, 0.095, 0.155, 0.92), col, 2, 12))
		_teams_grid.add_child(panel)

		var pvb := VBoxContainer.new(); pvb.add_theme_constant_override("separation", 8); panel.add_child(pvb)
		# Header bar matching Board 1 Panel 2 ("EQUIPE AZUL   2/4" / "EQUIPE LARANJA   2/4")
		var hdr_p := PanelContainer.new()
		hdr_p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(col.r * 0.45, col.g * 0.45, col.b * 0.45, 0.85), col, 1, 6))
		pvb.add_child(hdr_p)
		var hhb := HBoxContainer.new(); hdr_p.add_child(hhb)
		var tn := Label.new(); tn.text = "%s  %s" % [tinfo["symbol"], tinfo["name"]]; tn.add_theme_font_override("font", NexusTheme.font_title()); tn.add_theme_font_size_override("font_size", 22)
		tn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hhb.add_child(tn)
		var tc_lbl := Label.new(); tc_lbl.text = "%d/%d" % [team_players.size(), per_team_cap if is_team_mode else rules.max_players]
		tc_lbl.add_theme_font_override("font", NexusTheme.font_numbers()); tc_lbl.add_theme_font_size_override("font_size", 22); hhb.add_child(tc_lbl)

		var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; pvb.add_child(sc)
		var list_vb := VBoxContainer.new(); list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; list_vb.add_theme_constant_override("separation", 8); sc.add_child(list_vb)

		for p in team_players:
			list_vb.add_child(_build_player_row(p, col))

	var local_peer := NetworkService.get_local_peer_id()
	var local_p: Dictionary = NetworkService.players.get(local_peer, {})
	var is_ready := bool(local_p.get("ready", false))
	_ready_btn.text = "CANCELAR PRONTIDÃO" if is_ready else "✓ MARCAR PRONTO"
	NexusTheme.style_primary_cta(_ready_btn, NexusTheme.C_GRAY if is_ready else NexusTheme.C_TURQUOISE)

	_team_switch_btn.visible = is_team_mode and (rules.allow_team_switch or NetworkService.is_host)
	_rules_btn.visible = NetworkService.is_host
	_start_btn.visible = NetworkService.is_host

	var check := NetworkService.validate_lobby_for_start()
	_start_btn.disabled = not bool(check["valid"])
	if bool(check["valid"]):
		_status_lbl.text = "Todos prontos com cartões AprilTag distintos! O anfitrião pode iniciar a partida."
		_status_lbl.add_theme_color_override("font_color", NexusTheme.C_GREEN)
	else:
		_status_lbl.text = "%s  (Requisito: cada jogador usa cartão físico impresso ou 2º visor, nunca a própria tela de jogo.)" % str(check["reason"])
		_status_lbl.add_theme_color_override("font_color", NexusTheme.C_ORANGE)

func _build_player_row(p: Dictionary, team_col: Color) -> PanelContainer:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.04, 0.12, 0.18, 0.90), Color(team_col.r, team_col.g, team_col.b, 0.45), 1, 8))
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 12); row.add_child(hb)

	var av := TextureRect.new()
	av.texture = load("res://assets/avatars/%s.png" % str(p.get("avatar_id", "avatar_01")))
	av.custom_minimum_size = Vector2(54, 54)
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(av)

	var info := VBoxContainer.new(); info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(info)
	var host_tag := " [ANFITRIÃO]" if bool(p.get("is_host", false)) else ""
	var nl := Label.new(); nl.text = str(p.get("nickname", "OPERADOR")) + host_tag
	nl.add_theme_font_override("font", NexusTheme.font_title()); nl.add_theme_font_size_override("font_size", 20)
	info.add_child(nl)

	var tid := int(p.get("tag_id", -1))
	var tag_str := ("TAG #%02d" % (tid + 1)) if tid >= 0 else "SEM CARTÃO"
	var sub := Label.new()
	sub.text = "%s / %s  •  %s  •  %dms" % [
		str(p.get("primary_blaster", "pulse")).to_upper(),
		str(p.get("secondary_blaster", "orbit")).to_upper(),
		tag_str, int(p.get("rtt_ms", 0)),
	]
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", NexusTheme.C_CYAN if tid >= 0 else NexusTheme.C_RED)
	info.add_child(sub)

	var ready_flag := bool(p.get("ready", false))
	var r_lbl := Label.new()
	r_lbl.text = "✓ PRONTO" if ready_flag else "AGUARDANDO"
	r_lbl.add_theme_font_override("font", NexusTheme.font_ui_bold())
	r_lbl.add_theme_font_size_override("font_size", 16)
	r_lbl.add_theme_color_override("font_color", NexusTheme.C_GREEN if ready_flag else NexusTheme.C_GRAY)
	hb.add_child(r_lbl)

	if NetworkService.is_host and int(p.get("peer_id", 1)) != 1:
		var kick := Button.new(); kick.text = "×"; kick.custom_minimum_size = Vector2(36, 36)
		NexusTheme.style_secondary_btn(kick, NexusTheme.C_RED)
		var target_id := int(p["peer_id"])
		kick.pressed.connect(func(): NetworkService.host_kick_peer(target_id))
		hb.add_child(kick)
	return row

func _on_switch_team() -> void:
	if not NetworkService: return
	var local_p: Dictionary = NetworkService.players.get(NetworkService.get_local_peer_id(), {})
	var cur := int(local_p.get("team", 0))
	var next := (cur + 1) % maxi(1, NetworkService.current_rules.team_count)
	NetworkService.request_set_team(next)
	if AudioService: AudioService.play_sfx("ui_click")

func _on_toggle_ready() -> void:
	if not NetworkService: return
	var local_p: Dictionary = NetworkService.players.get(NetworkService.get_local_peer_id(), {})
	var next := not bool(local_p.get("ready", false))
	NetworkService.request_set_ready(next)
	if AudioService: AudioService.play_sfx("lobby_ready" if next else "ui_back")

func _on_start_pressed() -> void:
	if not NetworkService or not NetworkService.is_host: return
	if StorageService and not bool(StorageService.settings.get("safety_accepted", false)):
		NexusTheme.show_safety_modal(self, _trigger_host_countdown)
	else:
		_trigger_host_countdown()

func _trigger_host_countdown() -> void:
	var res := NetworkService.host_request_start_countdown()
	if not bool(res.get("ok", false)):
		if AudioService: AudioService.play_sfx("ui_error")
		_status_lbl.text = str(res.get("reason", ""))
		_status_lbl.add_theme_color_override("font_color", NexusTheme.C_RED)

func _on_countdown_updated(seconds_left: float, active: bool, reason: String) -> void:
	_countdown_overlay.visible = active
	if active:
		var n := maxi(1, int(ceil(seconds_left)))
		_countdown_num_lbl.text = str(n)
		if AudioService: AudioService.play_sfx("countdown_tick")
	elif not reason.is_empty() and reason != "start":
		_status_lbl.text = "Contagem cancelada: " + reason
		_status_lbl.add_theme_color_override("font_color", NexusTheme.C_ORANGE)

func _on_match_started(_snap: Dictionary) -> void:
	if AudioService: AudioService.play_sfx("countdown_go")
	AppState.go_to("match", {}, false)

func _on_session_closed(_code: String, msg: String) -> void:
	AppState.go_to("menu", {"notice": msg}, false)

func _on_leave_pressed() -> void:
	if NetworkService:
		NetworkService.leave_room(false)
	AppState.go_to("menu", {}, false)

func _show_qr_invite_modal() -> void:
	if _qr_modal != null and is_instance_valid(_qr_modal):
		_qr_modal.queue_free()
	var overlay := ColorRect.new(); overlay.color = Color(0.015, 0.04, 0.075, 0.85); overlay.set_anchors_preset(Control.PRESET_FULL_RECT); overlay.z_index = 80
	add_child(overlay); _qr_modal = overlay
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); overlay.add_child(cc)
	var card := PanelContainer.new(); card.custom_minimum_size = Vector2(460, 490)
	card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.035, 0.095, 0.155, 0.96), NexusTheme.C_CYAN, 2, 12))
	cc.add_child(card)
	var vb := VBoxContainer.new(); vb.alignment = BoxContainer.ALIGNMENT_CENTER; vb.add_theme_constant_override("separation", 10); card.add_child(vb)

	var t := Label.new(); t.text = "CONVITE QR OFFLINE (SALA %s)" % NetworkService.room_code; t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", NexusTheme.font_title()); t.add_theme_font_size_override("font_size", 22); t.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	vb.add_child(t)

	# NEVER includes password!
	var payload := QrCodeGenerator.build_invite_payload(NetworkService.room_code, NetworkService.host_ip, NetworkService.host_port, NetworkService.current_rules.has_password)
	var qr_img := TextureRect.new()
	qr_img.texture = QrCodeGenerator.generate_qr_texture(payload, 260)
	qr_img.custom_minimum_size = Vector2(260, 260)
	qr_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; qr_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	qr_img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(qr_img)

	var info := Label.new()
	info.text = "IP: %s  •  Porta: %d\nPayload: %s\n(A senha da sala nunca é gravada no QR.)" % [NetworkService.host_ip, NetworkService.host_port, payload]
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.add_theme_font_size_override("font_size", 14)
	vb.add_child(info)

	var hb := HBoxContainer.new(); hb.alignment = BoxContainer.ALIGNMENT_CENTER; hb.add_theme_constant_override("separation", 12); vb.add_child(hb)
	var copy_b := Button.new(); copy_b.text = "COPIAR CONVITE"; NexusTheme.style_secondary_btn(copy_b, NexusTheme.C_TURQUOISE)
	copy_b.pressed.connect(func(): DisplayServer.clipboard_set(payload); if AudioService: AudioService.play_sfx("ui_confirm"))
	hb.add_child(copy_b)
	var close_b := Button.new(); close_b.text = "FECHAR"; NexusTheme.style_primary_cta(close_b, NexusTheme.C_ORANGE)
	close_b.pressed.connect(func(): overlay.queue_free())
	hb.add_child(close_b)

func _show_bind_card_modal() -> void:
	if _card_modal != null and is_instance_valid(_card_modal):
		_card_modal.queue_free()
	var overlay := ColorRect.new(); overlay.color = Color(0.015, 0.04, 0.075, 0.86); overlay.set_anchors_preset(Control.PRESET_FULL_RECT); overlay.z_index = 80
	add_child(overlay); _card_modal = overlay
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); overlay.add_child(cc)
	var card := PanelContainer.new(); card.custom_minimum_size = Vector2(720, 460)
	card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.035, 0.095, 0.155, 0.96), NexusTheme.C_TURQUOISE, 2, 12))
	cc.add_child(card)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); card.add_child(vb)

	var t := Label.new(); t.text = "VINCULAR CARTÃO APRILTAG (tag36h11)"; t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", NexusTheme.font_title()); t.add_theme_font_size_override("font_size", 22); t.add_theme_color_override("font_color", NexusTheme.C_TURQUOISE)
	vb.add_child(t)

	var desc := Label.new()
	desc.text = "Selecione o número do cartão impresso (ou exibido em um segundo visor de teste) vinculado a você nesta sessão. O celular da partida permanece com a câmera voltada ao ambiente."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; desc.add_theme_font_size_override("font_size", 14); desc.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	vb.add_child(desc)

	var grid := GridContainer.new(); grid.columns = 4; grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10); vb.add_child(grid)
	var used_by_other: Dictionary = {}
	var my_peer := NetworkService.get_local_peer_id()
	var my_tag := int(NetworkService.players.get(my_peer, {}).get("tag_id", -1))
	for pid in NetworkService.players.keys():
		if int(pid) != my_peer:
			used_by_other[int(NetworkService.players[pid].get("tag_id", -1))] = str(NetworkService.players[pid].get("nickname", ""))

	for tid in range(16):
		var b := Button.new()
		var taken := used_by_other.has(tid)
		b.text = ("TAG #%02d\n(%s)" % [tid + 1, used_by_other[tid]]) if taken else ("TAG #%02d" % (tid + 1))
		b.disabled = taken
		b.custom_minimum_size = Vector2(150, 54)
		NexusTheme.style_pill_toggle(b, tid == my_tag, NexusTheme.C_TURQUOISE)
		var tag_choice := tid
		b.pressed.connect(func():
			if StorageService:
				StorageService.profile["preferred_tag_id"] = tag_choice
				StorageService.save_profile()
			NetworkService.request_bind_tag(tag_choice)
			if AudioService: AudioService.play_sfx("ui_confirm")
			overlay.queue_free()
		)
		grid.add_child(b)

	var hb := HBoxContainer.new(); hb.alignment = BoxContainer.ALIGNMENT_CENTER; hb.add_theme_constant_override("separation", 12); vb.add_child(hb)
	var studio_b := Button.new(); studio_b.text = "ABRIR ESTÚDIO / TESTAR LEITURA"; NexusTheme.style_secondary_btn(studio_b, NexusTheme.C_CYAN)
	studio_b.pressed.connect(func(): overlay.queue_free(); AppState.go_to("cards", {"from_lobby": true}))
	hb.add_child(studio_b)
	var close_b := Button.new(); close_b.text = "FECHAR"; NexusTheme.style_primary_cta(close_b, NexusTheme.C_ORANGE)
	close_b.pressed.connect(func(): overlay.queue_free())
	hb.add_child(close_b)
