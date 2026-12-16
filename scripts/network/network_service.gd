extends Node

signal room_created(room_code: String, port: int)
signal joined_room(room_info: Dictionary)
signal join_failed(code: String, message: String)
signal lobby_updated(players: Dictionary, rules: Dictionary)
signal countdown_updated(seconds_left: float, active: bool, reason: String)
signal session_closed(reason_code: String, message: String)
signal latency_updated(rtt_ms: int)
signal connection_warning(lost: bool, message: String)

const DEFAULT_PORT: int = 45900
const CONNECT_TIMEOUT_SEC: float = 8.0
const COUNTDOWN_DURATION_SEC: float = 5.0
const PING_INTERVAL_SEC: float = 1.0

var discovery: LanDiscovery
var is_host: bool = false
var is_connected_to_room: bool = false
var room_code: String = ""
var session_id: String = ""
var host_port: int = DEFAULT_PORT
var host_ip: String = "127.0.0.1"
var local_rtt_ms: int = 0
var match_in_progress: bool = false

var current_rules: MatchRulesResource = MatchRulesResource.new()
var players: Dictionary = {}            # peer_id (int) -> Dictionary
var disconnected_slots: Dictionary = {} # player_id (String) -> { data: Dictionary, expire_sec: float }

var _room_password: String = ""         # Kept ONLY in host memory; NEVER serialized to QR or logs!
var _pending_join_password: String = ""
var _connect_timer: float = 0.0
var _connecting: bool = false
var _ping_timer: float = 0.0
var _countdown_active: bool = false
var _countdown_remaining: float = 0.0
var _last_countdown_int: int = -1
var _last_pong_msec: int = 0
var _network_warning_active: bool = false

func _ready() -> void:
	discovery = LanDiscovery.new()
	discovery.name = "LanDiscovery"
	add_child(discovery)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _generate_room_code() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "%04d" % rng.randi_range(1000, 9999)

func _generate_session_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "SES-%d-%04X" % [Time.get_unix_time_from_system(), rng.randi_range(0, 65535)]

func get_local_peer_id() -> int:
	if multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()

func host_room(rules: MatchRulesResource, password: String = "", preferred_port: int = DEFAULT_PORT) -> Dictionary:
	leave_room(false)
	rules.enforce_mode_constraints()
	current_rules = MatchRulesResource.from_dict(rules.to_dict())
	_room_password = password.strip_edges()
	current_rules.has_password = not _room_password.is_empty()

	var peer := ENetMultiplayerPeer.new()
	var bound_port := -1
	for attempt in range(10):
		var try_port := preferred_port + attempt
		if peer.create_server(try_port, current_rules.max_players) == OK:
			bound_port = try_port
			break
	if bound_port < 0:
		return {"ok": false, "error": "Não foi possível abrir porta LAN (45900-45909). Verifique se há outro servidor ativo."}

	multiplayer.multiplayer_peer = peer
	is_host = true
	is_connected_to_room = true
	match_in_progress = false
	host_port = bound_port
	var wifi := AppState.get_local_wifi_info() if AppState else {"ip": "127.0.0.1"}
	host_ip = str(wifi.get("ip", "127.0.0.1"))
	if host_ip.is_empty():
		host_ip = "127.0.0.1"
	room_code = _generate_room_code()
	session_id = _generate_session_id()
	local_rtt_ms = 0
	players.clear()
	disconnected_slots.clear()

	# Host also plays as peer 1
	players[1] = _build_local_player_entry(1, true)
	_auto_assign_team_for_peer(1)
	_auto_assign_default_tag_if_valid(1)

	_update_discovery_beacon()
	room_created.emit(room_code, host_port)
	lobby_updated.emit(players.duplicate(true), current_rules.to_dict())
	return {"ok": true, "room_code": room_code, "port": host_port, "ip": host_ip}

