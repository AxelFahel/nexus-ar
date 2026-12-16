extends SceneTree

# NEXUS AR — Comprehensive Automated Test Suite (Headless Godot 4.7.2)
# Run with: godot --headless --path . -s res://tests/run_all_tests.gd

var passed: int = 0
var failed: int = 0
var failures: Array[String] = []

func _assert(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passed += 1
		print("  [PASS] ", name)
	else:
		failed += 1
		var msg := "%s (%s)" % [name, detail] if not detail.is_empty() else name
		failures.append(msg)
		print("  [FAIL] ", msg)

func _initialize() -> void:
	call_deferred("_run_all")

func _run_all() -> void:
	print("==========================================================")
	print("NEXUS AR — SUITE DE TESTES AUTOMATIZADOS (Godot 4.7.2)")
	print("==========================================================")

	_test_resources_and_scenes()
	_test_storage_and_recovery()
	_test_qr_invite_offline()
	_test_apriltag_cv_and_tracker()
	_test_camera_aspect_alignment()
	_test_acceptance_combat_and_rules()
	_test_modes_mvp_and_duel()

	print("==========================================================")
	print("RESUMO: %d PASSOU | %d FALHOU" % [passed, failed])
	if failed > 0:
		print("FALHAS:")
		for f in failures:
			print("  - ", f)
	print("==========================================================")
	quit(0 if failed == 0 else 1)

func _test_resources_and_scenes() -> void:
	print("\n[1] Recursos, Modelos GLB e Cenas (.tscn)")
	var blasters := BlasterCatalog.get_all()
	_assert(blasters.size() == 6, "6 blasters carregados no catalogo", "count=%d" % blasters.size())
	var expected := {
		"pulse": [24, 25, 1.4], "volt": [36, 16, 1.8], "nova": [8, 50, 2.2],
		"orbit": [15, 20, 1.0], "titan": [40, 18, 3.0], "spectra": [12, 32, 1.6],
	}
	for b in blasters:
		var exp: Array = expected.get(b.id, [])
		_assert(b.magazine_capacity == int(exp[0]) and b.virtual_damage == int(exp[1]) and absf(b.reload_time_sec - float(exp[2])) < 0.01,
			"Blaster %s valores balanceados" % b.display_name, "ammo=%d dmg=%d rel=%.1f" % [b.magazine_capacity, b.virtual_damage, b.reload_time_sec])
		_assert(ResourceLoader.exists(b.model_path), "Modelo GLB existe: %s" % b.id, b.model_path)
		_assert(ResourceLoader.exists(b.thumbnail_path), "Miniatura existe: %s" % b.id, b.thumbnail_path)

	for pid in ["low", "medium", "high", "ultra"]:
		var gp := BlasterCatalog.get_graphics_profile(pid)
		_assert(gp.profile_id == pid, "Perfil grafico carregado: %s" % pid)

	var scenes := [
		"res://scenes/splash/splash_scene.tscn",
		"res://scenes/profile/profile_scene.tscn",
		"res://scenes/menu/menu_scene.tscn",
		"res://scenes/lobby/create_room_scene.tscn",
		"res://scenes/lobby/find_room_scene.tscn",
		"res://scenes/lobby/lobby_scene.tscn",
		"res://scenes/arsenal/arsenal_scene.tscn",
		"res://scenes/match/match_scene.tscn",
		"res://scenes/training/training_scene.tscn",
		"res://scenes/results/results_scene.tscn",
		"res://scenes/history/history_scene.tscn",
		"res://scenes/settings/settings_scene.tscn",
		"res://scenes/cards/cards_scene.tscn",
	]
	for sp in scenes:
		var ps := load(sp) as PackedScene
		var inst: Node = ps.instantiate() if ps != null else null
		var script_ok := inst != null and inst.get_script() != null
		if inst != null:
			inst.free()
		_assert(script_ok, "Cena e script compilam e instanciam: %s" % sp.get_file())

func _test_storage_and_recovery() -> void:
	print("\n[2] Persistencia JSON Versionada, Backup e Recuperacao")
	var st := root.get_node_or_null("StorageService")
	_assert(st != null, "Autoload StorageService ativo")
	var tmp_dir := "user://test_storage_%d" % Time.get_ticks_msec()
	st.storage_dir_override = tmp_dir
	st.load_all()
	st.profile["nickname"] = "AXEL_TEST"
	st.profile["initialized"] = true
	_assert(st.save_profile(), "Salvar perfil atomico")
	# Save again so .bak is created
	st.profile["nickname"] = "AXEL_V2"
	_assert(st.save_profile(), "Segunda escrita gera backup .bak")

	# Corrupt primary JSON file intentionally
	var prof_path := tmp_dir.path_join("nexus_profile.json")
	var f := FileAccess.open(prof_path, FileAccess.WRITE)
	f.store_string("{ INVALID JSON CORRUPTED >>>")
	f.close()
	st.load_all()
	_assert(str(st.profile["nickname"]) == "AXEL_TEST", "Recuperacao automatica a partir do .bak apos corrupcao", "nick=%s" % st.profile["nickname"])

	# Deduplication by match_id + training separation
	var rec := {
		"match_id": "MCH-DEDUP-001", "mode": MatchRulesResource.GameMode.TEAMS, "mode_name": "Equipes (2)",
		"local_outcome": "victory", "local_points": 390, "local_eliminations": 1, "local_assists": 0,
		"local_deaths": 0, "local_hits": 4, "local_shots": 5, "duration_played_sec": 60, "local_blaster": "pulse",
	}
	_assert(st.record_match_result(rec) == true, "Primeira gravacao de partida por match_id")
	_assert(st.record_match_result(rec) == false, "Segunda gravacao com mesmo match_id rejeitada")
	_assert(int(st.profile["stats"]["matches_played"]) == 1, "Contador de partidas nao duplicado")

	st.record_training_session(500, 3, 10, 12)
	_assert(int(st.profile["stats"]["matches_played"]) == 1, "Treinamento mantem estatisticas separadas do multiplayer")
	_assert(int(st.profile["training_stats"]["best_score"]) == 500, "Estatistica de treinamento salva separadamente")

	st.erase_all_local_data()
	_assert(st.history.is_empty() and not bool(st.profile["initialized"]), "Exclusao completa de dados locais")
	st.storage_dir_override = ""

func _test_qr_invite_offline() -> void:
	print("\n[3] Convite QR Offline (Sem Senha) e Validacao")
	var payload := QrCodeGenerator.build_invite_payload("4821", "192.168.1.42", 45900, true)
	_assert(payload == "NEXUSAR|v1|4821|192.168.1.42|45900|1", "Formato do payload QR", payload)
	_assert(not ("secreta" in payload), "Senha nunca gravada no convite QR")
	var parsed := QrCodeGenerator.parse_invite_payload(payload)
	_assert(bool(parsed["valid"]) and str(parsed["room_code"]) == "4821" and str(parsed["ip"]) == "192.168.1.42" and int(parsed["port"]) == 45900 and bool(parsed["has_password"]), "Parsing valido do convite QR")
	var bad := QrCodeGenerator.parse_invite_payload("INVALIDO|123")
	_assert(not bool(bad["valid"]), "Rejeita QR invalido")
	var img := QrCodeGenerator.generate_qr_image(payload, 240)
	_assert(img != null and img.get_width() >= 100 and img.get_height() >= 100, "Imagem QR gerada offline", "%dx%d" % [img.get_width(), img.get_height()])

func _test_apriltag_cv_and_tracker() -> void:
	print("\n[4] Visao Computacional AprilTag tag36h11 e MarkerTracker")
	for tid in [0, 1, 5, 11]:
		var canvas := Image.create(400, 240, false, Image.FORMAT_RGBA8)
		canvas.fill(Color(0.88, 0.90, 0.92, 1.0))
		var tag_img := AprilTag36h11.generate_tag_image(tid, 150, false)
		canvas.blit_rect(tag_img, Rect2i(0, 0, tag_img.get_width(), tag_img.get_height()), Vector2i(125, 45))
		var dets := AprilTag36h11.detect_in_image(canvas, 240)
		_assert(dets.size() == 1 and int(dets[0]["tag_id"]) == tid, "Detector decodifica AprilTag tag36h11 ID %d" % tid, "found=%d" % dets.size())

	# Test 90-degree rotated tag image!
	var rot_canvas := Image.create(400, 240, false, Image.FORMAT_RGBA8)
	rot_canvas.fill(Color(0.90, 0.90, 0.90, 1.0))
	var tag3 := AprilTag36h11.generate_tag_image(3, 150, false)
	tag3.rotate_90(CLOCKWISE)
	rot_canvas.blit_rect(tag3, Rect2i(0, 0, tag3.get_width(), tag3.get_height()), Vector2i(125, 45))
	var dets_rot := AprilTag36h11.detect_in_image(rot_canvas, 240)
	_assert(dets_rot.size() == 1 and int(dets_rot[0]["tag_id"]) == 3, "Detector decodifica AprilTag rotacionado 90 graus (ID 3)")

	# Test MarkerTracker filtering: own ID, unknown, duplicate, valid, expired
	var tr := MarkerTracker.new()
	tr.reset_session("SES-TEST", 0, {0: 1, 1: 2, 2: 3})
	var res1 := tr.update_detections([
		{"tag_id": 0, "center_norm": Vector2(0.5, 0.5), "radius_norm": 0.1, "confidence": 1.0}, # own tag -> reject
		{"tag_id": 9, "center_norm": Vector2(0.3, 0.5), "radius_norm": 0.1, "confidence": 1.0}, # unknown -> reject
		{"tag_id": 2, "center_norm": Vector2(0.2, 0.5), "radius_norm": 0.1, "confidence": 1.0}, # duplicate -> reject both
		{"tag_id": 2, "center_norm": Vector2(0.8, 0.5), "radius_norm": 0.1, "confidence": 1.0},
		{"tag_id": 1, "center_norm": Vector2(0.5, 0.5), "radius_norm": 0.1, "confidence": 1.0}, # valid enemy!
	], 10.0)
	_assert(res1["active"].size() == 1 and res1["active"].has(1), "MarkerTracker descarta proprio ID, desconhecido e duplicado; mantem valido")
	var aim_core := tr.evaluate_reticle_hit(Vector2(0.5, 0.5), 10.1)
	_assert(bool(aim_core["hit"]) and str(aim_core["zone"]) == "core" and int(aim_core["peer_id"]) == 2, "Acerto no nucleo central do disco")
	var aim_outer := tr.evaluate_reticle_hit(Vector2(0.57, 0.5), 10.1)
	_assert(bool(aim_outer["hit"]) and str(aim_outer["zone"]) == "normal", "Acerto no disco externo")

	# Stale/lost target dropped after MAX_STALE_SEC
	var res2 := tr.update_detections([], 10.6)
	_assert(res2["active"].is_empty(), "Alvo perdido descartado imediatamente apos expiracao (>0.35s)")

func _test_camera_aspect_alignment() -> void:
	print("\n[5] Alinhamento Camera/Sobreposicao em Multiplas Proporcoes")
	var cs := root.get_node_or_null("CameraService")
	cs.frame_size = Vector2i(1280, 720)
	for vp in [Vector2(1280, 720), Vector2(1440, 720), Vector2(1560, 720), Vector2(1600, 720), Vector2(1024, 768)]:
		cs.compute_cover_transform(vp)
		var sample := Vector2(0.37, 0.61)
		var scr: Vector2 = cs.map_frame_norm_to_screen(sample)
		var back: Vector2 = cs.map_screen_to_frame_norm(scr)
		_assert(sample.distance_to(back) < 0.001, "Transformacao bidirecional exata em %.0fx%.0f" % [vp.x, vp.y])

func _test_acceptance_combat_and_rules() -> void:
	print("\n[6] Regras de Combate, Recarga, Troca, Escudo, Assistencia e Criterio de Aceitacao")
	var mm := root.get_node_or_null("MatchManager")
	var rules := MatchRulesResource.new()
	rules.mode = MatchRulesResource.GameMode.TEAMS
	rules.team_count = 2
	rules.initial_hp = 100
	rules.initial_shield = 0
	rules.respawn_enabled = true
	rules.respawn_delay_sec = 3
	rules.spawn_protection_sec = 2.0
	rules.friendly_fire = false
	rules.limited_ammo = true
	rules.initial_reserve_reloads = 3

	var lobby := {
		1: {"peer_id": 1, "player_id": "A", "nickname": "AXEL", "team": 0, "tag_id": 0, "primary_blaster": "pulse", "secondary_blaster": "orbit", "connected": true},
		2: {"peer_id": 2, "player_id": "B", "nickname": "MAX",  "team": 1, "tag_id": 1, "primary_blaster": "pulse", "secondary_blaster": "nova", "connected": true},
		3: {"peer_id": 3, "player_id": "C", "nickname": "LIA",  "team": 0, "tag_id": 2, "primary_blaster": "volt",  "secondary_blaster": "orbit", "connected": true},
	}
	mm.start_local_authoritative_match(rules, lobby, "SES-ACC")

	# Friendly fire off: Peer 1 shoots teammate Peer 3 -> 0 damage, 0 points
	var ff: Dictionary = mm.process_fire_event_authoritative(1, {"session_id": "SES-ACC", "round_index": 1, "event_id": "FF-1", "target_peer_id": 3, "target_tag_id": 2, "hit_zone": "normal"})
	_assert(str(ff["hit_zone"]) == "friendly_blocked" and int(mm.combatants[3]["hp"]) == 100 and int(mm.combatants[1]["points"]) == 0, "Fogo amigo desativado bloqueia dano e pontos")
	mm.step_authoritative(0.25)

	# EXACT SECTION 22 ACCEPTANCE CHECK: PULSE (25 dmg) on 100 PV target
	var _h1: Dictionary = mm.process_fire_event_authoritative(1, {"session_id": "SES-ACC", "round_index": 1, "event_id": "ACC-HIT-1", "target_peer_id": 2, "target_tag_id": 1, "hit_zone": "normal"})
	_assert(int(mm.combatants[2]["hp"]) == 75 and int(mm.combatants[1]["points"]) == 10, "Acerto 1 PULSE: 100->75 PV e +10 pts", "hp=%d pts=%d" % [mm.combatants[2]["hp"], mm.combatants[1]["points"]])

	# Replay exact same event_id -> MUST NOT deduct HP or add points!
	var dup: Dictionary = mm.process_fire_event_authoritative(1, {"session_id": "SES-ACC", "round_index": 1, "event_id": "ACC-HIT-1", "target_peer_id": 2, "target_tag_id": 1, "hit_zone": "normal"})
	_assert(not bool(dup["accepted"]) and int(mm.combatants[2]["hp"]) == 75 and int(mm.combatants[1]["points"]) == 10, "Evento repetido com mesmo event_id rejeitado sem descontar vida")

	# 3 more valid hits -> single elimination, total 140 pts (4*10 + 100) before victory bonus!
	for idx in [2, 3, 4]:
		mm.step_authoritative(0.25)
		mm.process_fire_event_authoritative(1, {"session_id": "SES-ACC", "round_index": 1, "event_id": "ACC-HIT-%d" % idx, "target_peer_id": 2, "target_tag_id": 1, "hit_zone": "normal"})

	_assert(not bool(mm.combatants[2]["alive"]) and int(mm.combatants[2]["hp"]) == 0, "4 acertos PULSE eliminam alvo (0 PV)")
	_assert(int(mm.combatants[1]["eliminations"]) == 1 and int(mm.combatants[1]["points"]) == 140, "Autor recebe exatamente 140 pts (4x10 + 100 elim) antes de bonus", "elims=%d pts=%d" % [mm.combatants[1]["eliminations"], mm.combatants[1]["points"]])

	# Respawn countdown (3s) -> restores 100 PV + 2.0s spawn protection!
	mm.step_authoritative(3.1)
	_assert(bool(mm.combatants[2]["alive"]) and int(mm.combatants[2]["hp"]) == 100 and float(mm.combatants[2]["protection_sec"]) > 1.5, "Retorno apos 3s restaura 100 PV e aplica protecao temporaria")

	# Shooting spawn-protected target deals 0 damage
	var prot_hit: Dictionary = mm.process_fire_event_authoritative(1, {"session_id": "SES-ACC", "round_index": 1, "event_id": "PROT-1", "target_peer_id": 2, "target_tag_id": 1, "hit_zone": "core"})
	_assert(str(prot_hit["hit_zone"]) == "protected" and int(mm.combatants[2]["hp"]) == 100, "Protecao pos-retorno impede dano")

	# Target performing first offensive action immediately ends their own spawn protection!
	mm.process_fire_event_authoritative(2, {"session_id": "SES-ACC", "round_index": 1, "event_id": "BREAK-PROT", "target_peer_id": -1, "target_tag_id": -1, "hit_zone": "none"})
	_assert(float(mm.combatants[2]["protection_sec"]) == 0.0, "Primeira acao ofensiva encerra protecao temporaria")

	# Core hit awards +20 (mutually exclusive with +10) and does NOT multiply virtual damage (still 25!)
	mm.step_authoritative(0.25)
	var pts_before := int(mm.combatants[1]["points"])
	mm.process_fire_event_authoritative(1, {"session_id": "SES-ACC", "round_index": 1, "event_id": "CORE-1", "target_peer_id": 2, "target_tag_id": 1, "hit_zone": "core"})
	_assert(int(mm.combatants[2]["hp"]) == 75 and int(mm.combatants[1]["points"]) == pts_before + 20, "Acerto nucleo: +20 pts exclusivos sem multiplicar dano (100->75)")

	# Assist within 10s: Peer 3 finishes Peer 2 after Peer 1 damaged them -> Peer 1 gets +50 assist!
	mm.combatants[2]["hp"] = 16
	mm.step_authoritative(0.25)
	var p1_pts_pre := int(mm.combatants[1]["points"])
	mm.process_fire_event_authoritative(3, {"session_id": "SES-ACC", "round_index": 1, "event_id": "AST-KILL", "target_peer_id": 2, "target_tag_id": 1, "hit_zone": "normal"})
	_assert(int(mm.combatants[1]["assists"]) == 1 and int(mm.combatants[1]["points"]) == p1_pts_pre + 50, "Assistencia (+50 pts) atribuida a contribuinte nos ultimos 10s")

	# Reload full rejection & limited reserve exact transfer
	var r_full: Dictionary = mm.process_reload_authoritative(3) # Peer 3 fired 1 shot (35/36) -> allowed
	_assert(bool(r_full["accepted"]), "Recarga parcial aceita")
	mm.step_authoritative(2.0) # completes reload (1.8s)
	_assert(int(mm.combatants[3]["ammo"][0]) == 36 and int(mm.combatants[3]["reserve"][0]) == (36 * 3 - 1), "Modo limitado transfere apenas a carga necessaria da reserva")
	var r_reject: Dictionary = mm.process_reload_authoritative(3) # full now -> rejected
	_assert(not bool(r_reject["accepted"]), "Recarga com carregador cheio rejeitada")

	# Swap preserves ammo balance of each slot
	mm.process_swap_authoritative(1, 1)
	_assert(int(mm.combatants[1]["active_slot"]) == 1 and int(mm.combatants[1]["ammo"][1]) == 15, "Troca de equipamento preserva saldo individual")
	mm.stop_match_cleanly()

func _test_modes_mvp_and_duel() -> void:
	print("\n[7] Modos de Jogo (Equipes, FFA, Sobrevivente, Duelo), Empate e MVP")
	var mm := root.get_node_or_null("MatchManager")
	var app := root.get_node_or_null("AppState")

	# Test DUEL Bo3: tied round repeats, winning 2 rounds finishes match!
	var dr := MatchRulesResource.new()
	dr.mode = MatchRulesResource.GameMode.DUEL
	dr.duel_best_of = 3
	dr.initial_hp = 50
	dr.duration_sec = 60
	dr.enforce_mode_constraints()
	var dlobby := {
		1: {"peer_id": 1, "player_id": "D1", "nickname": "A", "team": 0, "tag_id": 0, "primary_blaster": "nova", "secondary_blaster": "orbit", "connected": true},
		2: {"peer_id": 2, "player_id": "D2", "nickname": "B", "team": 1, "tag_id": 1, "primary_blaster": "nova", "secondary_blaster": "orbit", "connected": true},
	}
	mm.start_local_authoritative_match(dr, dlobby, "SES-DUEL")
	# Force tie round on timeout (both 50 HP) -> repeats round, 0 wins each
	mm.step_authoritative(61.0)
	_assert(mm.round_index == 2 and int(mm.duel_round_wins[1]) == 0 and int(mm.duel_round_wins[2]) == 0, "Duelo repete rodada empatada sem pontuar vitoria")

	# Peer 1 eliminates Peer 2 with NOVA (50 dmg -> instant round win)
	mm.combatants[2]["protection_sec"] = 0.0
	mm.step_authoritative(1.0)
	mm.process_fire_event_authoritative(1, {"session_id": "SES-DUEL", "round_index": mm.round_index, "event_id": "DUEL-R1", "target_peer_id": 2, "target_tag_id": 1, "hit_zone": "core"})
	_assert(int(mm.duel_round_wins[1]) == 1 and mm.active, "Duelo avanca rodada apos vitoria 1/2")

	# Round 2 win -> finishes match!
	mm.combatants[2]["protection_sec"] = 0.0
	mm.step_authoritative(1.0)
	mm.process_fire_event_authoritative(1, {"session_id": "SES-DUEL", "round_index": mm.round_index, "event_id": "DUEL-R2", "target_peer_id": 2, "target_tag_id": 1, "hit_zone": "core"})
	_assert(not mm.active and int(app.last_match_summary.get("winner_peer", -1)) == 1, "Duelo Md3 encerra ao atingir 2 rodadas vencidas")

	# Verify MVP calculated BEFORE victory bonus (+250) and victory bonus does not alter winner
	var sum: Dictionary = app.last_match_summary
	var mvp: Dictionary = sum.get("mvp", {})
	_assert(int(mvp.get("peer_id", -1)) == 1 and int(mvp.get("points_base", 0)) == 240 and int(mvp.get("victory_bonus", 0)) == 250 and int(mvp.get("points_total", 0)) == 490,
		"MVP calculado antes do bonus (+250) e bonus somado apenas apos resultado", "base=%d tot=%d" % [int(mvp.get("points_base", 0)), int(mvp.get("points_total", 0))])

	# Test LAST STANDING: 2 players, eliminate one -> survivor wins immediately
	var lr := MatchRulesResource.new()
	lr.mode = MatchRulesResource.GameMode.LAST_STANDING
	lr.initial_hp = 50
	lr.enforce_mode_constraints()
	mm.start_local_authoritative_match(lr, dlobby, "SES-LS")
	mm.process_fire_event_authoritative(2, {"session_id": "SES-LS", "round_index": 1, "event_id": "LS-1", "target_peer_id": 1, "target_tag_id": 0, "hit_zone": "normal"})
	_assert(not mm.active and int(app.last_match_summary.get("winner_peer", -1)) == 2, "Ultimo sobrevivente declara vencedor ao restar 1 ativo")
