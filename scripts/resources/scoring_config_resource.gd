class_name ScoringConfigResource
extends Resource

@export var hit_normal_points: int = 10
@export var hit_core_points: int = 20
@export var hit_shield_points: int = 10
@export var bonus_target_points: int = 35
@export var assist_points: int = 50
@export var elimination_points: int = 100
@export var victory_bonus_points: int = 250
@export var assist_window_sec: float = 10.0

func to_dict() -> Dictionary:
	return {
		"hit_normal_points": hit_normal_points,
		"hit_core_points": hit_core_points,
		"hit_shield_points": hit_shield_points,
		"bonus_target_points": bonus_target_points,
		"assist_points": assist_points,
		"elimination_points": elimination_points,
		"victory_bonus_points": victory_bonus_points,
		"assist_window_sec": assist_window_sec,
	}

static func from_dict(d: Dictionary) -> ScoringConfigResource:
	var s := ScoringConfigResource.new()
	s.hit_normal_points = int(d.get("hit_normal_points", 10))
	s.hit_core_points = int(d.get("hit_core_points", 20))
	s.hit_shield_points = int(d.get("hit_shield_points", 10))
	s.bonus_target_points = int(d.get("bonus_target_points", 35))
	s.assist_points = int(d.get("assist_points", 50))
	s.elimination_points = int(d.get("elimination_points", 100))
	s.victory_bonus_points = int(d.get("victory_bonus_points", 250))
	s.assist_window_sec = float(d.get("assist_window_sec", 10.0))
	return s