func join_room(ip: String, port: int, password: String = "") -> Dictionary:
	leave_room(false)
	var clean_ip := ip.strip_edges()
	if clean_ip.is_empty() or port < 1024 or port > 65535:
		return {"ok": false, "error": "Informe um IP e porta válidos na mesma rede Wi-Fi."}
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_ip, port)
	if err != OK:
		return {"ok": false, "error": "Falha ao iniciar conexão ENet (código %d)." % err}
	multiplayer.multiplayer_peer = peer
	is_host = false
	is_connected_to_room = false
	_connecting = true
	_connect_timer = CONNECT_TIMEOUT_SEC
	host_ip = clean_ip
	host_port = port
	_pending_join_password = password.strip_edges()
	return {"ok": true}

func leave_room(emit_signal: bool = true, reason_code: String = "voluntary", message: String = "Você saiu da sala.") -> void:
	_countdown_active = false
	_connecting = false
	_network_warning_active = false
	discovery.stop_advertising()
	if multiplayer.multiplayer_peer != null:
		if is_host and is_connected_to_room:
			rpc("_s2c_host_closing", "host_closed", "O anfitrião encerrou a sala.")
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_host = false
	is_connected_to_room = false
	match_in_progress = false
	room_code = ""
	session_id = ""
	_room_password = ""
	_pending_join_password = ""
	players.clear()
	disconnected_slots.clear()
	if emit_signal:
		session_closed.emit(reason_code, message)

func _build_local_player_entry(peer_id: int, host_flag: bool) -> Dictionary:
	var p := StorageService.profile if StorageService else {}
	var primary := str(p.get("primary_blaster", "pulse"))
	var secondary := str(p.get("secondary_blaster", "orbit"))
	return {
		"peer_id": peer_id,
		"player_id": str(p.get("player_id", "NX-LOCAL")),
		"nickname": str(p.get("nickname", "OPERADOR")),
		"avatar_id": str(p.get("avatar_id", "avatar_01")),
		"accent_color": str(p.get("accent_color", "#00E5EF")),
		"team": 0,
		"primary_blaster": primary,
		"secondary_blaster": secondary,
		"tag_id": int(p.get("preferred_tag_id", -1)),
		"ready": false,
		"connected": true,
		"rtt_ms": 0,
		"is_host": host_flag,
	}

func _process(delta: float) -> void:
	if _connecting:
		_connect_timer -= delta
		if _connect_timer <= 0.0:
			_connecting = false
			leave_room(false)
			join_failed.emit("timeout", "Tempo esgotado ao conectar. Confira se ambos os celulares estão no mesmo Wi-Fi e se o roteador não isola clientes.")

	if not is_connected_to_room:
		return

	# Clean up expired reconnect slots on host
	if is_host and not disconnected_slots.is_empty():
		var now_sec := Time.get_ticks_msec() / 1000.0
		var expired: Array[String] = []
		for pid in disconnected_slots.keys():
			if now_sec >= float(disconnected_slots[pid]["expire_sec"]):
				expired.append(str(pid))
		for pid in expired:
			disconnected_slots.erase(pid)

	# Synchronized 5-second lobby countdown on host
	if is_host and _countdown_active:
		var v := validate_lobby_for_start()
		if not bool(v["valid"]):
			cancel_countdown(str(v["reason"]))
		else:
			_countdown_remaining -= delta
			var cur_int := int(ceil(_countdown_remaining))
			if cur_int != _last_countdown_int and cur_int > 0:
				_last_countdown_int = cur_int
				rpc("_s2c_countdown_state", _countdown_remaining, true, "")
			if _countdown_remaining <= 0.0:
				_countdown_active = false
				match_in_progress = true
				_update_discovery_beacon()
				rpc("_s2c_countdown_state", 0.0, false, "start")
				if MatchManager:
					MatchManager.host_start_match()

	# RTT ping heartbeat
	_ping_timer += delta
	if _ping_timer >= PING_INTERVAL_SEC:
		_ping_timer = 0.0
		if not is_host:
			rpc_id(1, "_c2s_ping", Time.get_ticks_msec())
			if _last_pong_msec > 0 and (Time.get_ticks_msec() - _last_pong_msec) > 4000:
				if not _network_warning_active:
					_network_warning_active = true
					connection_warning.emit(true, "Conexão instável com o anfitrião...")

