extends Node

signal voice_caption_requested(text: String)

const SFX_PATHS: Dictionary = {
	"splash_intro": "res://assets/audio/sfx/splash_intro.wav",
	"ui_hover": "res://assets/audio/sfx/ui_hover.wav",
	"ui_click": "res://assets/audio/sfx/ui_click.wav",
	"ui_confirm": "res://assets/audio/sfx/ui_confirm.wav",
	"ui_back": "res://assets/audio/sfx/ui_back.wav",
	"ui_error": "res://assets/audio/sfx/ui_error.wav",
	"lobby_join": "res://assets/audio/sfx/lobby_join.wav",
	"lobby_leave": "res://assets/audio/sfx/lobby_leave.wav",
	"lobby_ready": "res://assets/audio/sfx/lobby_ready.wav",
	"countdown_tick": "res://assets/audio/sfx/countdown_tick.wav",
	"countdown_go": "res://assets/audio/sfx/countdown_go.wav",
	"fire_pulse": "res://assets/audio/sfx/fire_pulse.wav",
	"fire_volt": "res://assets/audio/sfx/fire_volt.wav",
	"fire_nova": "res://assets/audio/sfx/fire_nova.wav",
	"fire_orbit": "res://assets/audio/sfx/fire_orbit.wav",
	"fire_titan": "res://assets/audio/sfx/fire_titan.wav",
	"fire_spectra": "res://assets/audio/sfx/fire_spectra.wav",
	"dry_fire": "res://assets/audio/sfx/dry_fire.wav",
	"reload_eject": "res://assets/audio/sfx/reload_eject.wav",
	"reload_insert": "res://assets/audio/sfx/reload_insert.wav",
	"reload_complete": "res://assets/audio/sfx/reload_complete.wav",
	"weapon_swap": "res://assets/audio/sfx/weapon_swap.wav",
	"hit_normal": "res://assets/audio/sfx/hit_normal.wav",
	"hit_core": "res://assets/audio/sfx/hit_core.wav",
	"hit_shield": "res://assets/audio/sfx/hit_shield.wav",
	"hit_invalid": "res://assets/audio/sfx/hit_invalid.wav",
	"damage_taken": "res://assets/audio/sfx/damage_taken.wav",
	"hp_critical": "res://assets/audio/sfx/hp_critical.wav",
	"eliminated": "res://assets/audio/sfx/eliminated.wav",
	"respawn": "res://assets/audio/sfx/respawn.wav",
	"victory_fanfare": "res://assets/audio/sfx/victory_fanfare.wav",
	"defeat_sting": "res://assets/audio/sfx/defeat_sting.wav",
	"draw_sting": "res://assets/audio/sfx/draw_sting.wav",
	"bodycam_fire": "res://assets/audio/sfx/bodycam_fire.wav",
	"bodycam_reload_eject": "res://assets/audio/sfx/bodycam_reload_eject.wav",
	"bodycam_reload_lock": "res://assets/audio/sfx/bodycam_reload_lock.wav",
	"bodycam_damage": "res://assets/audio/sfx/bodycam_damage.wav",
	"bodycam_radio_beep": "res://assets/audio/sfx/bodycam_radio_beep.wav",
	"bodycam_step": "res://assets/audio/sfx/bodycam_step.wav",
}

const VOICE_MAP: Dictionary = {
	"match_start": {"path": "res://assets/audio/voice/voice_match_start.wav", "caption": "Partida iniciada"},
	"reloading": {"path": "res://assets/audio/voice/voice_reloading.wav", "caption": "Recarregando"},
	"low_hp": {"path": "res://assets/audio/voice/voice_low_hp.wav", "caption": "Vida crítica"},
	"eliminated": {"path": "res://assets/audio/voice/voice_eliminated.wav", "caption": "Jogador eliminado"},
	"last_30s": {"path": "res://assets/audio/voice/voice_30s.wav", "caption": "Últimos trinta segundos"},
	"blue_wins": {"path": "res://assets/audio/voice/voice_blue_wins.wav", "caption": "Vitória da equipe azul"},
	"orange_wins": {"path": "res://assets/audio/voice/voice_orange_wins.wav", "caption": "Vitória da equipe laranja"},
	"green_wins": {"path": "res://assets/audio/voice/voice_green_wins.wav", "caption": "Vitória da equipe verde"},
	"purple_wins": {"path": "res://assets/audio/voice/voice_purple_wins.wav", "caption": "Vitória da equipe violeta"},
	"match_end": {"path": "res://assets/audio/voice/voice_match_end.wav", "caption": "Fim de partida"},
}

