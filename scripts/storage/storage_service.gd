extends Node

signal profile_changed(profile: Dictionary)
signal settings_changed(settings: Dictionary)
signal history_changed(history: Array)
signal hud_layout_changed(layout: Dictionary)
signal storage_recovered(file_key: String, reason: String)

const SCHEMA_VERSION: int = 1
const PATH_PROFILE := "user://nexus_profile.json"
const PATH_SETTINGS := "user://nexus_settings.json"
const PATH_HISTORY := "user://nexus_history.json"
const PATH_HUD := "user://nexus_hud_layout.json"

var profile: Dictionary = {}
var settings: Dictionary = {}
var history: Array = []
var hud_layout: Dictionary = {}
var storage_dir_override: String = "" # Used by automated tests for isolated temp storage

func _ready() -> void:
	load_all()

func _resolve_path(base_path: String) -> String:
	if storage_dir_override.is_empty():
		return base_path
	var fname := base_path.get_file()
	return storage_dir_override.path_join(fname)

func load_all() -> void:
	profile = _load_json_safe("profile", PATH_PROFILE, _default_profile())
	_sanitize_profile()
	settings = _load_json_safe("settings", PATH_SETTINGS, _default_settings())
	_sanitize_settings()
	var hist_wrapper := _load_json_safe("history", PATH_HISTORY, {"schema_version": SCHEMA_VERSION, "matches": []})
	history = hist_wrapper.get("matches", []) if hist_wrapper.get("matches", []) is Array else []
	hud_layout = _load_json_safe("hud_layout", PATH_HUD, _default_hud_layout())
	_sanitize_hud_layout()

func _generate_random_player_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var chars := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var out := "NX-"
	for i in range(8):
		out += chars[rng.randi_range(0, chars.length() - 1)]
	return out

func _default_profile() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"initialized": false,
		"player_id": _generate_random_player_id(),
		"nickname": "OPERADOR",
		"avatar_id": "avatar_01",
		"accent_color": "#00E5EF",
		"primary_blaster": "pulse",
		"secondary_blaster": "orbit",
		"favorite_blaster": "pulse",
		"blaster_finishes": {
			"pulse": "tactical_white",
			"volt": "tactical_white",
			"nova": "tactical_white",
			"orbit": "tactical_white",
			"titan": "tactical_white",
			"spectra": "tactical_white",
		},
		"preferred_tag_id": -1,
		"stats": {
			"matches_played": 0,
			"wins": 0,
			"losses": 0,
			"draws": 0,
			"total_points": 0,
			"total_eliminations": 0,
			"total_assists": 0,
			"total_deaths": 0,
			"total_hits": 0,
			"total_shots": 0,
			"total_play_time_sec": 0,
			"blaster_usage": {},
		},
		"training_stats": {
			"sessions": 0,
			"best_score": 0,
			"drones_cleared": 0,
			"total_hits": 0,
			"total_shots": 0,
		},
	}

func _default_settings() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"master_volume": 0.9,
		"music_volume": 0.55,
		"sfx_volume": 0.9,
		"voice_volume": 0.85,
		"voice_enabled": true,
		"vibration_enabled": true,
		"graphics_profile": "high",
		"resolution_scale": 1.0,
		"fps_limit": 60,
		"brightness": 1.0,
		"hud_opacity": 0.92,
		"crosshair_color": "#00E5EF",
		"crosshair_size": 1.0,
		"crosshair_style": 0,
		"button_scale": 1.0,
		"left_handed": false,
		"auto_reload": true,
		"reduced_motion": false,
		"colorblind_mode": "none", # none, deuteranopia, protanopia, tritanopia
		"battery_saver": false,
		"critical_hp_sound": true,
		"safety_accepted": false,
		"last_manual_ip": "192.168.1.100",
		"last_manual_port": 45900,
	}

func _default_hud_layout() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"left_handed": false,
		"global_opacity": 0.92,
		"controls": {
			"fire_btn": {"offset": [0.0, 0.0], "scale": 1.0, "opacity": 0.95},
			"reload_btn": {"offset": [0.0, 0.0], "scale": 1.0, "opacity": 0.95},
			"swap_btn": {"offset": [0.0, 0.0], "scale": 1.0, "opacity": 0.92},
			"health_panel": {"offset": [0.0, 0.0], "scale": 1.0, "opacity": 0.92},
			"ammo_panel": {"offset": [0.0, 0.0], "scale": 1.0, "opacity": 0.92},
		},
	}