func _on_connected_to_server() -> void:
	var local_data := _build_local_player_entry(get_local_peer_id(), false)
	rpc_id(1, "_c2s_join_handshake", {
		"protocol_version": AppState.PROTOCOL_VERSION if AppState else 1,
		"password": _pending_join_password,
		"player": local_data,
	})

func _on_connection_failed() -> void:
	_connecting = false
	leave_room(false)
	join_failed.emit("connection_failed", "Não foi possível conectar à sala. Verifique o IP/porta e se o Wi-Fi não tem isolamento de rede.")

func _on_server_disconnected() -> void:
	var was_connected := is_connected_to_room
	leave_room(false)
	if was_connected:
		session_closed.emit("host_lost", "Conexão perdida: o anfitrião encerrou a sessão ou ficou inacessível. Nenhuma vitória foi declarada por falha de rede.")

func _on_peer_connected(_peer_id: int) -> void:
	pass # Authenticated via _c2s_join_handshake

func _on_peer_disconnected(peer_id: int) -> void:
	if not is_host:
		return
	if not players.has(peer_id):
		return
	var pdata: Dictionary = players[peer_id]
	var pid := str(pdata.get("player_id", ""))
	if match_in_progress and not pid.is_empty():
		# Keep slot reserved during reconnect window so player returns without duplication!
		pdata["connected"] = false
		disconnected_slots[pid] = {
			"old_peer_id": peer_id,
			"player": pdata.duplicate(true),
			"expire_sec": (Time.get_ticks_msec() / 1000.0) + float(current_rules.reconnect_window_sec),
		}
		if MatchManager:
			MatchManager.host_mark_peer_connection(peer_id, false)
	else:
		players.erase(peer_id)
		if _countdown_active:
			cancel_countdown("Um participante saiu durante a contagem.")
	_broadcast_lobby_state()
	if AudioService:
		AudioService.play_sfx("lobby_leave")

@rpc("any_peer", "reliable")
func _c2s_join_handshake(payload: Dictionary) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var proto := int(payload.get("protocol_version", 0))
	if proto != (AppState.PROTOCOL_VERSION if AppState else 1):
		rpc_id(sender, "_s2c_join_rejected", "version_mismatch", "Versão do aplicativo incompatível com o anfitrião.")
		_disconnect_peer_deferred(sender)
		return
	var pw := str(payload.get("password", "")).strip_edges()
	if not _room_password.is_empty() and pw != _room_password:
		rpc_id(sender, "_s2c_join_rejected", "wrong_password", "Senha incorreta. Tente novamente.")
		_disconnect_peer_deferred(sender)
		return

	var pdata: Dictionary = payload.get("player", {}).duplicate(true)
	var pid := str(pdata.get("player_id", ""))

	# Check if this player is reconnecting to a reserved slot during an active match!
	if match_in_progress:
		if not pid.is_empty() and disconnected_slots.has(pid):
			var slot: Dictionary = disconnected_slots[pid]
			disconnected_slots.erase(pid)
			var old_peer := int(slot["old_peer_id"])
			var restored: Dictionary = slot["player"]
			restored["peer_id"] = sender
			restored["connected"] = true
			players.erase(old_peer)
			players[sender] = restored
			rpc_id(sender, "_s2c_join_accepted", _build_room_snapshot(), true)
			_broadcast_lobby_state()
			if MatchManager:
				MatchManager.host_handle_reconnect(old_peer, sender)
			return
		rpc_id(sender, "_s2c_join_rejected", "match_in_progress", "A partida nesta sala já está em andamento.")
		_disconnect_peer_deferred(sender)
		return

	# Prevent duplicate player_id in same lobby
	for existing in players.values():
		if str(existing.get("player_id", "")) == pid and bool(existing.get("connected", true)):
			rpc_id(sender, "_s2c_join_rejected", "duplicate_player", "Este perfil já está conectado na sala.")
			_disconnect_peer_deferred(sender)
			return

	if players.size() >= current_rules.max_players:
		rpc_id(sender, "_s2c_join_rejected", "room_full", "Sala lotada (%d/%d)." % [players.size(), current_rules.max_players])
		_disconnect_peer_deferred(sender)
		return

	pdata["peer_id"] = sender
	pdata["is_host"] = false
	pdata["ready"] = false
	pdata["connected"] = true
	pdata["rtt_ms"] = 0
	pdata["primary_blaster"] = _ensure_allowed_blaster(str(pdata.get("primary_blaster", "pulse")))
	pdata["secondary_blaster"] = _ensure_allowed_blaster(str(pdata.get("secondary_blaster", "orbit")))
	players[sender] = pdata
	_auto_assign_team_for_peer(sender)
	_auto_assign_default_tag_if_valid(sender)

	if _countdown_active:
		cancel_countdown("Novo participante entrou na sala.")
	rpc_id(sender, "_s2c_join_accepted", _build_room_snapshot(), false)
	_broadcast_lobby_state()
	if AudioService:
		AudioService.play_sfx("lobby_join")