const MUSIC_MENU_PATH := "res://assets/audio/music/music_menu_ambient.wav"

var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var _music_player: AudioStreamPlayer
var _voice_player: AudioStreamPlayer
var _stream_cache: Dictionary = {}
var _sfx_lowpass: AudioEffectLowPassFilter = null
var _sfx_lowpass_idx: int = -1

func _ready() -> void:
	for i in range(12):
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_sfx_pool.append(p)
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = &"Music"
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = &"Voice"
	add_child(_voice_player)

	# Dynamic low-pass filter on SFX bus for immersive muffled damage / low-HP audio in Bodycam mode
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	if sfx_bus >= 0:
		_sfx_lowpass = AudioEffectLowPassFilter.new()
		_sfx_lowpass.cutoff_hz = 20500.0
		_sfx_lowpass.resonance = 0.5
		AudioServer.add_bus_effect(sfx_bus, _sfx_lowpass)
		_sfx_lowpass_idx = AudioServer.get_bus_effect_count(sfx_bus) - 1
		AudioServer.set_bus_effect_enabled(sfx_bus, _sfx_lowpass_idx, false)

	if StorageService:
		StorageService.settings_changed.connect(apply_volume_settings)
		apply_volume_settings(StorageService.settings)

## Applies cinematic muffled low-pass sweep (0.0 = crystal clear, 1.0 = heavy shellshock muffle ~650 Hz)
func set_combat_muffle(amount: float) -> void:
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	if sfx_bus < 0 or _sfx_lowpass == null or _sfx_lowpass_idx < 0:
		return
	var a := clampf(amount, 0.0, 1.0)
	if a <= 0.02:
		AudioServer.set_bus_effect_enabled(sfx_bus, _sfx_lowpass_idx, false)
	else:
		AudioServer.set_bus_effect_enabled(sfx_bus, _sfx_lowpass_idx, true)
		_sfx_lowpass.cutoff_hz = lerpf(16000.0, 620.0, pow(a, 0.7))

func apply_volume_settings(s: Dictionary) -> void:
	_set_bus_linear(&"Master", float(s.get("master_volume", 0.9)))
	_set_bus_linear(&"Music", float(s.get("music_volume", 0.55)))
	_set_bus_linear(&"SFX", float(s.get("sfx_volume", 0.9)))
	_set_bus_linear(&"Voice", float(s.get("voice_volume", 0.85)) if bool(s.get("voice_enabled", true)) else 0.0)

func _set_bus_linear(bus_name: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, clamped <= 0.005)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.001)))

func _get_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	if ResourceLoader.exists(path):
		var st := load(path) as AudioStream
		if st != null:
			_stream_cache[path] = st
			return st
	return null

func play_sfx(key: String, pitch_scale: float = 1.0, volume_db: float = 0.0) -> void:
	if not SFX_PATHS.has(key):
		return
	var stream := _get_stream(SFX_PATHS[key])
	if stream == null:
		return
	var player := _sfx_pool[_pool_index]
	_pool_index = (_pool_index + 1) % _sfx_pool.size()
	player.stream = stream
	player.pitch_scale = pitch_scale
	player.volume_db = volume_db
	player.play()

func play_voice(key: String) -> void:
	if not VOICE_MAP.has(key):
		return
	var entry: Dictionary = VOICE_MAP[key]
	voice_caption_requested.emit(str(entry["caption"]))
	if StorageService and not bool(StorageService.settings.get("voice_enabled", true)):
		return
	var stream := _get_stream(str(entry["path"]))
	if stream == null:
		return
	_voice_player.stream = stream
	_voice_player.play()

func play_menu_music() -> void:
	var stream := _get_stream(MUSIC_MENU_PATH)
	if stream == null:
		return
	if _music_player.stream == stream and _music_player.playing:
		return
	_music_player.stream = stream
	_music_player.play()

func stop_menu_music() -> void:
	if _music_player.playing:
		_music_player.stop()

func _on_music_finished() -> void:
	if _music_player.stream != null:
		_music_player.play()

func vibrate_ms(duration_ms: int) -> void:
	if StorageService and not bool(StorageService.settings.get("vibration_enabled", true)):
		return
	if duration_ms <= 0:
		return
	Input.vibrate_handheld(duration_ms)
