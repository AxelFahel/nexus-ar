extends Node

signal match_started(snapshot: Dictionary)
signal state_updated(snapshot: Dictionary)
signal hit_confirmed(event: Dictionary)
signal damage_received(event: Dictionary)
signal player_eliminated(event: Dictionary)
signal player_respawned(peer_id: int, protection_sec: float)
signal reload_state_changed(peer_id: int, reloading: bool, duration_sec: float)
signal weapon_swapped(peer_id: int, active_slot: int, blaster_id: String)
signal round_changed(round_index: int, message: String)
signal pause_state_changed(paused: bool, by_name: String)
signal match_finished(summary: Dictionary)
signal action_rejected(reason: String)

var active: bool = false
var paused: bool = false
var match_id: String = ""
var session_id: String = ""
var rules: MatchRulesResource = MatchRulesResource.new()
var scoring: ScoringConfigResource = ScoringConfigResource.new()

var time_remaining_sec: float = 300.0
var elapsed_sec: float = 0.0
var round_index: int = 1
var team_scores: Dictionary = {0: 0, 1: 0, 2: 0, 3: 0}
var duel_round_wins: Dictionary = {} # peer_id -> int
var combatants: Dictionary = {}      # peer_id (int) -> Dictionary state
var active_bonus_tag_id: int = -1

var _processed_event_ids: Dictionary = {} # event_id -> true (strict deduplication!)
var _damage_history: Dictionary = {}      # victim_peer_id -> Array[{attacker: int, time: float}]
var _winner_declared: bool = false
var _announced_30s: bool = false
var _bonus_timer: float = 18.0
var _sync_accum: float = 0.0
var _client_seq: int = 0
var _host_time_sec: float = 0.0

func is_authority() -> bool:
	if rules.mode == MatchRulesResource.GameMode.TRAINING:
		return true
	return NetworkService == null or NetworkService.is_host or multiplayer.multiplayer_peer == null

func _generate_match_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "MCH-%d-%06X" % [Time.get_unix_time_from_system(), rng.randi_range(0, 0xFFFFFF)]

## Starts an authoritative multiplayer match from current NetworkService lobby state (Host only).
func host_start_match(custom_scoring: ScoringConfigResource = null) -> void:
	if not is_authority():
		return
	rules = MatchRulesResource.from_dict(NetworkService.current_rules.to_dict())
	rules.enforce_mode_constraints()
	scoring = custom_scoring if custom_scoring != null else BlasterCatalog.get_default_scoring()
	match_id = _generate_match_id()
	session_id = NetworkService.session_id
	_init_match_state(NetworkService.players)
	var snap := build_full_snapshot()
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_match_start", snap)
	else:
		_s2c_match_start(snap)

## Starts an isolated local authoritative match for headless automated tests without needing a UI lobby.
func start_local_authoritative_match(p_rules: MatchRulesResource, p_players: Dictionary, p_session_id: String = "TEST-SES", p_scoring: ScoringConfigResource = null) -> void:
	rules = MatchRulesResource.from_dict(p_rules.to_dict())
	rules.enforce_mode_constraints()
	scoring = p_scoring if p_scoring != null else BlasterCatalog.get_default_scoring()
	match_id = _generate_match_id()
	session_id = p_session_id
	_init_match_state(p_players)
	match_started.emit(build_full_snapshot())

func _init_match_state(lobby_players: Dictionary) -> void:
	active = true
	paused = false
	_winner_declared = false
	_announced_30s = false
	_processed_event_ids.clear()
	_damage_history.clear()
	time_remaining_sec = float(rules.duration_sec)
	elapsed_sec = 0.0
	_host_time_sec = 0.0
	round_index = 1
	active_bonus_tag_id = -1
	_bonus_timer = 18.0
	team_scores = {0: 0, 1: 0, 2: 0, 3: 0}
	duel_round_wins.clear()
	combatants.clear()

	for pid_var in lobby_players.keys():
		var pid := int(pid_var)
		var p: Dictionary = lobby_players[pid_var]
		var primary_id := str(p.get("primary_blaster", "pulse"))
		var secondary_id := str(p.get("secondary_blaster", "orbit"))
		var b0 := BlasterCatalog.get_blaster(primary_id)
		var b1 := BlasterCatalog.get_blaster(secondary_id)
		combatants[pid] = {
			"peer_id": pid,
			"player_id": str(p.get("player_id", "NX-%d" % pid)),
			"nickname": str(p.get("nickname", "JOGADOR %d" % pid)),
			"avatar_id": str(p.get("avatar_id", "avatar_01")),
			"team": int(p.get("team", 0)),
			"tag_id": int(p.get("tag_id", -1)),
			"connected": bool(p.get("connected", true)),
			"alive": true,
			"hp": rules.initial_hp,
			"max_hp": rules.initial_hp,
			"shield": rules.initial_shield,
			"protection_sec": 0.0,
			"respawn_sec": 0.0,
			"slots": [primary_id, secondary_id],
			"active_slot": 0,
			"ammo": [b0.magazine_capacity, b1.magazine_capacity],
			"reserve": [
				b0.magazine_capacity * rules.initial_reserve_reloads if rules.limited_ammo else -1,
				b1.magazine_capacity * rules.initial_reserve_reloads if rules.limited_ammo else -1,
			],
			"reloading": false,
			"reload_remaining_sec": 0.0,
			"reload_total_sec": 0.0,
			"last_fire_sec": -10.0,
			"points": 0,
			"eliminations": 0,
			"assists": 0,
			"deaths": 0,
			"hits": 0,
			"shots": 0,
			"last_killer_name": "",
			"last_killer_blaster": "",
		}
		duel_round_wins[pid] = 0

