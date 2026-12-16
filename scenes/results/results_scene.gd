extends Control

# Dedicated VITÓRIA / DERROTA / EMPATE results screen with animated emblem, audio & PT-BR voiceover,
# MVP showcase (pre-victory-bonus), full ranking table, and actions:
# Jogar novamente, Voltar ao lobby, Alterar equipamento, Menu principal (Section 15).

func _ready() -> void:
	theme = NexusTheme.build_theme()
	var summary := AppState.last_match_summary if AppState else {}
	_build_ui(summary)
	_play_result_audio(summary)
	if AppState:
		AppState.register_back_handler(func(): _go_menu())

func _play_result_audio(s: Dictionary) -> void:
	if not AudioService:
		return
	var outcome := str(s.get("local_outcome", "draw"))
	if outcome == "victory":
		AudioService.play_sfx("victory_fanfare")
	elif outcome == "defeat":
		AudioService.play_sfx("defeat_sting")
	else:
		AudioService.play_sfx("draw_sting")

	if bool(s.get("is_draw", false)):
		AudioService.play_voice("match_end")
	elif int(s.get("mode", 0)) == MatchRulesResource.GameMode.TEAMS:
		var wt := int(s.get("winner_team", -1))
		match wt:
			0: AudioService.play_voice("blue_wins")
			1: AudioService.play_voice("orange_wins")
			2: AudioService.play_voice("green_wins")
			3: AudioService.play_voice("purple_wins")
			_: AudioService.play_voice("match_end")
	else:
		AudioService.play_voice("match_end")

