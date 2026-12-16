class_name BlasterResource
extends Resource

enum FireMode {
	SINGLE = 0,
	CONTINUOUS = 1,
}

@export var id: String = "pulse"
@export var display_name: String = "PULSE"
@export var category_label: String = "BLASTER TÁTICO DE ENERGIA"
@export var profile_label: String = "Equilibrado"
@export var description: String = "Blaster balanceado com cadência estável e excelente controle."
@export var magazine_capacity: int = 24
@export var virtual_damage: int = 25
@export var reload_time_sec: float = 1.4
@export var fire_interval_sec: float = 0.16
@export var fire_mode: FireMode = FireMode.CONTINUOUS
@export var accent_color: Color = Color(0.0, 0.898, 0.937, 1.0)
@export var model_path: String = "res://assets/models/blaster_pulse.glb"
@export var thumbnail_path: String = "res://assets/textures/thumb_pulse.png"
@export var fire_sfx_key: String = "fire_pulse"
@export var stat_damage_ui: int = 75
@export var stat_precision_ui: int = 85
@export var stat_firerate_ui: int = 75
@export var stat_range_ui: int = 75
@export var recoil_kick: float = 0.045
@export var reticle_spread_px: float = 14.0
@export var finishes: Array[Dictionary] = [
	{"id": "tactical_white", "name": "Padrão Tático", "primary": "#D6E0EB", "secondary": "#121A22", "accent": "#FF650D"},
	{"id": "stealth_carbon", "name": "Furtivo Carbono", "primary": "#1E2832", "secondary": "#0B1117", "accent": "#00E5EF"},
	{"id": "orla_solar", "name": "Edição Orla Solar", "primary": "#F2E9DF", "secondary": "#172E3D", "accent": "#FF8C1A"},
]