func stop_match_cleanly() -> void:
	active = false
	paused = false
	combatants.clear()
	_processed_event_ids.clear()
	_damage_history.clear()

func _process(delta: float) -> void:
	if not active or paused or not is_authority():
		return
	step_authoritative(delta)

## Exposed for deterministic stepping in automated unit/integration tests as well as real-time _process.
func step_authoritative(delta: float) -> void:
	if not active or paused or _winner_declared:
		return
	_host_time_sec += delta
	elapsed_sec += delta
	if rules.mode != MatchRulesResource.GameMode.TRAINING:
		time_remaining_sec = maxf(0.0, time_remaining_sec - delta)
		if not _announced_30s and time_remaining_sec <= 30.0 and time_remaining_sec > 0.0:
			_announced_30s = true
			if multiplayer.multiplayer_peer != null:
				rpc("_s2c_announce_voice", "last_30s")
			elif AudioService:
				AudioService.play_voice("last_30s")

	# Rotate temporary bonus orb target every ~20 seconds
	_bonus_timer -= delta
	if _bonus_timer <= 0.0:
		_bonus_timer = 20.0
		var alive_tags: Array[int] = []
		for c in combatants.values():
			if bool(c["alive"]) and int(c["tag_id"]) >= 0:
				alive_tags.append(int(c["tag_id"]))
		active_bonus_tag_id = alive_tags[randi() % alive_tags.size()] if not alive_tags.is_empty() else -1

	# Update per-player timers (spawn protection, reload completion, respawn countdown)
	for pid in combatants.keys():
		var c: Dictionary = combatants[pid]
		if float(c["protection_sec"]) > 0.0:
			c["protection_sec"] = maxf(0.0, float(c["protection_sec"]) - delta)

		if bool(c["reloading"]):
			if not bool(c["alive"]):
				# Cancel reload cleanly on elimination without duplicating ammo
				c["reloading"] = false
				c["reload_remaining_sec"] = 0.0
			else:
				c["reload_remaining_sec"] = float(c["reload_remaining_sec"]) - delta
				if float(c["reload_remaining_sec"]) <= 0.0:
					_complete_reload(int(pid))

		if not bool(c["alive"]) and rules.respawn_enabled and float(c["respawn_sec"]) > 0.0:
			c["respawn_sec"] = float(c["respawn_sec"]) - delta
			if float(c["respawn_sec"]) <= 0.0:
				_respawn_player(int(pid))

	# Check time expiry (prioritize match end even if someone is mid-respawn!)
	if rules.mode != MatchRulesResource.GameMode.TRAINING and time_remaining_sec <= 0.0:
		if rules.mode == MatchRulesResource.GameMode.DUEL:
			_evaluate_duel_round_end(true)
		else:
			_finish_match("time_limit")
		return

	_sync_accum += delta
	if _sync_accum >= 0.15:
		_sync_accum = 0.0
		_broadcast_state_snapshot()

# --- Client Requests -> Host Validation ---

func next_event_id(prefix: String = "EV") -> String:
	_client_seq += 1
	var uid := NetworkService.get_local_peer_id() if NetworkService else 1
	return "%s-%d-%d-%d" % [prefix, uid, round_index, _client_seq]

func submit_fire_action(observation: Dictionary) -> Dictionary:
	var uid := NetworkService.get_local_peer_id() if NetworkService else 1
	var ev := {
		"session_id": session_id,
		"round_index": round_index,
		"seq": _client_seq + 1,
		"event_id": str(observation.get("event_id", next_event_id("FIRE"))),
		"target_peer_id": int(observation.get("target_peer_id", -1)),
		"target_tag_id": int(observation.get("target_tag_id", -1)),
		"hit_zone": str(observation.get("hit_zone", "none")), # none, normal, core, shield, bonus
		"confidence": float(observation.get("confidence", 1.0)),
	}
	if is_authority():
		return process_fire_event_authoritative(uid, ev)
	else:
		rpc_id(1, "_c2s_fire_event", ev)
		return {"accepted": true, "predicted": true}

@rpc("any_peer", "reliable")
func _c2s_fire_event(ev: Dictionary) -> void:
	if not is_authority():
		return
	var sender := multiplayer.get_remote_sender_id()
	process_fire_event_authoritative(sender, ev)