func _build_ui(s: Dictionary) -> void:
	var outcome := str(s.get("local_outcome", "draw"))
	var banner_txt := "EMPATE"
	var banner_col := NexusTheme.C_CYAN
	if outcome == "victory":
		banner_txt = "VITÓRIA"
		banner_col = NexusTheme.C_TURQUOISE
	elif outcome == "defeat":
		banner_txt = "DERROTA"
		banner_col = NexusTheme.C_RED

	var bg := ColorRect.new(); bg.color = NexusTheme.C_DEEP_BLUE; bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)

	var root_vb := VBoxContainer.new()
	root_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vb.add_theme_constant_override("separation", 10)
	add_child(root_vb)

	root_vb.add_child(NexusTheme.build_top_header("RESULTADO DA PARTIDA", _go_menu))

	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 24); m.add_theme_constant_override("margin_right", 24); m.add_theme_constant_override("margin_bottom", 14)
	root_vb.add_child(m)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12); m.add_child(vb)

	# Outcome hero banner + MVP card side by side
	var hero_hb := HBoxContainer.new(); hero_hb.add_theme_constant_override("separation", 18); vb.add_child(hero_hb)

	var out_card := PanelContainer.new()
	out_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out_card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.035, 0.10, 0.16, 0.94), banner_col, 3, 12, Color(banner_col.r, banner_col.g, banner_col.b, 0.38), 12))
	hero_hb.add_child(out_card)
	var ovb := VBoxContainer.new(); ovb.alignment = BoxContainer.ALIGNMENT_CENTER; ovb.add_theme_constant_override("separation", 4); out_card.add_child(ovb)

	var em := TextureRect.new()
	em.texture = load("res://assets/branding/nexus_mark.png")
	em.custom_minimum_size = Vector2(56, 56); em.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; em.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	em.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; em.modulate = banner_col
	ovb.add_child(em)

	var ttl := Label.new(); ttl.text = banner_txt; ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.add_theme_font_override("font", NexusTheme.font_title()); ttl.add_theme_font_size_override("font_size", 52); ttl.add_theme_color_override("font_color", banner_col)
	ovb.add_child(ttl)

	var sub_txt := "%s  •  Duração: %ds" % [str(s.get("mode_name", "Partida")), int(s.get("duration_played_sec", 0))]
	if int(s.get("mode", 0)) == MatchRulesResource.GameMode.TEAMS:
		var ts: Dictionary = s.get("team_scores", {})
		sub_txt += "  •  Azul %d × %d Laranja" % [int(ts.get(0, 0)), int(ts.get(1, 0))]
	var sub := Label.new(); sub.text = sub_txt; sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", NexusTheme.C_GRAY)
	ovb.add_child(sub)

	# MVP Card (strictly calculated BEFORE victory bonus!)
	var mvp: Dictionary = s.get("mvp", {})
	var mvp_card := PanelContainer.new()
	mvp_card.custom_minimum_size = Vector2(360, 0)
	mvp_card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(Color(0.05, 0.13, 0.20, 0.94), NexusTheme.C_ORANGE, 2, 12))
	hero_hb.add_child(mvp_card)
	var mhb := HBoxContainer.new(); mhb.add_theme_constant_override("separation", 12); mvp_card.add_child(mhb)
	var mav := TextureRect.new()
	mav.texture = load("res://assets/avatars/%s.png" % str(mvp.get("avatar_id", "avatar_01")))
	mav.custom_minimum_size = Vector2(96, 96); mav.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; mav.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mhb.add_child(mav)
	var mvb := VBoxContainer.new(); mvb.alignment = BoxContainer.ALIGNMENT_CENTER; mvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; mhb.add_child(mvb)
	var mt := Label.new(); mt.text = "★ MVP DA PARTIDA"; mt.add_theme_font_override("font", NexusTheme.font_title()); mt.add_theme_font_size_override("font_size", 18); mt.add_theme_color_override("font_color", NexusTheme.C_ORANGE)
	mvb.add_child(mt)
	var mn := Label.new(); mn.text = str(mvp.get("nickname", "—")); mn.add_theme_font_override("font", NexusTheme.font_title()); mn.add_theme_font_size_override("font_size", 26)
	mvb.add_child(mn)
	var ms := Label.new()
	ms.text = "%d pts (pré-bônus)\n%d Elim • %d Assis • %.0f%% Prec." % [
		int(mvp.get("points_base", 0)), int(mvp.get("eliminations", 0)), int(mvp.get("assists", 0)), float(mvp.get("accuracy_pct", 0.0))
	]
	ms.add_theme_font_size_override("font_size", 15); ms.add_theme_color_override("font_color", NexusTheme.C_CYAN)
	mvb.add_child(ms)

	# Full Ranking Table
	var tbl_card := PanelContainer.new()
	tbl_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tbl_card.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, Color(0.0, 0.898, 0.937, 0.45), 2, 12))
	vb.add_child(tbl_card)
	var tvb := VBoxContainer.new(); tvb.add_theme_constant_override("separation", 6); tbl_card.add_child(tvb)

	var col_hdr := HBoxContainer.new()
	for pair in [["#", 36], ["OPERADOR", 230], ["EQUIPE", 120], ["BASE", 84], ["BÔNUS", 84], ["TOTAL", 90], ["ELIM", 66], ["ASSIS", 66], ["SOFR", 66], ["PREC.", 80]]:
		var l := Label.new(); l.text = str(pair[0]); l.custom_minimum_size = Vector2(int(pair[1]), 0)
		l.add_theme_font_override("font", NexusTheme.font_ui_bold()); l.add_theme_font_size_override("font_size", 15); l.add_theme_color_override("font_color", NexusTheme.C_GRAY)
		col_hdr.add_child(l)
	tvb.add_child(col_hdr)

	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; tvb.add_child(sc)
	var rows_vb := VBoxContainer.new(); rows_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; rows_vb.add_theme_constant_override("separation", 6); sc.add_child(rows_vb)

	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	var rank_n := 1
	for r in s.get("ranking", []):
		var is_local := int(r.get("peer_id", -1)) == local_peer
		var tinfo := NexusTheme.get_team_info(int(r.get("team", 0)))
		var rp := PanelContainer.new()
		rp.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(
			Color(0.0, 0.24, 0.32, 0.78) if is_local else Color(0.04, 0.11, 0.17, 0.80),
			NexusTheme.C_TURQUOISE if is_local else Color(0.25, 0.4, 0.5, 0.35), 2 if is_local else 1, 6
		))
		var rhb := HBoxContainer.new(); rp.add_child(rhb)
		var star := " ★" if bool(r.get("is_mvp", false)) else ""
		for item in [
			[str(rank_n), 36, NexusTheme.C_CYAN],
			[str(r.get("nickname", "?")) + star, 230, NexusTheme.C_WHITE],
			["%s %s" % [tinfo["symbol"], tinfo["short"]], 120, tinfo["color"]],
			[str(int(r.get("points_base", 0))), 84, NexusTheme.C_WHITE],
			["+%d" % int(r.get("victory_bonus", 0)), 84, NexusTheme.C_ORANGE if int(r.get("victory_bonus", 0)) > 0 else NexusTheme.C_GRAY],
			[str(int(r.get("points_total", 0))), 90, NexusTheme.C_TURQUOISE],
			[str(int(r.get("eliminations", 0))), 66, NexusTheme.C_WHITE],
			[str(int(r.get("assists", 0))), 66, NexusTheme.C_WHITE],
			[str(int(r.get("deaths", 0))), 66, NexusTheme.C_GRAY],
			["%.0f%%" % float(r.get("accuracy_pct", 0.0)), 80, NexusTheme.C_WHITE],
		]:
			var l := Label.new(); l.text = str(item[0]); l.custom_minimum_size = Vector2(int(item[1]), 0)
			l.add_theme_font_override("font", NexusTheme.font_ui_bold()); l.add_theme_font_size_override("font_size", 16); l.add_theme_color_override("font_color", item[2])
			rhb.add_child(l)
		rows_vb.add_child(rp)
		rank_n += 1

	# Action buttons (Jogar novamente, Voltar ao lobby, Alterar equipamento, Menu principal)
	var act_hb := HBoxContainer.new(); act_hb.alignment = BoxContainer.ALIGNMENT_CENTER; act_hb.add_theme_constant_override("separation", 14); vb.add_child(act_hb)

	if NetworkService and NetworkService.is_connected_to_room:
		var rematch := Button.new(); rematch.text = "JOGAR NOVAMENTE"; rematch.custom_minimum_size = Vector2(210, 52)
		NexusTheme.style_primary_cta(rematch, NexusTheme.C_ORANGE)
		rematch.pressed.connect(func():
			if NetworkService.is_host:
				NetworkService.host_return_to_lobby()
			AppState.go_to("lobby", {}, false)
		)
		act_hb.add_child(rematch)

		var lob := Button.new(); lob.text = "VOLTAR AO LOBBY"; lob.custom_minimum_size = Vector2(190, 52)
		NexusTheme.style_secondary_btn(lob, NexusTheme.C_TURQUOISE)
		lob.pressed.connect(func():
			if NetworkService.is_host:
				NetworkService.host_return_to_lobby()
			AppState.go_to("lobby", {}, false)
		)
		act_hb.add_child(lob)

	var eq := Button.new(); eq.text = "ALTERAR EQUIPAMENTO"; eq.custom_minimum_size = Vector2(220, 52)
	NexusTheme.style_secondary_btn(eq, NexusTheme.C_CYAN)
	eq.pressed.connect(func(): AppState.go_to("arsenal", {"from_lobby": NetworkService and NetworkService.is_connected_to_room}, true))
	act_hb.add_child(eq)

	var menu_b := Button.new(); menu_b.text = "MENU PRINCIPAL"; menu_b.custom_minimum_size = Vector2(190, 52)
	NexusTheme.style_secondary_btn(menu_b, NexusTheme.C_GRAY)
	menu_b.pressed.connect(_go_menu)
	act_hb.add_child(menu_b)

func _go_menu() -> void:
	if NetworkService and NetworkService.is_connected_to_room:
		NetworkService.leave_room(false)
	AppState.go_to("menu", {}, false)
