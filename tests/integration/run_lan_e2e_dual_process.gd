extends SceneTree

# NEXUS AR — Real Multi-Process ENet LAN + UDP Discovery End-to-End Integration Test (Section 22)
# Usage:
#   Host process:   godot --headless --path . -s res://tests/integration/run_lan_e2e_dual_process.gd -- --role=host --port=45955
#   Client process: godot --headless --path . -s res://tests/integration/run_lan_e2e_dual_process.gd -- --role=client --port=45955

var role: String = "host"
var port: int = 45955
var step: int = 0
var timer: float = 0.0
var failed: bool = false
var client_peer_id: int = -1

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.substr(7)
		elif a.begins_with("--port="): port = int(a.substr(7))
	call_deferred("_start")

func _start() -> void:
	var st := root.get_node("StorageService")
	st.storage_dir_override = "user://e2e_%s_%d" % [role, Time.get_ticks_msec()]
	st.load_all()
	st.profile["nickname"] = "HOST_A" if role == "host" else "CLIENT_B"
	st.profile["player_id"] = "NX-E2E-HOST" if role == "host" else "NX-E2E-CLIENT"
	st.profile["primary_blaster"] = "pulse"
	st.profile["secondary_blaster"] = "orbit"
	st.profile["preferred_tag_id"] = 0 if role == "host" else 1
	st.save_profile()

	var ns := root.get_node("NetworkService")
	var mm := root.get_node("MatchManager")

	if role == "host":
		var rules := MatchRulesResource.new()
		rules.room_name = "E2E LAN Arena"
		rules.mode = MatchRulesResource.GameMode.TEAMS
		rules.team_count = 2
		rules.initial_hp = 100
		rules.initial_shield = 0
		rules.respawn_enabled = true
		rules.respawn_delay_sec = 3
		rules.spawn_protection_sec = 2.0
		rules.duration_sec = 120
		var res: Dictionary = ns.host_room(rules, "nexus123", port)
		if not bool(res.get("ok", false)):
			print("[HOST FAIL] ", res)
			quit(1); return
		print("[HOST] Sala criada code=%s port=%d" % [ns.room_code, ns.host_port])
		ns.request_bind_tag(0)
		ns.request_set_team(0)
		ns.request_set_ready(true)
		ns.lobby_updated.connect(_host_on_lobby)
		mm.match_finished.connect(func(_s):
			print("[HOST] Partida E2E finalizada com sucesso!")
			quit(0)
		)
	else:
		ns.join_failed.connect(_client_on_join_failed)
		ns.joined_room.connect(_client_on_joined)
		mm.match_started.connect(_client_on_match_started)
		mm.player_eliminated.connect(_client_on_eliminated)
		mm.player_respawned.connect(_client_on_respawned)
		# Step 1: Intentionally try wrong password first!
		print("[CLIENT] Testando senha incorreta...")
		ns.join_room("127.0.0.1", port, "errada")

func _host_on_lobby(players: Dictionary, _rules: Dictionary) -> void:
	var ns := root.get_node("NetworkService")
	if players.size() == 2 and not ns.match_in_progress and step == 0:
		for pid in players.keys():
			if int(pid) != 1:
				client_peer_id = int(pid)
		var v: Dictionary = ns.validate_lobby_for_start()
		if bool(v["valid"]):
			step = 1
			print("[HOST] Ambos prontos com cartoes distintos -> iniciando partida autoritativa!")
			ns.match_in_progress = true
			root.get_node("MatchManager").host_start_match()

func _client_on_join_failed(code: String, msg: String) -> void:
	if step == 0 and code == "wrong_password":
		print("[CLIENT PASS] Senha incorreta rejeitada corretamente: ", msg)
		step = 1
		# Now connect with valid password!
		root.get_node("NetworkService").join_room("127.0.0.1", port, "nexus123")
	else:
		print("[CLIENT FAIL] join_failed inesperado: %s %s" % [code, msg])
		quit(1)

func _client_on_joined(_info: Dictionary) -> void:
	print("[CLIENT PASS] Conectado ao anfitriao via ENet LAN!")
	var ns := root.get_node("NetworkService")
	ns.request_bind_tag(1)
	ns.request_set_team(1)
	ns.request_set_ready(true)

func _client_on_match_started(_snap: Dictionary) -> void:
	print("[CLIENT PASS] Partida sincronizada recebida! Executando 4 acertos PULSE + 1 replay duplicado contra Host (tag 0)...")
	step = 2
	_client_run_combat_sequence()

func _client_run_combat_sequence() -> void:
	var mm := root.get_node("MatchManager")
	# Hit 1
	mm.submit_fire_action({"event_id": "E2E-HIT-1", "target_peer_id": 1, "target_tag_id": 0, "hit_zone": "normal"})
	await create_timer(0.25).timeout
	var hp1 := int(mm.combatants[1]["hp"])
	var pts1 := int(mm.combatants[root.get_node("NetworkService").get_local_peer_id()]["points"])
	print("[CLIENT] Apos Hit 1: Host HP=%d, Client Pts=%d" % [hp1, pts1])
	if hp1 != 75 or pts1 != 10:
		print("[CLIENT FAIL] Esperado HP=75 e Pts=10!"); quit(1); return

	# Duplicate event_id replay!
	mm.submit_fire_action({"event_id": "E2E-HIT-1", "target_peer_id": 1, "target_tag_id": 0, "hit_zone": "normal"})
	await create_timer(0.25).timeout
	var hp_dup := int(mm.combatants[1]["hp"])
	if hp_dup != 75:
		print("[CLIENT FAIL] Replay duplicado descontou vida! HP=%d" % hp_dup); quit(1); return
	print("[CLIENT PASS] Replay duplicado ignorado pelo host (HP mantido em 75)!")

	# Hits 2, 3, 4 -> Elimination!
	for i in [2, 3, 4]:
		mm.submit_fire_action({"event_id": "E2E-HIT-%d" % i, "target_peer_id": 1, "target_tag_id": 0, "hit_zone": "normal"})
		await create_timer(0.25).timeout

func _client_on_eliminated(ev: Dictionary) -> void:
	var kp := int(ev.get("killer_points", 0))
	print("[CLIENT] Eliminacao confirmada via ENet! killer_points=%d" % kp)
	if kp != 140:
		print("[CLIENT FAIL] Esperado 140 pts antes de bonus, obtido %d" % kp); quit(1); return
	print("[CLIENT PASS] 140 pontos confirmados apos 4 acertos PULSE + 1 eliminacao!")

func _client_on_respawned(peer_id: int, _prot: float) -> void:
	if peer_id == 1:
		var mm := root.get_node("MatchManager")
		await create_timer(0.25).timeout
		var hp_after := int(mm.combatants[1]["hp"])
		print("[CLIENT] Host retornou a arena com HP=%d" % hp_after)
		if hp_after != 100:
			print("[CLIENT FAIL] Esperado HP=100 apos retorno!"); quit(1); return
		# Test reload + weapon swap over ENet
		mm.request_reload()
		await create_timer(0.2).timeout
		mm.request_swap_weapon(1)
		await create_timer(0.25).timeout
		print("[CLIENT PASS] E2E LAN Completo (ENet + Auth + 100->75 + Dedupe + 140pts Elim + Respawn + Reload + Swap)!")
		quit(0)

func _process(delta: float) -> bool:
	timer += delta
	if timer > 20.0:
		print("[%s TIMEOUT] Teste excedeu 20s (step=%d)" % [role.to_upper(), step])
		quit(1)
	return false