## Authoritative fire & hit validation on Host (also called directly by automated unit/integration tests!).
func process_fire_event_authoritative(shooter_peer_id: int, ev: Dictionary) -> Dictionary:
	if not active or paused or _winner_declared:
		return _reject_action(shooter_peer_id, "Partida não está ativa.")
	if str(ev.get("session_id", "")) != session_id:
		return _reject_action(shooter_peer_id, "Evento de sessão expirada descartado.")
	if int(ev.get("round_index", -1)) != round_index:
		return _reject_action(shooter_peer_id, "Evento de rodada anterior descartado.")
	var event_id := str(ev.get("event_id", ""))
	if event_id.is_empty() or _processed_event_ids.has(event_id):
		return _reject_action(shooter_peer_id, "Evento duplicado ignorado.")
	if not combatants.has(shooter_peer_id):
		return _reject_action(shooter_peer_id, "Participante não autorizado.")

	var shooter: Dictionary = combatants[shooter_peer_id]
	if not bool(shooter["alive"]) or not bool(shooter["connected"]):
		return _reject_action(shooter_peer_id, "Jogador inativo ou eliminado.")
	if bool(shooter["reloading"]):
		return _reject_action(shooter_peer_id, "Recarga em andamento.")

	var slot := int(shooter["active_slot"])
	var blaster_id := str(shooter["slots"][slot])
	var blaster := BlasterCatalog.get_blaster(blaster_id)
	var cur_ammo := int(shooter["ammo"][slot])
	if cur_ammo <= 0:
		return _reject_action(shooter_peer_id, "Sem cargas no carregador.")

	# Rate-limit fire interval (small 15% jitter tolerance for network)
	if (_host_time_sec - float(shooter["last_fire_sec"])) < (blaster.fire_interval_sec * 0.85):
		return _reject_action(shooter_peer_id, "Intervalo de disparo inválido.")

	# Mark event_id processed BEFORE applying effects so replays can never double-apply
	_processed_event_ids[event_id] = true
	shooter["last_fire_sec"] = _host_time_sec
	shooter["ammo"][slot] = cur_ammo - 1
	shooter["shots"] = int(shooter["shots"]) + 1

	# First offensive action immediately terminates shooter's spawn protection (Section 13)
	if float(shooter["protection_sec"]) > 0.0:
		shooter["protection_sec"] = 0.0

	var target_peer := int(ev.get("target_peer_id", -1))
	var target_tag := int(ev.get("target_tag_id", -1))
	var zone := str(ev.get("hit_zone", "none"))

	var outcome := {
		"accepted": true,
		"event_id": event_id,
		"shooter_peer_id": shooter_peer_id,
		"shooter_name": str(shooter["nickname"]),
		"blaster_id": blaster_id,
		"target_peer_id": target_peer,
		"hit_zone": "miss",
		"damage_applied": 0,
		"shield_absorbed": 0,
		"points_awarded": 0,
		"eliminated": false,
		"target_hp_after": -1,
		"target_shield_after": -1,
		"invalid_reason": "",
	}

	if zone == "none" or target_peer < 0 or not combatants.has(target_peer):
		_broadcast_state_snapshot()
		return outcome

	# Reject self-hit
	if target_peer == shooter_peer_id:
		outcome["hit_zone"] = "invalid"
		outcome["invalid_reason"] = "self_target"
		_emit_hit_event(outcome)
		return outcome

	var target: Dictionary = combatants[target_peer]
	# Verify target tag binding matches authorized session card!
	if target_tag >= 0 and int(target["tag_id"]) != target_tag:
		outcome["hit_zone"] = "invalid"
		outcome["invalid_reason"] = "tag_mismatch"
		_emit_hit_event(outcome)
		return outcome

	if not bool(target["alive"]):
		outcome["hit_zone"] = "invalid"
		outcome["invalid_reason"] = "target_eliminated"
		_emit_hit_event(outcome)
		return outcome

	if float(target["protection_sec"]) > 0.0:
		outcome["hit_zone"] = "protected"
		outcome["invalid_reason"] = "spawn_protection"
		_emit_hit_event(outcome)
		return outcome

	var same_team := (rules.mode == MatchRulesResource.GameMode.TEAMS) and (int(shooter["team"]) == int(target["team"]))
	if same_team and not rules.friendly_fire:
		outcome["hit_zone"] = "friendly_blocked"
		outcome["invalid_reason"] = "friendly_fire_off"
		_emit_hit_event(outcome)
		return outcome

	# Confirmed valid hit!
	shooter["hits"] = int(shooter["hits"]) + 1
	var raw_damage := blaster.virtual_damage
	var shield_before := int(target["shield"])
	var shield_abs := mini(shield_before, raw_damage)
	var hp_damage := raw_damage - shield_abs
	var hp_before := int(target["hp"])
	var hp_after := clampi(hp_before - hp_damage, 0, int(target["max_hp"]))
	target["shield"] = maxi(0, shield_before - shield_abs)
	target["hp"] = hp_after

	# Points: core vs normal are mutually exclusive; core does NOT multiply virtual damage; friendly fire NEVER awards points!
	var pts := 0
	var resolved_zone := zone
	if shield_abs > 0 and hp_damage == 0:
		resolved_zone = "shield"
		pts = scoring.hit_shield_points
	elif zone == "bonus" and target_tag == active_bonus_tag_id:
		resolved_zone = "bonus"
		pts = scoring.bonus_target_points
		active_bonus_tag_id = -1
	elif zone == "core":
		resolved_zone = "core"
		pts = scoring.hit_core_points
	else:
		resolved_zone = "normal"
		pts = scoring.hit_normal_points

	if same_team:
		pts = 0

	if pts > 0:
		_add_points(shooter_peer_id, pts)

	# Record damage contribution for 10-second assist tracking (excluding friendly fire)
	if not same_team and (hp_damage > 0 or shield_abs > 0):
		if not _damage_history.has(target_peer):
			_damage_history[target_peer] = []
		(_damage_history[target_peer] as Array).append({"attacker": shooter_peer_id, "time": _host_time_sec})

	outcome["hit_zone"] = resolved_zone
	outcome["damage_applied"] = hp_damage
	outcome["shield_absorbed"] = shield_abs
	outcome["points_awarded"] = pts
	outcome["target_hp_after"] = hp_after
	outcome["target_shield_after"] = int(target["shield"])

	# Check elimination!
	if hp_after <= 0 and hp_before > 0:
		outcome["eliminated"] = true
		_handle_elimination(shooter_peer_id, target_peer, blaster_id, same_team)

	_emit_hit_event(outcome)
	_emit_damage_event(target_peer, shooter_peer_id, str(shooter["nickname"]), blaster_id, hp_damage, shield_abs, hp_after)
	_broadcast_state_snapshot()
	_check_victory_conditions()
	return outcome