func _disconnect_peer_deferred(peer_id: int) -> void:
	await get_tree().create_timer(0.15).timeout
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer and multiplayer.get_peers().has(peer_id):
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(peer_id)

func _build_room_snapshot() -> Dictionary:
	return {
		"room_code": room_code,
		"session_id": session_id,
		"host_ip": host_ip,
		"host_port": host_port,
		"rules": current_rules.to_dict(),
		"players": players.duplicate(true),
		"match_in_progress": match_in_progress,
	}

@rpc("authority", "reliable")
func _s2c_join_accepted(snapshot: Dictionary, reconnected_to_match: bool) -> void:
	_connecting = false
	is_connected_to_room = true
	_last_pong_msec = Time.get_ticks_msec()
	room_code = str(snapshot.get("room_code", ""))
	session_id = str(snapshot.get("session_id", ""))
	current_rules = MatchRulesResource.from_dict(snapshot.get("rules", {}))
	players = snapshot.get("players", {}).duplicate(true)
	match_in_progress = bool(snapshot.get("match_in_progress", false))
	joined_room.emit({"room_code": room_code, "reconnected_to_match": reconnected_to_match})
	lobby_updated.emit(players.duplicate(true), current_rules.to_dict())

@rpc("authority", "reliable")
func _s2c_join_rejected(code: String, message: String) -> void:
	_connecting = false
	leave_room(false)
	join_failed.emit(code, message)

@rpc("authority", "reliable")
func _s2c_host_closing(code: String, message: String) -> void:
	leave_room(false)
	session_closed.emit(code, message)

@rpc("authority", "call_local", "reliable")
func _s2c_lobby_state(p_players: Dictionary, p_rules: Dictionary, p_session_id: String, p_match_in_progress: bool) -> void:
	players = p_players.duplicate(true)
	current_rules = MatchRulesResource.from_dict(p_rules)
	session_id = p_session_id
	match_in_progress = p_match_in_progress
	lobby_updated.emit(players.duplicate(true), p_rules)

func _broadcast_lobby_state() -> void:
	if not is_host:
		return
	_update_discovery_beacon()
	rpc("_s2c_lobby_state", players, current_rules.to_dict(), session_id, match_in_progress)

