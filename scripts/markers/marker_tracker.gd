class_name MarkerTracker
extends RefCounted

const MAX_STALE_SEC: float = 0.35
const CORE_RATIO: float = 0.36
const OUTER_DISC_RATIO: float = 1.15
const SHIELD_RING_RATIO: float = 1.32

var session_id: String = ""
var local_tag_id: int = -1
var tag_to_peer: Dictionary = {}      # int tag_id -> int peer_id
var active_targets: Dictionary = {}   # int tag_id -> Dictionary
var last_rejection_reason: String = ""
var last_raw_count: int = 0

func reset_session(p_session_id: String, p_local_tag_id: int, p_bindings: Dictionary) -> void:
	session_id = p_session_id
	local_tag_id = p_local_tag_id
	tag_to_peer = p_bindings.duplicate()
	active_targets.clear()
	last_rejection_reason = ""

func invalidate_session() -> void:
	session_id = ""
	tag_to_peer.clear()
	active_targets.clear()
	last_rejection_reason = "Sessão encerrada."

func update_detections(detections: Array[Dictionary], now_sec: float, bonus_tag_id: int = -1) -> Dictionary:
	last_raw_count = detections.size()
	last_rejection_reason = ""

	# Count occurrences per tag_id in this frame to reject duplicates / ambiguity
	var counts: Dictionary = {}
	for d in detections:
		var tid := int(d.get("tag_id", -1))
		counts[tid] = int(counts.get(tid, 0)) + 1

	var valid_this_frame: Dictionary = {}
	var rejected: Array[Dictionary] = []

	for d in detections:
		var tid := int(d.get("tag_id", -1))
		var conf := float(d.get("confidence", 0.0))
		if tid < 0:
			rejected.append({"tag_id": tid, "reason": "invalid_id"})
			continue
		if tid == local_tag_id:
			rejected.append({"tag_id": tid, "reason": "own_tag"})
			last_rejection_reason = "Próprio cartão ignorado (#%02d)" % (tid + 1)
			continue
		if int(counts.get(tid, 0)) > 1:
			rejected.append({"tag_id": tid, "reason": "duplicate_in_frame"})
			last_rejection_reason = "Marcador duplicado/ambíguo (#%02d)" % (tid + 1)
			continue
		if conf < 0.55:
			rejected.append({"tag_id": tid, "reason": "low_confidence"})
			last_rejection_reason = "Leitura instável (#%02d)" % (tid + 1)
			continue
		if session_id.is_empty():
			rejected.append({"tag_id": tid, "reason": "session_expired"})
			last_rejection_reason = "Sessão expirada"
			continue
		if not tag_to_peer.has(tid):
			rejected.append({"tag_id": tid, "reason": "unknown_tag"})
			last_rejection_reason = "Cartão não vinculado (#%02d)" % (tid + 1)
			continue

		var peer_id := int(tag_to_peer[tid])
		var center: Vector2 = d["center_norm"]
		var radius: float = maxf(0.035, float(d["radius_norm"]))
		# Smooth slightly when continuing same track, never hallucinate after loss
		if active_targets.has(tid):
			var prev: Dictionary = active_targets[tid]
			center = (prev["center_norm"] as Vector2).lerp(center, 0.65)
			radius = lerpf(float(prev["radius_norm"]), radius, 0.55)

		var target_state := {
			"tag_id": tid,
			"peer_id": peer_id,
			"center_norm": center,
			"radius_norm": radius,
			"corners_norm": d.get("corners_norm", []),
			"confidence": conf,
			"last_seen_sec": now_sec,
			"has_bonus": (tid == bonus_tag_id),
		}
		valid_this_frame[tid] = target_state
		active_targets[tid] = target_state

	# Immediately drop lost / expired targets (never keep unreliable target active)
	var expired_keys: Array[int] = []
	for tid in active_targets.keys():
		if not valid_this_frame.has(tid):
			var age := now_sec - float(active_targets[tid].get("last_seen_sec", 0.0))
			if age > MAX_STALE_SEC:
				expired_keys.append(int(tid))
	for ek in expired_keys:
		active_targets.erase(ek)

	return {
		"active": active_targets.duplicate(true),
		"rejected": rejected,
	}

## Evaluates reticle aim (normalized screen point in 0..1) against active tracked discs.
## Returns { hit: bool, zone: "none"|"core"|"normal"|"shield"|"bonus", peer_id: int, tag_id: int, confidence: float }
func evaluate_reticle_hit(reticle_norm: Vector2, now_sec: float, peer_shields: Dictionary = {}) -> Dictionary:
	var best_hit := {"hit": false, "zone": "none", "peer_id": -1, "tag_id": -1, "confidence": 0.0}
	var best_dist := 999.0
	for tid in active_targets.keys():
		var t: Dictionary = active_targets[tid]
		if (now_sec - float(t.get("last_seen_sec", 0.0))) > MAX_STALE_SEC:
			continue
		var center: Vector2 = t["center_norm"]
		var r: float = float(t["radius_norm"])
		var d := reticle_norm.distance_to(center)
		var peer_id := int(t["peer_id"])
		var has_shield := int(peer_shields.get(peer_id, 0)) > 0

		# Temporary bonus orb sits at upper-right rim of holographic disc
		if bool(t.get("has_bonus", false)):
			var bonus_pos := center + Vector2(r * 0.85, -r * 0.85)
			if reticle_norm.distance_to(bonus_pos) <= r * 0.38 and d < best_dist:
				best_dist = d
				best_hit = {"hit": true, "zone": "bonus", "peer_id": peer_id, "tag_id": int(tid), "confidence": float(t["confidence"])}
				continue

		if d <= r * CORE_RATIO and d < best_dist:
			best_dist = d
			best_hit = {"hit": true, "zone": "shield" if has_shield else "core", "peer_id": peer_id, "tag_id": int(tid), "confidence": float(t["confidence"])}
		elif d <= r * OUTER_DISC_RATIO and d < best_dist:
			best_dist = d
			best_hit = {"hit": true, "zone": "shield" if has_shield else "normal", "peer_id": peer_id, "tag_id": int(tid), "confidence": float(t["confidence"])}
		elif has_shield and d <= r * SHIELD_RING_RATIO and d < best_dist:
			best_dist = d
			best_hit = {"hit": true, "zone": "shield", "peer_id": peer_id, "tag_id": int(tid), "confidence": float(t["confidence"])}
	return best_hit
