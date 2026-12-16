extends Control

var _list_vb: VBoxContainer
var _detail_lbl: RichTextLabel

func _ready() -> void:
	theme = NexusTheme.build_theme()
	_build_ui()
	_populate_history()
	if AppState:
		AppState.register_back_handler(func(): AppState.go_to("menu", {}, false))

func _build_ui() -> void:
	var bg := ColorRect.new(); bg.color = NexusTheme.C_DEEP_BLUE; bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var root_vb := VBoxContainer.new(); root_vb.set_anchors_preset(Control.PRESET_FULL_RECT); root_vb.add_theme_constant_override("separation", 10); add_child(root_vb)

	root_vb.add_child(NexusTheme.build_top_header("HISTÓRICO E ESTATÍSTICAS", func(): AppState.go_to("menu", {}, false), false, func(): AppState.go_to("profile"), func(): AppState.go_to("settings")))

	var m := MarginContainer.new(); m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 24); m.add_theme_constant_override("margin_right", 24); m.add_theme_constant_override("margin_bottom", 18)
	root_vb.add_child(m)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12); m.add_child(vb)

	# Aggregate multiplayer summary strip
	var st: Dictionary = StorageService.profile.get("stats", {}) if StorageService else {}
	var sum_p := PanelContainer.new()
	sum_p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, NexusTheme.C_CYAN, 2, 10))
	vb.add_child(sum_p)
	var shb := HBoxContainer.new(); shb.add_theme_constant_override("separation", 20); sum_p.add_child(shb)
	for item in [
		["PARTIDAS", str(int(st.get("matches_played", 0)))],
		["VITÓRIAS", str(int(st.get("wins", 0)))],
		["DERROTAS", str(int(st.get("losses", 0)))],
		["EMPATES", str(int(st.get("draws", 0)))],
		["PONTOS", str(int(st.get("total_points", 0)))],
		["ELIMINAÇÕES", str(int(st.get("total_eliminations", 0)))],
		["PRECISÃO", "%.0f%%" % (StorageService.get_local_accuracy_percent() if StorageService else 0.0)],
	]:
		var b := VBoxContainer.new(); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l1 := Label.new(); l1.text = item[0]; l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l1.add_theme_font_size_override("font_size", 13); l1.add_theme_color_override("font_color", NexusTheme.C_GRAY)
		var l2 := Label.new(); l2.text = item[1]; l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l2.add_theme_font_override("font", NexusTheme.font_numbers()); l2.add_theme_font_size_override("font_size", 28); l2.add_theme_color_override("font_color", NexusTheme.C_TURQUOISE)
		b.add_child(l1); b.add_child(l2); shb.add_child(b)

	# Split: Left match list + Right detail view
	var cols := HBoxContainer.new(); cols.size_flags_vertical = Control.SIZE_EXPAND_FILL; cols.add_theme_constant_override("separation", 16); vb.add_child(cols)

	var left_p := PanelContainer.new(); left_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, Color(0.0, 0.898, 0.937, 0.45), 2, 10))
	cols.add_child(left_p)
	var sc := ScrollContainer.new(); left_p.add_child(sc)
	_list_vb = VBoxContainer.new(); _list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _list_vb.add_theme_constant_override("separation", 8); sc.add_child(_list_vb)

	var right_p := PanelContainer.new(); right_p.custom_minimum_size = Vector2(460, 0)
	right_p.add_theme_stylebox_override("panel", NexusTheme.make_panel_style(NexusTheme.C_GLASS_DARK, NexusTheme.C_ORANGE, 2, 10))
	cols.add_child(right_p)
	_detail_lbl = RichTextLabel.new()
	_detail_lbl.bbcode_enabled = true
	_detail_lbl.text = "[color=#89A0AF]Selecione uma partida à esquerda para consultar o placar completo e o MVP.[/color]"
	right_p.add_child(_detail_lbl)

func _populate_history() -> void:
	var list: Array = StorageService.history if StorageService else []
	if list.is_empty():
		var e := Label.new()
		e.text = "Nenhuma partida multijogador concluída registrada ainda.\nCrie ou entre em uma sala Wi-Fi para gravar seu histórico local."
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		e.add_theme_color_override("font_color", NexusTheme.C_GRAY)
		_list_vb.add_child(e)
		return
	for rec in list:
		var out := str(rec.get("local_outcome", "draw"))
		var col := NexusTheme.C_TURQUOISE if out == "victory" else (NexusTheme.C_RED if out == "defeat" else NexusTheme.C_CYAN)
		var out_lbl := "VITÓRIA" if out == "victory" else ("DERROTA" if out == "defeat" else "EMPATE")
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 62)
		btn.text = "  [%s]  %s  •  %d pts  •  %s" % [out_lbl, str(rec.get("mode_name", "Partida")), int(rec.get("local_points", 0)), str(rec.get("timestamp", ""))]
		NexusTheme.style_secondary_btn(btn, col)
		btn.pressed.connect(func(): _show_details(rec))
		_list_vb.add_child(btn)
	_show_details(list[0])

func _show_details(rec: Dictionary) -> void:
	var mvp: Dictionary = rec.get("mvp", {})
	var lines := "[b][color=#00E5EF]%s — %s[/color][/b]\n" % [str(rec.get("room_name", "Arena")), str(rec.get("mode_name", ""))]
	lines += "ID: %s  •  Data: %s\n" % [str(rec.get("match_id", "")), str(rec.get("timestamp", ""))]
	lines += "Duração: %d s  •  MVP: [color=#FF650D]%s[/color] (%d pts base)\n\n" % [int(rec.get("duration_played_sec", 0)), str(mvp.get("nickname", "—")), int(mvp.get("points_base", 0))]
	lines += "[b]CLASSIFICAÇÃO:[/b]\n"
	var rank := 1
	for r in rec.get("ranking", []):
		lines += "%d. %s — [color=#00FFD0]%d pts[/color] (%dE / %dA / %dS • %.0f%%)\n" % [
			rank, str(r.get("nickname", "?")), int(r.get("points_total", 0)),
			int(r.get("eliminations", 0)), int(r.get("assists", 0)), int(r.get("deaths", 0)), float(r.get("accuracy_pct", 0.0))
		]
		rank += 1
	_detail_lbl.text = lines