func _handle_elimination(killer_id: int, victim_id: int, blaster_id: String, same_team: bool) -> void:
	var victim: Dictionary = combatants[victim_id]
	var killer: Dictionary = combatants[killer_id]
	victim["alive"] = false
	victim["hp"] = 0
	victim["deaths"] = int(victim["deaths"]) + 1
	victim["reloading"] = false
	victim["reload_remaining_sec"] = 0.0
	victim["last_killer_name"] = str(killer["nickname"])
	victim["last_killer_blaster"] = blaster_id
	victim["respawn_sec"] = float(rules.respawn_delay_sec) if rules.respawn_enabled else 0.0

	if not same_team:
		killer["eliminations"] = int(killer["eliminations"]) + 1
		_add_points(killer_id, scoring.elimination_points)

	# Award assists to distinct eligible attackers who contributed in last 10s of this life
	var assisted_peers: Array[int] = []
	var contribs: Array = _damage_history.get(victim_id, [])
	for entry in contribs:
		var att := int(entry["attacker"])
		var t := float(entry["time"])
		if att == killer_id or att == victim_id or assisted_peers.has(att):
			continue
		if (_host_time_sec - t) <= scoring.assist_window_sec and combatants.has(att):
			var att_same_team := (rules.mode == MatchRulesResource.GameMode.TEAMS) and (int(combatants[att]["team"]) == int(victim["team"]))
			if not att_same_team:
				assisted_peers.append(att)
				combatants[att]["assists"] = int(combatants[att]["assists"]) + 1
				_add_points(att, scoring.assist_points)
	_damage_history.erase(victim_id)

	var elim_ev := {
		"victim_peer_id": victim_id,
		"victim_name": str(victim["nickname"]),
		"killer_peer_id": killer_id,
		"killer_name": str(killer["nickname"]),
		"blaster_id": blaster_id,
		"respawn_sec": float(victim["respawn_sec"]),
		"respawn_enabled": rules.respawn_enabled,
		"assists": assisted_peers,
		"killer_points": int(killer["points"]),
	}
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_player_eliminated", elim_ev)
	else:
		_s2c_player_eliminated(elim_ev)

func _respawn_player(peer_id: int) -> void:
	if not combatants.has(peer_id) or _winner_declared:
		return
	var c: Dictionary = combatants[peer_id]
	c["alive"] = true
	c["hp"] = rules.initial_hp
	c["shield"] = rules.initial_shield
	c["protection_sec"] = rules.spawn_protection_sec
	c["respawn_sec"] = 0.0
	c["reloading"] = false
	c["reload_remaining_sec"] = 0.0
	# Restore magazine on respawn cleanly according to mode
	for i in range(2):
		var b := BlasterCatalog.get_blaster(str(c["slots"][i]))
		if not rules.limited_ammo:
			c["ammo"][i] = b.magazine_capacity
		else:
			var cur := int(c["ammo"][i])
			var res := int(c["reserve"][i])
			if cur == 0 and res > 0:
				var take := mini(b.magazine_capacity, res)
				c["ammo"][i] = take
				c["reserve"][i] = res - take
	_damage_history.erase(peer_id)
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_player_respawned", peer_id, rules.spawn_protection_sec)
	else:
		_s2c_player_respawned(peer_id, rules.spawn_protection_sec)
	_broadcast_state_snapshot()

# --- Reload & Weapon Swap ---

func request_reload() -> Dictionary:
	var uid := NetworkService.get_local_peer_id() if NetworkService else 1
	if is_authority():
		return process_reload_authoritative(uid)
	rpc_id(1, "_c2s_reload_start")
	return {"accepted": true}

@rpc("any_peer", "reliable")
func _c2s_reload_start() -> void:
	if is_authority():
		process_reload_authoritative(multiplayer.get_remote_sender_id())

func process_reload_authoritative(peer_id: int) -> Dictionary:
	if not active or paused or _winner_declared or not combatants.has(peer_id):
		return _reject_action(peer_id, "Não é possível recarregar agora.")
	var c: Dictionary = combatants[peer_id]
	if not bool(c["alive"]):
		return _reject_action(peer_id, "Eliminado.")
	if bool(c["reloading"]):
		return _reject_action(peer_id, "Recarga já em andamento.")
	var slot := int(c["active_slot"])
	var b := BlasterCatalog.get_blaster(str(c["slots"][slot]))
	var cur := int(c["ammo"][slot])
	if cur >= b.magazine_capacity:
		return _reject_action(peer_id, "Célula de energia já está cheia.")
	if rules.limited_ammo and int(c["reserve"][slot]) <= 0:
		return _reject_action(peer_id, "Sem cargas na reserva.")

	c["reloading"] = true
	c["reload_total_sec"] = b.reload_time_sec
	c["reload_remaining_sec"] = b.reload_time_sec
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_reload_state", peer_id, true, b.reload_time_sec)
	else:
		_s2c_reload_state(peer_id, true, b.reload_time_sec)
	_broadcast_state_snapshot()
	return {"accepted": true, "duration_sec": b.reload_time_sec}