func _update_discovery_beacon() -> void:
	if not is_host:
		return
	var host_name := str(players.get(1, {}).get("nickname", "ANFITRIÃO"))
	var meta := {
		"room_code": room_code,
		"room_name": current_rules.room_name,
		"host_name": host_name,
		"ip": host_ip,
		"port": host_port,
		"players_count": players.size(),
		"max_players": current_rules.max_players,
		"mode": int(current_rules.mode),
		"mode_name": current_rules.get_mode_name(),
		"has_password": current_rules.has_password,
		"in_progress": match_in_progress,
		"protocol_version": AppState.PROTOCOL_VERSION if AppState else 1,
	}
	if discovery:
		if not discovery._advertising:
			discovery.start_advertising(meta)
		else:
			discovery.update_advertised_meta(meta)

# --- Lobby Player & Host Actions ---

func request_set_ready(ready_flag: bool) -> void:
	if not is_connected_to_room:
		return
	if is_host:
		_apply_set_ready(1, ready_flag)
	else:
		rpc_id(1, "_c2s_set_ready", ready_flag)

@rpc("any_peer", "reliable")
func _c2s_set_ready(ready_flag: bool) -> void:
	if is_host:
		_apply_set_ready(multiplayer.get_remote_sender_id(), ready_flag)

func _apply_set_ready(peer_id: int, ready_flag: bool) -> void:
	if not players.has(peer_id):
		return
	players[peer_id]["ready"] = ready_flag
	if not ready_flag and _countdown_active:
		cancel_countdown("Um participante cancelou prontidão.")
	_broadcast_lobby_state()

func request_set_team(team_idx: int) -> void:
	if not is_connected_to_room:
		return
	if is_host:
		_apply_set_team(1, team_idx)
	else:
		rpc_id(1, "_c2s_set_team", team_idx)

@rpc("any_peer", "reliable")
func _c2s_set_team(team_idx: int) -> void:
	if is_host:
		_apply_set_team(multiplayer.get_remote_sender_id(), team_idx)

func _apply_set_team(peer_id: int, team_idx: int) -> void:
	if not players.has(peer_id):
		return
	if not current_rules.allow_team_switch and peer_id != 1:
		return
	var max_t := maxi(1, current_rules.team_count)
	players[peer_id]["team"] = clampi(team_idx, 0, max_t - 1)
	players[peer_id]["ready"] = false
	if _countdown_active:
		cancel_countdown("Equipe alterada durante a contagem.")
	_broadcast_lobby_state()

func request_bind_tag(tag_id: int) -> void:
	if not is_connected_to_room:
		return
	if is_host:
		_apply_bind_tag(1, tag_id)
	else:
		rpc_id(1, "_c2s_bind_tag", tag_id)

@rpc("any_peer", "reliable")
func _c2s_bind_tag(tag_id: int) -> void:
	if is_host:
		_apply_bind_tag(multiplayer.get_remote_sender_id(), tag_id)

func _apply_bind_tag(peer_id: int, tag_id: int) -> void:
	if not players.has(peer_id):
		return
	if tag_id < -1 or tag_id >= 16:
		return
	# Reject if already owned by another peer
	if tag_id >= 0:
		for other_id in players.keys():
			if int(other_id) != peer_id and int(players[other_id].get("tag_id", -1)) == tag_id:
				return
	players[peer_id]["tag_id"] = tag_id
	players[peer_id]["ready"] = false
	if _countdown_active:
		cancel_countdown("Cartão de identificação alterado.")
	_broadcast_lobby_state()

func request_update_loadout(primary_id: String, secondary_id: String) -> void:
	if not is_connected_to_room:
		return
	if is_host:
		_apply_update_loadout(1, primary_id, secondary_id)
	else:
		rpc_id(1, "_c2s_update_loadout", primary_id, secondary_id)

@rpc("any_peer", "reliable")
func _c2s_update_loadout(primary_id: String, secondary_id: String) -> void:
	if is_host:
		_apply_update_loadout(multiplayer.get_remote_sender_id(), primary_id, secondary_id)

