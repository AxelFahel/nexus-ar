class_name MatchRulesResource
extends Resource

enum GameMode {
	FFA = 0,            # Todos contra todos
	TEAMS = 1,          # Equipes (2 ou 4)
	LAST_STANDING = 2,  # Último sobrevivente
	DUEL = 3,           # Duelo (2 jogadores, Bo3 / Bo5)
	TRAINING = 4,       # Treinamento offline
}

@export var room_name: String = "Arena NEXUS"
@export var has_password: bool = false
@export var max_players: int = 8
@export var mode: GameMode = GameMode.TEAMS
@export var team_count: int = 2
@export var duration_sec: int = 300
@export var score_target: int = 2500
@export var initial_hp: int = 100
@export var initial_shield: int = 0
@export var respawn_enabled: bool = true
@export var respawn_delay_sec: int = 3
@export var spawn_protection_sec: float = 2.0
@export var limited_ammo: bool = false
@export var initial_reserve_reloads: int = 3
@export var allow_team_switch: bool = true
@export var friendly_fire: bool = false
@export var duel_best_of: int = 3
@export var reconnect_window_sec: int = 45
@export var allowed_blasters: PackedStringArray = PackedStringArray(["pulse", "volt", "nova", "orbit", "titan", "spectra"])

func to_dict() -> Dictionary:
	return {
		"room_name": room_name,
		"has_password": has_password,
		"max_players": max_players,
		"mode": int(mode),
		"team_count": team_count,
		"duration_sec": duration_sec,
		"score_target": score_target,
		"initial_hp": initial_hp,
		"initial_shield": initial_shield,
		"respawn_enabled": respawn_enabled,
		"respawn_delay_sec": respawn_delay_sec,
		"spawn_protection_sec": spawn_protection_sec,
		"limited_ammo": limited_ammo,
		"initial_reserve_reloads": initial_reserve_reloads,
		"allow_team_switch": allow_team_switch,
		"friendly_fire": friendly_fire,
		"duel_best_of": duel_best_of,
		"reconnect_window_sec": reconnect_window_sec,
		"allowed_blasters": Array(allowed_blasters),
	}

static func from_dict(d: Dictionary) -> MatchRulesResource:
	var r := MatchRulesResource.new()
	r.room_name = str(d.get("room_name", "Arena NEXUS")).strip_edges().left(32)
	if r.room_name.is_empty():
		r.room_name = "Arena NEXUS"
	r.has_password = bool(d.get("has_password", false))
	r.max_players = clampi(int(d.get("max_players", 8)), 2, 12)
	r.mode = clampi(int(d.get("mode", GameMode.TEAMS)), 0, 4) as GameMode
	r.team_count = 4 if int(d.get("team_count", 2)) == 4 else 2
	r.duration_sec = clampi(int(d.get("duration_sec", 300)), 60, 1200)
	r.score_target = clampi(int(d.get("score_target", 2500)), 0, 50000)
	r.initial_hp = clampi(int(d.get("initial_hp", 100)), 50, 300)
	r.initial_shield = clampi(int(d.get("initial_shield", 0)), 0, 100)
	r.respawn_enabled = bool(d.get("respawn_enabled", true))
	r.respawn_delay_sec = clampi(int(d.get("respawn_delay_sec", 3)), 1, 15)
	r.spawn_protection_sec = clampf(float(d.get("spawn_protection_sec", 2.0)), 0.0, 8.0)
	r.limited_ammo = bool(d.get("limited_ammo", false))
	r.initial_reserve_reloads = clampi(int(d.get("initial_reserve_reloads", 3)), 1, 10)
	r.allow_team_switch = bool(d.get("allow_team_switch", true))
	r.friendly_fire = bool(d.get("friendly_fire", false))
	r.duel_best_of = 5 if int(d.get("duel_best_of", 3)) == 5 else 3
	r.reconnect_window_sec = clampi(int(d.get("reconnect_window_sec", 45)), 10, 120)
	var ab: Array = d.get("allowed_blasters", ["pulse", "volt", "nova", "orbit", "titan", "spectra"])
	var clean_ab := PackedStringArray()
	for bid in ab:
		var s := str(bid)
		if s in ["pulse", "volt", "nova", "orbit", "titan", "spectra"] and not clean_ab.has(s):
			clean_ab.append(s)
	if clean_ab.is_empty():
		clean_ab = PackedStringArray(["pulse"])
	r.allowed_blasters = clean_ab
	r.enforce_mode_constraints()
	return r

func enforce_mode_constraints() -> void:
	max_players = clampi(max_players, 2, 12)
	if mode == GameMode.DUEL:
		max_players = 2
		team_count = 2
		respawn_enabled = false
		friendly_fire = false
	elif mode == GameMode.LAST_STANDING:
		respawn_enabled = false
		team_count = 0
		friendly_fire = false
	elif mode == GameMode.FFA:
		team_count = 0
		friendly_fire = false
	elif mode == GameMode.TEAMS:
		if team_count != 2 and team_count != 4:
			team_count = 2
		if max_players < team_count:
			max_players = team_count
	elif mode == GameMode.TRAINING:
		max_players = 1
		team_count = 0
		respawn_enabled = true

func get_mode_name() -> String:
	match mode:
		GameMode.FFA: return "Todos contra todos"
		GameMode.TEAMS: return "Equipes (%d)" % team_count
		GameMode.LAST_STANDING: return "Último sobrevivente"
		GameMode.DUEL: return "Duelo (Md%d)" % duel_best_of
		GameMode.TRAINING: return "Treinamento"
	return "Equipes"

func get_victory_condition_text() -> String:
	match mode:
		GameMode.FFA:
			if score_target > 0:
				return "Vence quem atingir %d pts ou liderar ao fim de %d min." % [score_target, int(duration_sec / 60)]
			return "Maior pontuação individual ao final de %d min." % int(duration_sec / 60)
		GameMode.TEAMS:
			if score_target > 0:
				return "Primeira equipe a alcançar %d pts ou maior placar em %d min." % [score_target, int(duration_sec / 60)]
			return "Maior pontuação coletiva ao final de %d min." % int(duration_sec / 60)
		GameMode.LAST_STANDING:
			return "Uma vida por jogador. Vence o último participante ativo."
		GameMode.DUEL:
			var need := int(duel_best_of / 2) + 1
			return "Duelo 1×1: primeiro a vencer %d de %d rodadas." % [need, duel_best_of]
		GameMode.TRAINING:
			return "Pratique mira, troca de célula e esquiva contra drones holográficos."
	return ""