func _complete_reload(peer_id: int) -> void:
	if not combatants.has(peer_id):
		return
	var c: Dictionary = combatants[peer_id]
	if not bool(c["alive"]) or not bool(c["reloading"]):
		c["reloading"] = false
		return
	var slot := int(c["active_slot"])
	var b := BlasterCatalog.get_blaster(str(c["slots"][slot]))
	var cur := int(c["ammo"][slot])
	var needed := maxi(0, b.magazine_capacity - cur)
	if rules.limited_ammo:
		var avail := int(c["reserve"][slot])
		var transfer := mini(needed, avail)
		c["ammo"][slot] = cur + transfer
		c["reserve"][slot] = avail - transfer
	else:
		c["ammo"][slot] = b.magazine_capacity
	c["reloading"] = false
	c["reload_remaining_sec"] = 0.0
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_reload_state", peer_id, false, 0.0)
	else:
		_s2c_reload_state(peer_id, false, 0.0)
	_broadcast_state_snapshot()

func request_swap_weapon(target_slot: int = -1) -> Dictionary:
	var uid := NetworkService.get_local_peer_id() if NetworkService else 1
	if is_authority():
		return process_swap_authoritative(uid, target_slot)
	rpc_id(1, "_c2s_swap_weapon", target_slot)
	return {"accepted": true}

@rpc("any_peer", "reliable")
func _c2s_swap_weapon(target_slot: int) -> void:
	if is_authority():
		process_swap_authoritative(multiplayer.get_remote_sender_id(), target_slot)

func process_swap_authoritative(peer_id: int, target_slot: int = -1) -> Dictionary:
	if not active or paused or _winner_declared or not combatants.has(peer_id):
		return _reject_action(peer_id, "Troca indisponível agora.")
	var c: Dictionary = combatants[peer_id]
	if not bool(c["alive"]):
		return _reject_action(peer_id, "Eliminado.")
	var cur_slot := int(c["active_slot"])
	var next_slot := (1 - cur_slot) if target_slot < 0 else clampi(target_slot, 0, 1)
	if next_slot == cur_slot:
		return {"accepted": false}
	# Cancel any active reload safely without duplicating ammo
	if bool(c["reloading"]):
		c["reloading"] = false
		c["reload_remaining_sec"] = 0.0
		if multiplayer.multiplayer_peer != null:
			rpc("_s2c_reload_state", peer_id, false, 0.0)
		else:
			_s2c_reload_state(peer_id, false, 0.0)
	c["active_slot"] = next_slot
	var bid := str(c["slots"][next_slot])
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_weapon_swapped", peer_id, next_slot, bid)
	else:
		_s2c_weapon_swapped(peer_id, next_slot, bid)
	_broadcast_state_snapshot()
	return {"accepted": true, "slot": next_slot, "blaster_id": bid}

func host_set_global_pause(p_paused: bool) -> void:
	if not is_authority() or not active:
		return
	paused = p_paused
	var by := str(combatants.get(1, {}).get("nickname", "Anfitrião"))
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_pause_state", paused, by)
	else:
		_s2c_pause_state(paused, by)

func host_mark_peer_connection(peer_id: int, connected_flag: bool) -> void:
	if combatants.has(peer_id):
		combatants[peer_id]["connected"] = connected_flag
		_broadcast_state_snapshot()

func host_handle_reconnect(old_peer_id: int, new_peer_id: int) -> void:
	if not is_authority() or not combatants.has(old_peer_id):
		return
	var c: Dictionary = combatants[old_peer_id]
	c["peer_id"] = new_peer_id
	c["connected"] = true
	combatants.erase(old_peer_id)
	combatants[new_peer_id] = c
	if duel_round_wins.has(old_peer_id):
		duel_round_wins[new_peer_id] = duel_round_wins[old_peer_id]
		duel_round_wins.erase(old_peer_id)
	var snap := build_full_snapshot()
	if multiplayer.multiplayer_peer != null:
		rpc_id(new_peer_id, "_s2c_match_start", snap)
		_broadcast_state_snapshot()

# --- Scoring & Victory Logic ---

func _add_points(peer_id: int, pts: int) -> void:
	if not combatants.has(peer_id) or pts <= 0:
		return
	combatants[peer_id]["points"] = int(combatants[peer_id]["points"]) + pts
	if rules.mode == MatchRulesResource.GameMode.TEAMS:
		var t := int(combatants[peer_id]["team"])
		team_scores[t] = int(team_scores.get(t, 0)) + pts

func _check_victory_conditions() -> void:
	if _winner_declared or not active:
		return
	match rules.mode:
		MatchRulesResource.GameMode.FFA:
			if rules.score_target > 0:
				for c in combatants.values():
					if int(c["points"]) >= rules.score_target:
						_finish_match("score_target")
						return
		MatchRulesResource.GameMode.TEAMS:
			if rules.score_target > 0:
				for t in range(rules.team_count):
					if int(team_scores.get(t, 0)) >= rules.score_target:
						_finish_match("score_target")
						return
		MatchRulesResource.GameMode.LAST_STANDING:
			var alive_peers: Array[int] = []
			for pid in combatants.keys():
				if bool(combatants[pid]["alive"]):
					alive_peers.append(int(pid))
			if alive_peers.size() <= 1:
				_finish_match("last_standing")
		MatchRulesResource.GameMode.DUEL:
			var alive_peers: Array[int] = []
			for pid in combatants.keys():
				if bool(combatants[pid]["alive"]):
					alive_peers.append(int(pid))
			if alive_peers.size() <= 1:
				_evaluate_duel_round_end(false)

