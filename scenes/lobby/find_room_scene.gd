extends Control

# Entrar na Sala — LAN UDP discovery list, short code search, offline QR invite parser, manual IP:Port,
# and actionable Portuguese error recovery for every network/auth edge case (Section 06).

var _rooms_box: VBoxContainer
var _empty_lbl: Label
var _code_edit: LineEdit
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _pw_edit: LineEdit
var _qr_edit: LineEdit
var _status_lbl: Label
var _status_panel: PanelContainer

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_build_ui()
	if NetworkService:
		NetworkService.discovery.rooms_updated.connect(_on_rooms_updated)
		NetworkService.joined_room.connect(_on_joined_room)
		NetworkService.join_failed.connect(_on_join_failed)
		NetworkService.discovery.start_scanning()
	if AppState:
		AppState.register_back_handler(_go_back)

func _exit_tree() -> void:
	if NetworkService:
		if NetworkService.discovery.rooms_updated.is_connected(_on_rooms_updated):
			NetworkService.discovery.rooms_updated.disconnect(_on_rooms_updated)
		if NetworkService.joined_room.is_connected(_on_joined_room):
			NetworkService.joined_room.disconnect(_on_joined_room)
		if NetworkService.join_failed.is_connected(_on_join_failed):
			NetworkService.join_failed.disconnect(_on_join_failed)
		NetworkService.discovery.stop_scanning()