func _apply_update_loadout(peer_id: int, primary_id: String, secondary_id: String) -> void:
	if not players.has(peer_id):
		return
	players[peer_id]["primary_blaster"] = _ensure_allowed_blaster(primary_id)
	players[peer_id]["secondary_blaster"] = _ensure_allowed_blaster(secondary_id)
	_broadcast_lobby_state()

func host_update_rules(new_rules: MatchRulesResource) -> void:
	if not is_host:
		return
	new_rules.enforce_mode_constraints()
	current_rules = MatchRulesResource.from_dict(new_rules.to_dict())
	# Relevant rule changes invalidate everyone's readiness (Section 07)
	for pid in players.keys():
		players[pid]["ready"] = false
		players[pid]["primary_blaster"] = _ensure_allowed_blaster(str(players[pid].get("primary_blaster", "pulse")))
		players[pid]["secondary_blaster"] = _ensure_allowed_blaster(str(players[pid].get("secondary_blaster", "orbit")))
		if current_rules.team_count > 0:
			players[pid]["team"] = int(players[pid].get("team", 0)) % current_rules.team_count
	if _countdown_active:
		cancel_countdown("Regras alteradas pelo anfitrião.")
	_broadcast_lobby_state()

func host_kick_peer(target_peer_id: int) -> void:
	if not is_host or target_peer_id == 1 or not players.has(target_peer_id):
		return
	rpc_id(target_peer_id, "_s2c_host_closing", "kicked", "Você foi removido da sala pelo anfitrião.")
	players.erase(target_peer_id)
	_disconnect_peer_deferred(target_peer_id)
	if _countdown_active:
		cancel_countdown("Participante removido durante a contagem.")
	_broadcast_lobby_state()

func validate_lobby_for_start() -> Dictionary:
	var connected_count := 0
	var used_tags: Dictionary = {}
	var team_counts: Dictionary = {}
	for pid in players.keys():
		var p: Dictionary = players[pid]
		if not bool(p.get("connected", true)):
			continue
		connected_count += 1
		if not bool(p.get("ready", false)):
			return {"valid": false, "reason": "Aguardando prontidão de %s." % str(p.get("nickname", "Jogador"))}
		var tid := int(p.get("tag_id", -1))
		if tid < 0:
			return {"valid": false, "reason": "%s precisa vincular um cartão AprilTag." % str(p.get("nickname", "Jogador"))}
		if used_tags.has(tid):
			return {"valid": false, "reason": "Cartão TAG #%02d duplicado entre participantes." % (tid + 1)}
		used_tags[tid] = pid
		if current_rules.mode == MatchRulesResource.GameMode.TEAMS or current_rules.mode == MatchRulesResource.GameMode.DUEL:
			var t := int(p.get("team", 0))
			team_counts[t] = int(team_counts.get(t, 0)) + 1

	if current_rules.mode == MatchRulesResource.GameMode.DUEL:
		if connected_count != 2:
			return {"valid": false, "reason": "Modo Duelo exige exatamente 2 participantes."}
		if team_counts.size() < 2:
			return {"valid": false, "reason": "No Duelo, cada participante deve estar em um lado diferente."}
	elif connected_count < 2:
		return {"valid": false, "reason": "São necessários pelo menos 2 participantes para iniciar."}

	if current_rules.mode == MatchRulesResource.GameMode.TEAMS:
		var populated_teams := 0
		for t in range(current_rules.team_count):
			if int(team_counts.get(t, 0)) > 0:
				populated_teams += 1
		if populated_teams < 2:
			return {"valid": false, "reason": "Não é permitido iniciar com apenas uma equipe ocupada."}
		if populated_teams < current_rules.team_count:
			return {"valid": false, "reason": "Todas as %d equipes configuradas precisam ter ao menos 1 participante." % current_rules.team_count}

	return {"valid": true, "reason": ""}