func _evaluate_duel_round_end(by_timeout: bool) -> void:
	var alive_peers: Array[int] = []
	for pid in combatants.keys():
		if bool(combatants[pid]["alive"]):
			alive_peers.append(int(pid))
	var round_winner := -1
	if alive_peers.size() == 1:
		round_winner = alive_peers[0]
	elif by_timeout and alive_peers.size() == 2:
		var p0: Dictionary = combatants[alive_peers[0]]
		var p1: Dictionary = combatants[alive_peers[1]]
		if int(p0["hp"]) > int(p1["hp"]):
			round_winner = alive_peers[0]
		elif int(p1["hp"]) > int(p0["hp"]):
			round_winner = alive_peers[1]

	if round_winner >= 0:
		duel_round_wins[round_winner] = int(duel_round_wins.get(round_winner, 0)) + 1
		var needed := int(rules.duel_best_of / 2) + 1
		if int(duel_round_wins[round_winner]) >= needed:
			_finish_match("duel_rounds")
			return
		round_index += 1
		_reset_for_next_duel_round("Rodada %d — %s venceu a anterior!" % [round_index, str(combatants[round_winner]["nickname"])])
	else:
		# Tied round repeats without incrementing win counts (Section 14)
		round_index += 1
		_reset_for_next_duel_round("Empate! Repetindo rodada %d." % round_index)

func _reset_for_next_duel_round(msg: String) -> void:
	time_remaining_sec = float(rules.duration_sec)
	_damage_history.clear()
	for pid in combatants.keys():
		var c: Dictionary = combatants[pid]
		c["alive"] = true
		c["hp"] = rules.initial_hp
		c["shield"] = rules.initial_shield
		c["protection_sec"] = rules.spawn_protection_sec
		c["reloading"] = false
		c["reload_remaining_sec"] = 0.0
		for i in range(2):
			var b := BlasterCatalog.get_blaster(str(c["slots"][i]))
			c["ammo"][i] = b.magazine_capacity
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_round_changed", round_index, msg)
	else:
		_s2c_round_changed(round_index, msg)
	_broadcast_state_snapshot()

func _finish_match(reason: String) -> void:
	if _winner_declared:
		return
	_winner_declared = true
	active = false
	paused = false

	# 1. Determine winner BEFORE victory bonus!
	var is_draw := false
	var winner_team := -1
	var winner_peer := -1

	if rules.mode == MatchRulesResource.GameMode.TEAMS:
		var best_score := -1
		var tied := false
		for t in range(rules.team_count):
			var sc := int(team_scores.get(t, 0))
			if sc > best_score:
				best_score = sc
				winner_team = t
				tied = false
			elif sc == best_score:
				tied = true
		if tied:
			is_draw = true
			winner_team = -1
	elif rules.mode == MatchRulesResource.GameMode.DUEL:
		var best_rw := -1
		var tied := false
		for pid in combatants.keys():
			var rw := int(duel_round_wins.get(pid, 0))
			if rw > best_rw:
				best_rw = rw
				winner_peer = int(pid)
				tied = false
			elif rw == best_rw:
				tied = true
		if tied:
			is_draw = true
			winner_peer = -1
	elif rules.mode == MatchRulesResource.GameMode.LAST_STANDING:
		var alive_peers: Array[int] = []
		for pid in combatants.keys():
			if bool(combatants[pid]["alive"]):
				alive_peers.append(int(pid))
		if alive_peers.size() == 1:
			winner_peer = alive_peers[0]
		elif alive_peers.is_empty():
			is_draw = true
		else:
			# Time expired with multiple survivors -> highest points or draw
			var res := _highest_points_peer()
			winner_peer = res["winner_peer"]
			is_draw = res["is_draw"]
	else: # FFA
		var res := _highest_points_peer()
		winner_peer = res["winner_peer"]
		is_draw = res["is_draw"]

	# 2. Calculate MVP STRICTLY BEFORE victory bonus (points -> assists -> accuracy)
	var mvp_peer := _compute_mvp_before_bonus()

	# 3. Apply individual victory bonus (+250) strictly AFTER winner & MVP are locked!
	var ranking: Array[Dictionary] = []
	for pid in combatants.keys():
		var c: Dictionary = combatants[pid].duplicate(true)
		var base_pts := int(c["points"])
		var won := false
		if not is_draw:
			if rules.mode == MatchRulesResource.GameMode.TEAMS:
				won = (int(c["team"]) == winner_team)
			else:
				won = (int(pid) == winner_peer)
		var bonus := scoring.victory_bonus_points if won else 0
		var shots := int(c["shots"])
		var acc := 0.0 if shots <= 0 else snappedf((float(c["hits"]) / float(shots)) * 100.0, 0.1)
		ranking.append({
			"peer_id": int(pid),
			"player_id": str(c["player_id"]),
			"nickname": str(c["nickname"]),
			"avatar_id": str(c["avatar_id"]),
			"team": int(c["team"]),
			"blaster_id": str(c["slots"][int(c["active_slot"])]),
			"points_base": base_pts,
			"victory_bonus": bonus,
			"points_total": base_pts + bonus,
			"eliminations": int(c["eliminations"]),
			"assists": int(c["assists"]),
			"deaths": int(c["deaths"]),
			"hits": int(c["hits"]),
			"shots": shots,
			"accuracy_pct": acc,
			"duel_rounds": int(duel_round_wins.get(pid, 0)),
			"won": won,
			"is_mvp": (int(pid) == mvp_peer),
			"rtt_ms": int(NetworkService.players.get(pid, {}).get("rtt_ms", 0)) if NetworkService else 0,
		})

	ranking.sort_custom(func(a, b):
		if int(a["points_base"]) != int(b["points_base"]):
			return int(a["points_base"]) > int(b["points_base"])
		if int(a["assists"]) != int(b["assists"]):
			return int(a["assists"]) > int(b["assists"])
		return float(a["accuracy_pct"]) > float(b["accuracy_pct"])
	)

	var mvp_entry: Dictionary = {}
	for r in ranking:
		if bool(r["is_mvp"]):
			mvp_entry = r
			break

	var summary := {
		"match_id": match_id,
		"session_id": session_id,
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"mode": int(rules.mode),
		"mode_name": rules.get_mode_name(),
		"room_name": rules.room_name,
		"end_reason": reason,
		"duration_played_sec": int(round(elapsed_sec)),
		"is_draw": is_draw,
		"winner_team": winner_team,
		"winner_peer": winner_peer,
		"team_scores": team_scores.duplicate(true),
		"team_count": rules.team_count,
		"mvp": mvp_entry,
		"ranking": ranking,
	}

	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_match_finished", summary)
	else:
		_s2c_match_finished(summary)