func _build_ui() -> void:
	var bg := ColorRect.new(); bg.color = NexusTheme.C_DEEP_BLUE; bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)

	var root_vb := VBoxContainer.new()
	root_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vb.add_theme_constant_override("separation", 10)
	add_child(root_vb)

	root_vb.add_child(NexusTheme.build_top_header("ENTRAR NA SALA (REDE LOCAL)", _go_back, true, func(): AppState.go_to("profile"), func(): AppState.go_to("settings")))

	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 24); m.add_theme_constant_override("margin_right", 24); m.add_theme_constant_override("margin_bottom", 18)
	root_vb.add_child(m)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	m.add_child(cols)

	# Left: Discovered LAN Rooms + Short Code Lookup
	var left_p := PanelContainer.new()
	left_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_p.size_flags_stretch_ratio = 1.45
	left_p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, NexusTheme.C_CYAN, 2, 12))
	cols.add_child(left_p)
	var lvb := VBoxContainer.new(); lvb.add_theme_constant_override("separation", 10); left_p.add_child(lvb)

	var top_bar := HBoxContainer.new(); top_bar.add_theme_constant_override("separation", 8); lvb.add_child(top_bar)
	var ttl := Label.new(); ttl.text = "SALAS DESCOBERTAS NO WI-FI"; ttl.add_theme_font_override("font", NexusTheme.font_title()); ttl.add_theme_font_size_override("font_size", 20); ttl.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(ttl)

	var ref_btn := Button.new(); ref_btn.text = "ATUALIZAR"; ref_btn.custom_minimum_size = Vector2(130, 40)
	NexusTheme.style_secondary_btn(ref_btn)
	ref_btn.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_click")
		if NetworkService: NetworkService.discovery.send_discovery_probe()
		_set_status("Buscando salas na rede Wi-Fi local...", NexusTheme.C_CYAN)
	)
	top_bar.add_child(ref_btn)

	# Short Room Code search row
	var code_hb := HBoxContainer.new(); code_hb.add_theme_constant_override("separation", 8); lvb.add_child(code_hb)
	_code_edit = LineEdit.new(); _code_edit.placeholder_text = "Código curto da sala (ex: 4821)"; _code_edit.max_length = 8; _code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_hb.add_child(_code_edit)
	var code_btn := Button.new(); code_btn.text = "ENTRAR POR CÓDIGO"; code_btn.custom_minimum_size = Vector2(210, 42)
	NexusTheme.style_primary_cta(code_btn, NexusTheme.C_TURQUOISE)
	code_btn.pressed.connect(_on_find_by_code)
	code_hb.add_child(code_btn)

	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; lvb.add_child(sc)
	_rooms_box = VBoxContainer.new(); _rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _rooms_box.add_theme_constant_override("separation", 8); sc.add_child(_rooms_box)

	_empty_lbl = Label.new()
	_empty_lbl.text = "Nenhuma sala encontrada ainda.\nVerifique se o celular anfitrião criou uma sala na mesma rede Wi-Fi ou conecte via IP/QR ao lado."
	_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	_rooms_box.add_child(_empty_lbl)

	# Right: Manual IP/Port + QR Invite + Password
	var right_p := PanelContainer.new()
	right_p.custom_minimum_size = Vector2(430, 0)
	right_p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, Color(0.0, 0.898, 0.937, 0.5), 2, 12))
	cols.add_child(right_p)
	var rvb := VBoxContainer.new(); rvb.add_theme_constant_override("separation", 10); right_p.add_child(rvb)

	var rt := Label.new(); rt.text = "CONEXÃO DIRETA OU CONVITE QR"; rt.add_theme_font_override("font", NexusTheme.font_title()); rt.add_theme_font_size_override("font_size", 20); rt.add_theme_color_override("font_color", NexusTheme.C_ORANGE)
	rvb.add_child(rt)

	var l_ip := Label.new(); l_ip.text = "ENDEREÇO IP E PORTA DO ANFITRIÃO"; l_ip.add_theme_font_size_override("font_size", 14); l_ip.add_theme_color_override("font_color", NexusTheme.C_GRAY); rvb.add_child(l_ip)
	var ip_hb := HBoxContainer.new(); ip_hb.add_theme_constant_override("separation", 8); rvb.add_child(ip_hb)
	_ip_edit = LineEdit.new()
	_ip_edit.text = str(StorageService.settings.get("last_manual_ip", "192.168.1.100")) if StorageService else "192.168.1.100"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_hb.add_child(_ip_edit)
	_port_edit = LineEdit.new()
	_port_edit.text = str(int(StorageService.settings.get("last_manual_port", 45900))) if StorageService else "45900"
	_port_edit.custom_minimum_size = Vector2(96, 0)
	ip_hb.add_child(_port_edit)

	var l_pw := Label.new(); l_pw.text = "SENHA DA SALA (SE PROTEGIDA POR CADEADO)"; l_pw.add_theme_font_size_override("font_size", 14); l_pw.add_theme_color_override("font_color", NexusTheme.C_GRAY); rvb.add_child(l_pw)
	_pw_edit = LineEdit.new(); _pw_edit.placeholder_text = "Deixe vazio se sala aberta"; _pw_edit.secret = true; rvb.add_child(_pw_edit)

	var join_btn := Button.new(); join_btn.text = "CONECTAR POR IP"; join_btn.custom_minimum_size = Vector2(0, 50)
	NexusTheme.style_primary_cta(join_btn, NexusTheme.C_ORANGE)
	join_btn.pressed.connect(_on_manual_join)
	rvb.add_child(join_btn)

	var sep := HSeparator.new(); rvb.add_child(sep)

	var l_qr := Label.new(); l_qr.text = "CONVITE QR OFFLINE (SEM SENHA NO QR)"; l_qr.add_theme_font_size_override("font_size", 14); l_qr.add_theme_color_override("font_color", NexusTheme.C_CYAN); rvb.add_child(l_qr)
	_qr_edit = LineEdit.new(); _qr_edit.placeholder_text = "Cole dados do QR (NEXUSAR|v1|4821|192.168.x.x|45900|0)"; rvb.add_child(_qr_edit)
	var qr_btn := Button.new(); qr_btn.text = "  USAR CONVITE QR"; qr_btn.icon = load("res://assets/icons/icon_qr.png"); qr_btn.expand_icon = true; qr_btn.custom_minimum_size = Vector2(0, 46)
	NexusTheme.style_secondary_btn(qr_btn, NexusTheme.C_TURQUOISE)
	qr_btn.pressed.connect(_on_qr_join)
	rvb.add_child(qr_btn)

	_status_panel = PanelContainer.new()
	_status_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.04, 0.11, 0.17, 0.9), NexusTheme.C_CYAN, 1, 8))
	rvb.add_child(_status_panel)
	_status_lbl = Label.new()
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.text = "Dica: o anfitrião e os clientes precisam estar conectados ao mesmo roteador Wi-Fi (não precisa de internet)."
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_panel.add_child(_status_lbl)

