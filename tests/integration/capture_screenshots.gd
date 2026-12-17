extends SceneTree

# NEXUS AR — Real In-Engine Screenshot Capture (Windowed GPU render @ 1280x720)
# Captures genuine rendered frames of the running application into docs/screenshots/
# for side-by-side visual audit against the 8 reference panels (Section 22 & 23).

const OUT_DIR := "C:/Users/Aksel/projetos/nexus ar/docs/screenshots"

func _initialize() -> void:
	call_deferred("_capture_all")

func _wait_frames(n: int = 8) -> void:
	for _i in range(n):
		await process_frame

func _snap(filename: String) -> void:
	await _wait_frames(10)
	var img := root.get_texture().get_image()
	if img != null and not img.is_empty():
		var full := OUT_DIR.path_join(filename)
		img.save_png(full)
		print("[SCREENSHOT] Saved: ", full)

func _capture_all() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var st := root.get_node("StorageService")
	var app := root.get_node("AppState")
	var ns := root.get_node("NetworkService")
	var mm := root.get_node("MatchManager")

	st.storage_dir_override = "user://screenshot_profile_tmp"
	st.load_all()
	st.profile["nickname"] = "AXEL"
	st.profile["avatar_id"] = "avatar_01"
	st.profile["primary_blaster"] = "pulse"
	st.profile["secondary_blaster"] = "orbit"
	st.profile["initialized"] = true
	st.save_profile()

	# 1. Menu Principal (Fortaleza terrace + live 3D PULSE blaster)
	app.go_to("menu", {}, false)
	await _snap("01_menu_principal.png")

	# 2. Lobby por equipes (populated with 4 players across Azul & Laranja to verify full layout!)
	var rules := MatchRulesResource.new()
	rules.room_name = "Arena Orla"
	rules.mode = MatchRulesResource.GameMode.TEAMS
	rules.team_count = 2
	rules.max_players = 8
	ns.host_room(rules, "", 45966)
	ns.room_code = "4821"
	ns.players = {
		1: {"peer_id": 1, "player_id": "NX-A", "nickname": "AXEL", "avatar_id": "avatar_01", "team": 0, "primary_blaster": "pulse", "secondary_blaster": "orbit", "tag_id": 0, "ready": true, "connected": true, "rtt_ms": 0, "is_host": true},
		2: {"peer_id": 2, "player_id": "NX-L", "nickname": "LIA",  "avatar_id": "avatar_02", "team": 0, "primary_blaster": "volt",  "secondary_blaster": "orbit", "tag_id": 1, "ready": true, "connected": true, "rtt_ms": 14, "is_host": false},
		3: {"peer_id": 3, "player_id": "NX-M", "nickname": "MAX",  "avatar_id": "avatar_03", "team": 1, "primary_blaster": "nova",  "secondary_blaster": "pulse", "tag_id": 2, "ready": true, "connected": true, "rtt_ms": 18, "is_host": false},
		4: {"peer_id": 4, "player_id": "NX-B", "nickname": "BIA",  "avatar_id": "avatar_04", "team": 1, "primary_blaster": "spectra", "secondary_blaster": "orbit", "tag_id": 3, "ready": true, "connected": true, "rtt_ms": 21, "is_host": false},
	}
	app.go_to("lobby", {}, false)
	await _snap("02_lobby_equipes.png")

	# 3. Arsenal (3D holographic pedestal + PULSE + 6-blaster carousel)
	app.go_to("arsenal", {}, false)
	await _snap("03_arsenal.png")

	# 4. Configurar Partida (Criar Sala)
	app.go_to("create_room", {}, false)
	await _snap("04_configurar_partida.png")

	# 5-8. Training / Match HUD states in Classic mode (Normal, Reloading, Damage Taken, Eliminated!)
	app.go_to("training", {}, false)
	await _wait_frames(15)
	var tr_scene := current_scene
	tr_scene.bodycam_mode = false
	tr_scene._apply_visual_style()
	await _wait_frames(8)
	# Frame 5: Normal active gameplay with 3D holographic target & 1st-person PULSE
	await _snap("05_partida_treino_normal.png")

	# Frame 6: Trigger real reload animation & radial progress ring ("RECARREGANDO")
	tr_scene._ammo[0] = 16
	tr_scene._on_reload_pressed()
	await create_timer(0.55).timeout
	await _snap("06_partida_recarga.png")
	tr_scene._reloading = false
	tr_scene._weapon_ctrl.cancel_reload_visual()

	# Frame 7: Trigger real virtual damage (-25 PV coral vignette + red segmented HP bar at 25 PV!)
	tr_scene._hp = 25
	tr_scene._hud.trigger_damage_feedback(25, "MAX")
	await _wait_frames(4)
	await _snap("07_partida_dano.png")

	# Frame 8: Trigger real Elimination screen (desaturated background, cracked coral hex emblem, ELIMINADO, Retorno em 3 s, VER PLACAR!)
	tr_scene._hp = 0
	tr_scene._alive = false
	tr_scene._respawn_sec = 3.0
	tr_scene._weapon_ctrl.visible = false
	tr_scene._hud._show_eliminated("MAX", "pulse", 3.0, true)
	await create_timer(0.55).timeout
	await _snap("08_partida_eliminado.png")

	# 9. Victory Results screen
	app.last_match_summary = {
		"match_id": "MCH-PREVIEW", "mode": 1, "mode_name": "Equipes (2)", "room_name": "Arena Orla",
		"duration_played_sec": 300, "is_draw": false, "winner_team": 0, "local_outcome": "victory",
		"team_scores": {0: 420, 1: 290}, "team_count": 2,
		"mvp": {"peer_id": 1, "nickname": "AXEL", "avatar_id": "avatar_01", "points_base": 260, "eliminations": 2, "assists": 1, "accuracy_pct": 82.0},
		"ranking": [
			{"peer_id": 1, "nickname": "AXEL", "avatar_id": "avatar_01", "team": 0, "points_base": 260, "victory_bonus": 250, "points_total": 510, "eliminations": 2, "assists": 1, "deaths": 0, "accuracy_pct": 82.0, "is_mvp": true},
			{"peer_id": 3, "nickname": "MAX",  "avatar_id": "avatar_03", "team": 1, "points_base": 190, "victory_bonus": 0,   "points_total": 190, "eliminations": 1, "assists": 1, "deaths": 1, "accuracy_pct": 74.0, "is_mvp": false},
			{"peer_id": 2, "nickname": "LIA",  "avatar_id": "avatar_02", "team": 0, "points_base": 160, "victory_bonus": 250, "points_total": 410, "eliminations": 1, "assists": 2, "deaths": 1, "accuracy_pct": 78.0, "is_mvp": false},
			{"peer_id": 4, "nickname": "BIA",  "avatar_id": "avatar_04", "team": 1, "points_base": 100, "victory_bonus": 0,   "points_total": 100, "eliminations": 0, "assists": 1, "deaths": 2, "accuracy_pct": 65.0, "is_mvp": false},
		],
	}
	app.go_to("results", {}, false)
	await _snap("09_resultado_vitoria.png")

	# 10. AprilTag Card Studio
	app.go_to("cards", {}, false)
	await _wait_frames(8)
	if current_scene.has_method("_run_synthetic_decode_test"):
		current_scene._run_synthetic_decode_test()
	await _snap("10_cartoes_apriltag.png")

	# 11-12. NEXUS AR Bodycam Prototype (Training normal + immersive damage)
	app.go_to("training", {}, false)
	await _wait_frames(15)
	var bc_scene := current_scene
	bc_scene.bodycam_mode = true
	bc_scene._apply_visual_style()
	await _snap("11_treino_bodycam.png")
	bc_scene._hp = 35
	bc_scene._bodycam_dmg_fx = 0.85
	bc_scene._hud.trigger_damage_feedback(25, "DRONE #01")
	await _wait_frames(4)
	await _snap("12_treino_bodycam_dano.png")

	ns.leave_room(false)
	st.storage_dir_override = ""
	print("All 12 real in-engine screenshots captured cleanly!")
	quit(0)