func _highest_points_peer() -> Dictionary:
	var best_p := -1
	var best_id := -1
	var tied := false
	for pid in combatants.keys():
		var pts := int(combatants[pid]["points"])
		if pts > best_p:
			best_p = pts
			best_id = int(pid)
			tied = false
		elif pts == best_p:
			tied = true
	return {"winner_peer": -1 if tied else best_id, "is_draw": tied}

func _compute_mvp_before_bonus() -> int:
	var best_peer := -1
	var best_pts := -1
	var best_ast := -1
	var best_acc := -1.0
	for pid in combatants.keys():
		var c: Dictionary = combatants[pid]
		var pts := int(c["points"])
		var ast := int(c["assists"])
		var shots := int(c["shots"])
		var acc := 0.0 if shots <= 0 else (float(c["hits"]) / float(shots))
		var better := false
		if pts > best_pts:
			better = true
		elif pts == best_pts and ast > best_ast:
			better = true
		elif pts == best_pts and ast == best_ast and acc > best_acc:
			better = true
		if better:
			best_peer = int(pid)
			best_pts = pts
			best_ast = ast
			best_acc = acc
	return best_peer

# --- Snapshots & RPCs ---

func build_full_snapshot() -> Dictionary:
	return {
		"match_id": match_id,
		"session_id": session_id,
		"rules": rules.to_dict(),
		"scoring": scoring.to_dict(),
		"time_remaining_sec": time_remaining_sec,
		"elapsed_sec": elapsed_sec,
		"round_index": round_index,
		"paused": paused,
		"team_scores": team_scores.duplicate(true),
		"duel_round_wins": duel_round_wins.duplicate(true),
		"active_bonus_tag_id": active_bonus_tag_id,
		"combatants": combatants.duplicate(true),
	}

func build_incremental_delta() -> Dictionary:
	var compact_c: Dictionary = {}
	for pid in combatants.keys():
		var c: Dictionary = combatants[pid]
		compact_c[pid] = {
			"al": c["alive"], "hp": c["hp"], "sh": c["shield"],
			"pr": snappedf(float(c["protection_sec"]), 0.1),
			"rs": snappedf(float(c["respawn_sec"]), 0.1),
			"sl": c["active_slot"], "am": c["ammo"], "rv": c["reserve"],
			"rl": c["reloading"], "rr": snappedf(float(c["reload_remaining_sec"]), 0.05),
			"pt": c["points"], "el": c["eliminations"], "as": c["assists"],
			"dt": c["deaths"], "ht": c["hits"], "st": c["shots"], "cn": c["connected"],
		}
	return {
		"delta": true,
		"time_remaining_sec": snappedf(time_remaining_sec, 0.05),
		"round_index": round_index,
		"paused": paused,
		"team_scores": team_scores.duplicate(true),
		"duel_round_wins": duel_round_wins.duplicate(true),
		"active_bonus_tag_id": active_bonus_tag_id,
		"c": compact_c,
	}

func _broadcast_state_snapshot() -> void:
	var delta_snap := build_incremental_delta()
	if multiplayer.multiplayer_peer != null and not multiplayer.get_peers().is_empty():
		rpc("_s2c_state_snapshot", delta_snap)
	else:
		_s2c_state_snapshot(delta_snap)

func _emit_hit_event(ev: Dictionary) -> void:
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_hit_confirmed", ev)
	else:
		_s2c_hit_confirmed(ev)

func _emit_damage_event(target_peer: int, attacker_peer: int, attacker_name: String, blaster_id: String, dmg: int, shield_abs: int, hp_after: int) -> void:
	if dmg <= 0 and shield_abs <= 0:
		return
	var dev := {
		"target_peer_id": target_peer,
		"attacker_peer_id": attacker_peer,
		"attacker_name": attacker_name,
		"blaster_id": blaster_id,
		"damage": dmg,
		"shield_absorbed": shield_abs,
		"hp_after": hp_after,
	}
	if multiplayer.multiplayer_peer != null:
		rpc("_s2c_damage_received", dev)
	else:
		_s2c_damage_received(dev)

func _reject_action(peer_id: int, reason: String) -> Dictionary:
	if multiplayer.multiplayer_peer != null and peer_id != 1 and multiplayer.get_peers().has(peer_id):
		rpc_id(peer_id, "_s2c_action_rejected", reason)
	else:
		action_rejected.emit(reason)
	return {"accepted": false, "reason": reason}