func _sanitize_profile() -> void:
	var def := _default_profile()
	for k in def.keys():
		if not profile.has(k):
			profile[k] = def[k]
	if str(profile["player_id"]).is_empty():
		profile["player_id"] = _generate_random_player_id()
	var nick := str(profile["nickname"]).strip_edges().left(16)
	profile["nickname"] = nick if not nick.is_empty() else "OPERADOR"
	if str(profile["primary_blaster"]) == str(profile["secondary_blaster"]):
		profile["secondary_blaster"] = "orbit" if str(profile["primary_blaster"]) != "orbit" else "pulse"
	if not (profile["stats"] is Dictionary):
		profile["stats"] = def["stats"]
	else:
		for sk in def["stats"].keys():
			if not profile["stats"].has(sk):
				profile["stats"][sk] = def["stats"][sk]
	if not (profile["training_stats"] is Dictionary):
		profile["training_stats"] = def["training_stats"]
	if not (profile["blaster_finishes"] is Dictionary):
		profile["blaster_finishes"] = def["blaster_finishes"]

func _sanitize_settings() -> void:
	var def := _default_settings()
	for k in def.keys():
		if not settings.has(k):
			settings[k] = def[k]
	settings["master_volume"] = clampf(float(settings["master_volume"]), 0.0, 1.0)
	settings["music_volume"] = clampf(float(settings["music_volume"]), 0.0, 1.0)
	settings["sfx_volume"] = clampf(float(settings["sfx_volume"]), 0.0, 1.0)
	settings["voice_volume"] = clampf(float(settings["voice_volume"]), 0.0, 1.0)
	settings["fps_limit"] = clampi(int(settings["fps_limit"]), 30, 120)
	settings["hud_opacity"] = clampf(float(settings["hud_opacity"]), 0.35, 1.0)
	settings["crosshair_size"] = clampf(float(settings["crosshair_size"]), 0.6, 1.8)
	settings["button_scale"] = clampf(float(settings["button_scale"]), 0.75, 1.4)

func _sanitize_hud_layout() -> void:
	var def := _default_hud_layout()
	for k in def.keys():
		if not hud_layout.has(k):
			hud_layout[k] = def[k]
	if not (hud_layout["controls"] is Dictionary):
		hud_layout["controls"] = def["controls"]
	else:
		for ck in def["controls"].keys():
			if not hud_layout["controls"].has(ck):
				hud_layout["controls"][ck] = def["controls"][ck]

func _load_json_safe(file_key: String, path: String, fallback: Dictionary) -> Dictionary:
	var full_path := _resolve_path(path)
	var bak_path := full_path + ".bak"
	var parsed: Variant = _try_parse_json_file(full_path)
	if parsed is Dictionary:
		return parsed
	if FileAccess.file_exists(full_path):
		# Main file exists but is corrupted -> try backup
		var bak_parsed: Variant = _try_parse_json_file(bak_path)
		if bak_parsed is Dictionary:
			storage_recovered.emit(file_key, "Arquivo principal inválido; restaurado a partir do backup.")
			_write_json_atomic(full_path, bak_parsed)
			return bak_parsed
		storage_recovered.emit(file_key, "Arquivo inválido; padrões locais restaurados com segurança.")
		_write_json_atomic(full_path, fallback)
	return fallback.duplicate(true)

func _try_parse_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var raw := f.get_as_text()
	f.close()
	if raw.strip_edges().is_empty():
		return null
	var json := JSON.new()
	if json.parse(raw) != OK:
		return null
	var data: Variant = json.get_data()
	if data is Dictionary:
		return data
	return null

func _write_json_atomic(path: String, data: Dictionary) -> bool:
	var dir_path := path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var tmp_path := path + ".tmp"
	var bak_path := path + ".bak"
	var text := JSON.stringify(data, "\t")
	var wf := FileAccess.open(tmp_path, FileAccess.WRITE)
	if wf == null:
		return false
	wf.store_string(text)
	wf.flush()
	wf.close()
	# Backup previous valid file before swap
	if FileAccess.file_exists(path):
		var prev_bytes := FileAccess.get_file_as_bytes(path)
		if prev_bytes.size() > 2:
			var bf := FileAccess.open(bak_path, FileAccess.WRITE)
			if bf != null:
				bf.store_buffer(prev_bytes)
				bf.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(path))
	if err != OK:
		# Fallback overwrite on platforms where rename does not replace
		var df := FileAccess.open(path, FileAccess.WRITE)
		if df == null:
			return false
		df.store_string(text)
		df.flush()
		df.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
	return true

func save_profile() -> bool:
	_sanitize_profile()
	profile["schema_version"] = SCHEMA_VERSION
	var ok := _write_json_atomic(_resolve_path(PATH_PROFILE), profile)
	if ok:
		profile_changed.emit(profile)
	return ok