func host_request_start_countdown() -> Dictionary:
	if not is_host:
		return {"ok": false, "reason": "Somente o anfitrião pode iniciar a partida."}
	var check := validate_lobby_for_start()
	if not bool(check["valid"]):
		return {"ok": false, "reason": str(check["reason"])}
	_countdown_active = true
	_countdown_remaining = COUNTDOWN_DURATION_SEC
	_last_countdown_int = int(COUNTDOWN_DURATION_SEC)
	rpc("_s2c_countdown_state", _countdown_remaining, true, "")
	return {"ok": true, "reason": ""}

func cancel_countdown(reason: String = "Contagem cancelada.") -> void:
	if not is_host:
		return
	_countdown_active = false
	_countdown_remaining = 0.0
	_last_countdown_int = -1
	rpc("_s2c_countdown_state", 0.0, false, reason)

@rpc("authority", "call_local", "reliable")
func _s2c_countdown_state(seconds_left: float, active: bool, reason: String) -> void:
	_countdown_active = active
	_countdown_remaining = seconds_left
	countdown_updated.emit(seconds_left, active, reason)

func host_return_to_lobby() -> void:
	if not is_host:
		return
	match_in_progress = false
	session_id = _generate_session_id()
	for pid in players.keys():
		players[pid]["ready"] = false
	_broadcast_lobby_state()

@rpc("any_peer", "unreliable")
func _c2s_ping(client_msec: int) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	rpc_id(sender, "_s2c_pong", client_msec)

@rpc("authority", "unreliable")
func _s2c_pong(client_msec: int) -> void:
	var now := Time.get_ticks_msec()
	_last_pong_msec = now
	local_rtt_ms = maxi(1, now - client_msec)
	if _network_warning_active:
		_network_warning_active = false
		connection_warning.emit(false, "Conexão restabelecida.")
	latency_updated.emit(local_rtt_ms)
	rpc_id(1, "_c2s_report_rtt", local_rtt_ms)

@rpc("any_peer", "unreliable")
func _c2s_report_rtt(rtt: int) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if players.has(sender):
		players[sender]["rtt_ms"] = clampi(rtt, 0, 999)

func _auto_assign_team_for_peer(peer_id: int) -> void:
	if current_rules.team_count <= 0:
		players[peer_id]["team"] = 0
		return
	var counts: Array[int] = []
	for _i in range(current_rules.team_count):
		counts.append(0)
	for pid in players.keys():
		if int(pid) == peer_id:
			continue
		var t := clampi(int(players[pid].get("team", 0)), 0, current_rules.team_count - 1)
		counts[t] += 1
	var best_t := 0
	var min_c := 999
	for t in range(current_rules.team_count):
		if counts[t] < min_c:
			min_c = counts[t]
			best_t = t
	players[peer_id]["team"] = best_t

func _auto_assign_default_tag_if_valid(peer_id: int) -> void:
	var pref := int(players[peer_id].get("tag_id", -1))
	var used: Array[int] = []
	for pid in players.keys():
		if int(pid) != peer_id:
			var t := int(players[pid].get("tag_id", -1))
			if t >= 0:
				used.append(t)
	if pref >= 0 and pref < 16 and not used.has(pref):
		players[peer_id]["tag_id"] = pref
		return
	# Leave unbound (-1) if conflict, OR auto-pick first free tag in 0..15 for smooth UX (can be changed in lobby)
	for candidate in range(16):
		if not used.has(candidate):
			players[peer_id]["tag_id"] = candidate
			return
	players[peer_id]["tag_id"] = -1

func _ensure_allowed_blaster(blaster_id: String) -> String:
	if current_rules.allowed_blasters.has(blaster_id):
		return blaster_id
	if not current_rules.allowed_blasters.is_empty():
		return current_rules.allowed_blasters[0]
	return "pulse"

func get_tag_to_peer_map() -> Dictionary:
	var map: Dictionary = {}
	for pid in players.keys():
		var tid := int(players[pid].get("tag_id", -1))
		if tid >= 0:
			map[tid] = int(pid)
	return map