@rpc("authority", "call_local", "reliable")
func _s2c_match_start(snap: Dictionary) -> void:
	_apply_snapshot(snap)
	active = true
	_winner_declared = false
	match_started.emit(snap)

@rpc("authority", "call_local", "unreliable_ordered")
func _s2c_state_snapshot(snap: Dictionary) -> void:
	_apply_snapshot(snap)
	state_updated.emit(snap)

func _apply_snapshot(snap: Dictionary) -> void:
	match_id = str(snap.get("match_id", match_id))
	session_id = str(snap.get("session_id", session_id))
	if snap.has("rules"):
		rules = MatchRulesResource.from_dict(snap["rules"])
	if snap.has("scoring"):
		scoring = ScoringConfigResource.from_dict(snap["scoring"])
	time_remaining_sec = float(snap.get("time_remaining_sec", time_remaining_sec))
	elapsed_sec = float(snap.get("elapsed_sec", elapsed_sec))
	round_index = int(snap.get("round_index", round_index))
	paused = bool(snap.get("paused", false))
	team_scores = snap.get("team_scores", team_scores).duplicate(true)
	duel_round_wins = snap.get("duel_round_wins", duel_round_wins).duplicate(true)
	active_bonus_tag_id = int(snap.get("active_bonus_tag_id", -1))
	if bool(snap.get("delta", false)):
		var cc: Dictionary = snap.get("c", {})
		for pid in cc.keys():
			if combatants.has(pid):
				var d: Dictionary = cc[pid]
				var t: Dictionary = combatants[pid]
				t["alive"] = d["al"]; t["hp"] = d["hp"]; t["shield"] = d["sh"]
				t["protection_sec"] = d["pr"]; t["respawn_sec"] = d["rs"]
				t["active_slot"] = d["sl"]; t["ammo"] = d["am"]; t["reserve"] = d["rv"]
				t["reloading"] = d["rl"]; t["reload_remaining_sec"] = d["rr"]
				t["points"] = d["pt"]; t["eliminations"] = d["el"]; t["assists"] = d["as"]
				t["deaths"] = d["dt"]; t["hits"] = d["ht"]; t["shots"] = d["st"]; t["connected"] = d["cn"]
	else:
		combatants = snap.get("combatants", combatants).duplicate(true)

@rpc("authority", "call_local", "reliable")
func _s2c_hit_confirmed(ev: Dictionary) -> void:
	hit_confirmed.emit(ev)

@rpc("authority", "call_local", "reliable")
func _s2c_damage_received(ev: Dictionary) -> void:
	damage_received.emit(ev)

@rpc("authority", "call_local", "reliable")
func _s2c_player_eliminated(ev: Dictionary) -> void:
	player_eliminated.emit(ev)

@rpc("authority", "call_local", "reliable")
func _s2c_player_respawned(peer_id: int, protection_sec: float) -> void:
	player_respawned.emit(peer_id, protection_sec)

@rpc("authority", "call_local", "reliable")
func _s2c_reload_state(peer_id: int, reloading: bool, duration_sec: float) -> void:
	reload_state_changed.emit(peer_id, reloading, duration_sec)

@rpc("authority", "call_local", "reliable")
func _s2c_weapon_swapped(peer_id: int, active_slot: int, blaster_id: String) -> void:
	weapon_swapped.emit(peer_id, active_slot, blaster_id)

@rpc("authority", "call_local", "reliable")
func _s2c_round_changed(new_round: int, msg: String) -> void:
	round_index = new_round
	round_changed.emit(new_round, msg)

@rpc("authority", "call_local", "reliable")
func _s2c_pause_state(p_paused: bool, by_name: String) -> void:
	paused = p_paused
	pause_state_changed.emit(paused, by_name)

@rpc("authority", "call_local", "reliable")
func _s2c_announce_voice(key: String) -> void:
	if AudioService:
		AudioService.play_voice(key)

@rpc("authority", "reliable")
func _s2c_action_rejected(reason: String) -> void:
	action_rejected.emit(reason)

@rpc("authority", "call_local", "reliable")
func _s2c_match_finished(summary: Dictionary) -> void:
	active = false
	paused = false
	_winner_declared = true

	# Compute local player's outcome & record once by match_id in StorageService
	var local_peer := NetworkService.get_local_peer_id() if NetworkService else 1
	var local_entry: Dictionary = {}
	for r in summary.get("ranking", []):
		if int(r.get("peer_id", -1)) == local_peer:
			local_entry = r
			break
	var local_outcome := "draw"
	if not bool(summary.get("is_draw", false)):
		local_outcome = "victory" if bool(local_entry.get("won", false)) else "defeat"

	var enriched := summary.duplicate(true)
	enriched["local_outcome"] = local_outcome
	enriched["local_points"] = int(local_entry.get("points_total", 0))
	enriched["local_eliminations"] = int(local_entry.get("eliminations", 0))
	enriched["local_assists"] = int(local_entry.get("assists", 0))
	enriched["local_deaths"] = int(local_entry.get("deaths", 0))
	enriched["local_hits"] = int(local_entry.get("hits", 0))
	enriched["local_shots"] = int(local_entry.get("shots", 0))
	enriched["local_blaster"] = str(local_entry.get("blaster_id", "pulse"))

	if StorageService:
		StorageService.record_match_result(enriched)
	if AppState:
		AppState.last_match_summary = enriched
	match_finished.emit(enriched)

func get_local_combatant() -> Dictionary:
	var uid := NetworkService.get_local_peer_id() if NetworkService else 1
	return combatants.get(uid, {})