func save_settings() -> bool:
	_sanitize_settings()
	settings["schema_version"] = SCHEMA_VERSION
	var ok := _write_json_atomic(_resolve_path(PATH_SETTINGS), settings)
	if ok:
		settings_changed.emit(settings)
	return ok

func save_hud_layout() -> bool:
	_sanitize_hud_layout()
	hud_layout["schema_version"] = SCHEMA_VERSION
	var ok := _write_json_atomic(_resolve_path(PATH_HUD), hud_layout)
	if ok:
		hud_layout_changed.emit(hud_layout)
	return ok

func reset_hud_layout() -> void:
	hud_layout = _default_hud_layout()
	hud_layout["left_handed"] = bool(settings.get("left_handed", false))
	save_hud_layout()

func record_match_result(record: Dictionary) -> bool:
	var match_id := str(record.get("match_id", ""))
	if match_id.is_empty():
		return false
	# Deduplicate strictly by match_id
	for existing in history:
		if existing is Dictionary and str(existing.get("match_id", "")) == match_id:
			return false
	history.push_front(record.duplicate(true))
	if history.size() > 100:
		history.resize(100)

	# Update multiplayer aggregate stats only (training stays separated!)
	var mode_int := int(record.get("mode", 1))
	if mode_int != MatchRulesResource.GameMode.TRAINING:
		var stats: Dictionary = profile["stats"]
		stats["matches_played"] = int(stats.get("matches_played", 0)) + 1
		var outcome := str(record.get("local_outcome", "draw"))
		if outcome == "victory":
			stats["wins"] = int(stats.get("wins", 0)) + 1
		elif outcome == "defeat":
			stats["losses"] = int(stats.get("losses", 0)) + 1
		else:
			stats["draws"] = int(stats.get("draws", 0)) + 1
		stats["total_points"] = int(stats.get("total_points", 0)) + int(record.get("local_points", 0))
		stats["total_eliminations"] = int(stats.get("total_eliminations", 0)) + int(record.get("local_eliminations", 0))
		stats["total_assists"] = int(stats.get("total_assists", 0)) + int(record.get("local_assists", 0))
		stats["total_deaths"] = int(stats.get("total_deaths", 0)) + int(record.get("local_deaths", 0))
		stats["total_hits"] = int(stats.get("total_hits", 0)) + int(record.get("local_hits", 0))
		stats["total_shots"] = int(stats.get("total_shots", 0)) + int(record.get("local_shots", 0))
		stats["total_play_time_sec"] = int(stats.get("total_play_time_sec", 0)) + int(record.get("duration_played_sec", 0))
		var used_blaster := str(record.get("local_blaster", profile.get("primary_blaster", "pulse")))
		var usage: Dictionary = stats.get("blaster_usage", {})
		usage[used_blaster] = int(usage.get(used_blaster, 0)) + 1
		stats["blaster_usage"] = usage
		# Recompute favorite blaster by usage
		var best_b := used_blaster
		var best_n := -1
		for bk in usage.keys():
			if int(usage[bk]) > best_n:
				best_n = int(usage[bk])
				best_b = str(bk)
		profile["favorite_blaster"] = best_b
		save_profile()

	var ok := _write_json_atomic(_resolve_path(PATH_HISTORY), {
		"schema_version": SCHEMA_VERSION,
		"matches": history,
	})
	if ok:
		history_changed.emit(history)
	return ok

func record_training_session(score: int, drones_cleared: int, hits: int, shots: int) -> void:
	var ts: Dictionary = profile["training_stats"]
	ts["sessions"] = int(ts.get("sessions", 0)) + 1
	ts["best_score"] = maxi(int(ts.get("best_score", 0)), score)
	ts["drones_cleared"] = int(ts.get("drones_cleared", 0)) + drones_cleared
	ts["total_hits"] = int(ts.get("total_hits", 0)) + hits
	ts["total_shots"] = int(ts.get("total_shots", 0)) + shots
	save_profile()

func get_local_accuracy_percent() -> float:
	var stats: Dictionary = profile.get("stats", {})
	var shots := int(stats.get("total_shots", 0))
	if shots <= 0:
		return 0.0
	return clampf((float(stats.get("total_hits", 0)) / float(shots)) * 100.0, 0.0, 100.0)

func erase_all_local_data() -> void:
	for p in [PATH_PROFILE, PATH_SETTINGS, PATH_HISTORY, PATH_HUD]:
		var full: String = _resolve_path(str(p))
		for suffix in ["", ".bak", ".tmp"]:
			var target: String = full + str(suffix)
			if FileAccess.file_exists(target):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	profile = _default_profile()
	settings = _default_settings()
	history = []
	hud_layout = _default_hud_layout()
	save_profile()
	save_settings()
	save_hud_layout()
	history_changed.emit(history)