func _on_rooms_updated(rooms: Array[Dictionary]) -> void:
	for ch in _rooms_box.get_children():
		ch.queue_free()
	if rooms.is_empty():
		_empty_lbl = Label.new()
		_empty_lbl.text = "Nenhuma sala ativa descoberta na rede local."
		_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_empty_lbl.add_theme_color_override("font_color", NexusTheme.C_GRAY)
		_rooms_box.add_child(_empty_lbl)
		return
	for r in rooms:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.045, 0.13, 0.20, 0.92), NexusTheme.C_CYAN, 1, 8))
		var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 12); card.add_child(hb)

		var info_vb := VBoxContainer.new(); info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(info_vb)
		var l1 := Label.new()
		var lock_txt := "🔒 " if bool(r.get("has_password", false)) else ""
		l1.text = "%s%s  [SALA %s]" % [lock_txt, str(r.get("room_name", "Sala")), str(r.get("room_code", "----"))]
		l1.add_theme_font_override("font", NexusTheme.font_title()); l1.add_theme_font_size_override("font_size", 20)
		info_vb.add_child(l1)

		var l2 := Label.new()
		l2.text = "Anfitrião: %s  •  %s  •  %d/%d  •  %dms" % [
			str(r.get("host_name", "?")), str(r.get("mode_name", "Equipes")),
			int(r.get("players_count", 1)), int(r.get("max_players", 8)), int(r.get("latency_ms", 0)),
		]
		l2.add_theme_color_override("font_color", NexusTheme.C_GRAY); l2.add_theme_font_size_override("font_size", 15)
		info_vb.add_child(l2)

		var btn := Button.new()
		btn.text = "ENTRAR"
		btn.custom_minimum_size = Vector2(126, 46)
		NexusTheme.style_primary_cta(btn, NexusTheme.C_ORANGE)
		var rip := str(r.get("ip", ""))
		var rport := int(r.get("port", 45900))
		btn.pressed.connect(func(): _attempt_join(rip, rport))
		hb.add_child(btn)
		_rooms_box.add_child(card)

func _on_find_by_code() -> void:
	var code := _code_edit.text.strip_edges().to_upper()
	if code.is_empty():
		_set_status("Informe o código de 4 dígitos exibido na sala do anfitrião.", NexusTheme.C_ORANGE)
		return
	var found := NetworkService.discovery.find_room_by_code(code) if NetworkService else {}
	if found.is_empty():
		if AudioService: AudioService.play_sfx("ui_error")
		_set_status("Código '%s' não encontrado entre as salas descobertas. Toque em ATUALIZAR ou use IP manual." % code, NexusTheme.C_RED)
		return
	_attempt_join(str(found["ip"]), int(found["port"]))

func _on_manual_join() -> void:
	var ip := _ip_edit.text.strip_edges()
	var port := int(_port_edit.text.strip_edges())
	if StorageService:
		StorageService.settings["last_manual_ip"] = ip
		StorageService.settings["last_manual_port"] = port
		StorageService.save_settings()
	_attempt_join(ip, port)

func _on_qr_join() -> void:
	var parsed := QrCodeGenerator.parse_invite_payload(_qr_edit.text)
	if not bool(parsed.get("valid", false)):
		if AudioService: AudioService.play_sfx("ui_error")
		_set_status(str(parsed.get("error", "Convite QR inválido.")), NexusTheme.C_RED)
		return
	if bool(parsed.get("has_password", false)) and _pw_edit.text.strip_edges().is_empty():
		_ip_edit.text = str(parsed["ip"])
		_port_edit.text = str(parsed["port"])
		_set_status("Convite QR carregado (Sala %s). Esta sala exige senha — digite acima e toque em CONECTAR." % str(parsed["room_code"]), NexusTheme.C_ORANGE)
		return
	_attempt_join(str(parsed["ip"]), int(parsed["port"]))

func _attempt_join(ip: String, port: int) -> void:
	if AudioService: AudioService.play_sfx("ui_click")
	_set_status("Conectando a %s:%d..." % [ip, port], NexusTheme.C_CYAN)
	var res := NetworkService.join_room(ip, port, _pw_edit.text.strip_edges())
	if not bool(res.get("ok", false)):
		_set_status(str(res.get("error", "Falha ao conectar.")), NexusTheme.C_RED)

func _on_joined_room(info: Dictionary) -> void:
	if AudioService: AudioService.play_sfx("lobby_join")
	if bool(info.get("reconnected_to_match", false)):
		AppState.go_to("match", {}, false)
	else:
		AppState.go_to("lobby", {}, false)

func _on_join_failed(_code: String, msg: String) -> void:
	if AudioService: AudioService.play_sfx("ui_error")
	_set_status(msg, NexusTheme.C_RED)

func _set_status(msg: String, col: Color) -> void:
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override("font_color", col)
	_status_panel.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.04, 0.10, 0.16, 0.92), col, 1, 8))

func _go_back() -> void:
	AppState.go_to("menu", {}, false)
