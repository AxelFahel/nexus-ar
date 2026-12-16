class_name WeaponController
extends Node3D

# Controls a 3D GLB blaster model in 1st-person match view, Training, Main Menu, or Arsenal turntable.
# Drives articulated HatchPivot, EnergyCellPivot (eject/dissolve/insert), MuzzlePoint flash & GPUParticles3D,
# recoil kick, equip presentation, weapon swap, and customizable PBR finishes.

var current_blaster: BlasterResource = null
var current_finish_id: String = "tactical_white"

var _model_instance: Node3D = null
var _weapon_root: Node3D = null
var _hatch_pivot: Node3D = null
var _cell_pivot: Node3D = null
var _muzzle_point: Node3D = null
var _cell_base_pos: Vector3 = Vector3.ZERO
var _hatch_base_rot: Vector3 = Vector3.ZERO
var _muzzle_light: OmniLight3D = null
var _muzzle_particles: GPUParticles3D = null
var _beam_mesh: MeshInstance3D = null
var _active_tween: Tween = null
var _idle_time: float = 0.0
var _reloading: bool = false
var _first_person_mode: bool = false
var _sensor_rot_offset: Vector3 = Vector3.ZERO
var _sensor_pos_offset: Vector3 = Vector3.ZERO

func _ready() -> void:
	_setup_fx_nodes()

func _setup_fx_nodes() -> void:
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 2.6
	add_child(_muzzle_light)

	# GPUParticles3D muzzle spark burst
	_muzzle_particles = GPUParticles3D.new()
	_muzzle_particles.emitting = false
	_muzzle_particles.one_shot = true
	_muzzle_particles.explosiveness = 0.92
	_muzzle_particles.amount = 18
	_muzzle_particles.lifetime = 0.18
	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0, 0, -1)
	pmat.spread = 28.0
	pmat.initial_velocity_min = 3.2
	pmat.initial_velocity_max = 6.5
	pmat.gravity = Vector3.ZERO
	pmat.scale_min = 0.012
	pmat.scale_max = 0.032
	_muzzle_particles.process_material = pmat
	var qm := QuadMesh.new()
	qm.size = Vector2(0.04, 0.04)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.albedo_color = Color(0.0, 0.92, 0.96, 1.0)
	sm.emission_enabled = true
	sm.emission = Color(0.0, 0.92, 0.96, 1.0)
	sm.emission_energy_multiplier = 4.0
	qm.material = sm
	_muzzle_particles.draw_pass_1 = qm
	add_child(_muzzle_particles)

	# Laser energy beam tracer mesh
	_beam_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.008
	cyl.bottom_radius = 0.012
	cyl.height = 3.2
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(0.0, 0.92, 0.96, 0.85)
	bmat.emission_enabled = true
	bmat.emission = Color(0.0, 0.92, 0.96, 1.0)
	bmat.emission_energy_multiplier = 6.0
	cyl.material = bmat
	_beam_mesh.mesh = cyl
	_beam_mesh.visible = false
	add_child(_beam_mesh)

func load_blaster(blaster_id: String, finish_id: String = "", first_person: bool = false) -> void:
	_first_person_mode = first_person
	_reloading = false
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	current_blaster = BlasterCatalog.get_blaster(blaster_id)
	if finish_id.is_empty() and StorageService:
		var fin_map: Dictionary = StorageService.profile.get("blaster_finishes", {})
		current_finish_id = str(fin_map.get(current_blaster.id, "tactical_white"))
	else:
		current_finish_id = finish_id if not finish_id.is_empty() else "tactical_white"

	if _model_instance != null:
		_model_instance.queue_free()
		_model_instance = null

	if ResourceLoader.exists(current_blaster.model_path):
		var packed := load(current_blaster.model_path) as PackedScene
		if packed != null:
			_model_instance = packed.instantiate() as Node3D
	if _model_instance == null:
		_model_instance = Node3D.new()

	add_child(_model_instance)
	_weapon_root = _find_node_by_name(_model_instance, "WeaponRoot")
	if _weapon_root == null:
		_weapon_root = _model_instance
	_hatch_pivot = _find_node_by_name(_model_instance, "HatchPivot")
	_cell_pivot = _find_node_by_name(_model_instance, "EnergyCellPivot")
	_muzzle_point = _find_node_by_name(_model_instance, "MuzzlePoint")

	if _cell_pivot != null:
		_cell_base_pos = _cell_pivot.position
	if _hatch_pivot != null:
		_hatch_base_rot = _hatch_pivot.rotation

	apply_finish(current_finish_id)
	_update_fx_colors(current_blaster.accent_color)
	_sync_muzzle_fx_pose()

func apply_finish(finish_id: String) -> void:
	current_finish_id = finish_id
	if current_blaster == null or _model_instance == null:
		return
	var fin_cfg: Dictionary = current_blaster.finishes[0]
	for f in current_blaster.finishes:
		if str(f.get("id", "")) == finish_id:
			fin_cfg = f
			break
	var c_primary := Color.html(str(fin_cfg.get("primary", "#D6E0EB")))
	var c_secondary := Color.html(str(fin_cfg.get("secondary", "#121A22")))
	var c_accent := Color.html(str(fin_cfg.get("accent", "#FF650D")))
	_apply_finish_recursive(_model_instance, c_primary, c_secondary, c_accent, current_blaster.accent_color)

func _apply_finish_recursive(node: Node, c_prim: Color, c_sec: Color, c_acc: Color, c_core: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for surf in range(mi.mesh.get_surface_count()):
				var src_mat := mi.get_active_material(surf)
				if src_mat == null:
					continue
				var mat_name := src_mat.resource_name
				var dup := src_mat.duplicate() as StandardMaterial3D
				if dup == null:
					continue
				if "ArmorWhite" in mat_name:
					dup.albedo_color = c_prim
				elif "ChassisGunmetal" in mat_name:
					dup.albedo_color = c_sec
				elif "SafetyOrange" in mat_name:
					dup.albedo_color = c_acc
					dup.emission = c_acc
				elif "EnergyCore" in mat_name:
					dup.albedo_color = c_core
					dup.emission_enabled = true
					dup.emission = c_core
					dup.emission_energy_multiplier = 3.2
				mi.set_surface_override_material(surf, dup)
	for child in node.get_children():
		_apply_finish_recursive(child, c_prim, c_sec, c_acc, c_core)

func _update_fx_colors(col: Color) -> void:
	if _muzzle_light:
		_muzzle_light.light_color = col
	if _muzzle_particles and _muzzle_particles.draw_pass_1 is QuadMesh:
		var m := (_muzzle_particles.draw_pass_1 as QuadMesh).material as StandardMaterial3D
		if m:
			m.albedo_color = col
			m.emission = col
	if _beam_mesh and _beam_mesh.mesh is CylinderMesh:
		var bm := (_beam_mesh.mesh as CylinderMesh).material as StandardMaterial3D
		if bm:
			bm.albedo_color = Color(col.r, col.g, col.b, 0.85)
			bm.emission = col

func _sync_muzzle_fx_pose() -> void:
	var pos := Vector3(0, 0.02, -0.45)
	if _muzzle_point != null:
		pos = _weapon_root.position + _muzzle_point.position
	if _muzzle_light:
		_muzzle_light.position = pos
	if _muzzle_particles:
		_muzzle_particles.position = pos
	if _beam_mesh:
		_beam_mesh.position = pos + Vector3(0, 0, -1.65)
		_beam_mesh.rotation = Vector3(deg_to_rad(90.0), 0, 0)

func play_equip_animation() -> void:
	if _weapon_root == null:
		return
	var reduced := StorageService and bool(StorageService.settings.get("reduced_motion", false))
	if reduced:
		_weapon_root.position = Vector3.ZERO
		_weapon_root.rotation = Vector3.ZERO
		return
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_weapon_root.position = Vector3(0.0, -0.22, 0.08)
	_weapon_root.rotation = Vector3(deg_to_rad(-22.0), deg_to_rad(10.0), 0.0)
	_active_tween = create_tween().set_parallel(true)
	_active_tween.tween_property(_weapon_root, "position", Vector3.ZERO, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(_weapon_root, "rotation", Vector3.ZERO, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func play_fire_animation() -> void:
	if _weapon_root == null or current_blaster == null:
		return
	_sync_muzzle_fx_pose()
	var reduced := StorageService and bool(StorageService.settings.get("reduced_motion", false))
	var kick := current_blaster.recoil_kick * (0.25 if reduced else 1.0)
	# Muzzle light & laser pulse beam flash
	if _muzzle_light:
		_muzzle_light.light_energy = 5.5
	if _beam_mesh:
		_beam_mesh.visible = true
	if _muzzle_particles and not reduced:
		_muzzle_particles.restart()
		_muzzle_particles.emitting = true

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_weapon_root, "position", Vector3(0.0, kick * 0.25, kick), 0.045).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_weapon_root, "rotation:x", deg_to_rad(kick * 65.0), 0.045)
	if _muzzle_light:
		tw.tween_property(_muzzle_light, "light_energy", 0.0, 0.11)
	tw.chain().set_parallel(true)
	tw.tween_property(_weapon_root, "position", Vector3.ZERO, 0.11).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_weapon_root, "rotation:x", 0.0, 0.11)
	tw.tween_callback(func():
		if _beam_mesh:
			_beam_mesh.visible = false
	)

## Multi-stage sci-fi reload matching Board 2 Panel 2:
## 1) Tilt blaster & flip HatchPivot open
## 2) Power down & eject/dissolve glowing cylindrical EnergyCellPivot upward
## 3) Present & snap fresh cell into chamber, re-ignite core, close hatch & return to ready pose!
func play_reload_animation(duration_sec: float) -> void:
	if _weapon_root == null:
		return
	_reloading = true
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	var t1 := duration_sec * 0.22 # tilt & open hatch
	var t2 := duration_sec * 0.26 # eject & dissolve old cell
	var t3 := duration_sec * 0.28 # present & insert new cell
	var t4 := duration_sec * 0.24 # close hatch & return

	_active_tween = create_tween()
	# Stage 1: Tilt blaster slightly to inspect chamber & open top hatch
	_active_tween.set_parallel(true)
	_active_tween.tween_property(_weapon_root, "rotation", Vector3(deg_to_rad(10.0), deg_to_rad(14.0), deg_to_rad(18.0)), t1).set_trans(Tween.TRANS_CUBIC)
	_active_tween.tween_property(_weapon_root, "position", Vector3(-0.04, -0.02, 0.05), t1)
	if _hatch_pivot != null:
		_active_tween.tween_property(_hatch_pivot, "rotation:x", _hatch_base_rot.x + deg_to_rad(68.0), t1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Stage 2: Eject spent energy cell upward & dissolve scale
	if _cell_pivot != null:
		_active_tween.chain().set_parallel(true)
		_active_tween.tween_property(_cell_pivot, "position", _cell_base_pos + Vector3(0.0, 0.16, 0.02), t2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_cell_pivot, "scale", Vector3(0.01, 0.01, 0.01), t2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		_active_tween.chain().tween_callback(func():
			if AudioService: AudioService.play_sfx("reload_insert")
			_cell_pivot.position = _cell_base_pos + Vector3(0.04, 0.20, 0.0)
			_cell_pivot.scale = Vector3.ONE
		)
		# Stage 3: Present fresh glowing cell and slot it cleanly into chamber
		_active_tween.chain().tween_property(_cell_pivot, "position", _cell_base_pos, t3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Stage 4: Snap hatch shut and return to combat stance
	_active_tween.chain().set_parallel(true)
	if _hatch_pivot != null:
		_active_tween.tween_property(_hatch_pivot, "rotation", _hatch_base_rot, t4).set_trans(Tween.TRANS_CUBIC)
	_active_tween.tween_property(_weapon_root, "rotation", Vector3.ZERO, t4).set_trans(Tween.TRANS_CUBIC)
	_active_tween.tween_property(_weapon_root, "position", Vector3.ZERO, t4).set_trans(Tween.TRANS_CUBIC)
	_active_tween.chain().tween_callback(func():
		_reloading = false
	)

func cancel_reload_visual() -> void:
	_reloading = false
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	if _weapon_root != null:
		_weapon_root.position = Vector3.ZERO
		_weapon_root.rotation = Vector3.ZERO
	if _hatch_pivot != null:
		_hatch_pivot.rotation = _hatch_base_rot
	if _cell_pivot != null:
		_cell_pivot.position = _cell_base_pos
		_cell_pivot.scale = Vector3.ONE

## Applies smooth physical weapon inertia & horizon tilt driven by real phone gyro/rotation sensors!
func apply_sensor_motion(gyro_rate: Vector3, roll_rad: float, delta: float) -> void:
	if not _first_person_mode or _reloading:
		return
	var reduced := StorageService and bool(StorageService.settings.get("reduced_motion", false))
	var scale_m := 0.35 if reduced else 1.0
	# Responsive weapon lag/lead proportional to phone angular velocity + subtle roll horizon response
	var target_rot := Vector3(
		clampf(-gyro_rate.x * 0.10, -0.22, 0.22) * scale_m,
		clampf(-gyro_rate.y * 0.12, -0.28, 0.28) * scale_m,
		clampf(roll_rad * 0.22 - gyro_rate.y * 0.05, -0.24, 0.24) * scale_m
	)
	var target_pos := Vector3(
		clampf(-gyro_rate.y * 0.018, -0.045, 0.045) * scale_m,
		clampf(gyro_rate.x * 0.014, -0.035, 0.035) * scale_m,
		0.0
	)
	var k := minf(1.0, delta * 11.0)
	_sensor_rot_offset = _sensor_rot_offset.lerp(target_rot, k)
	_sensor_pos_offset = _sensor_pos_offset.lerp(target_pos, k)

func _process(delta: float) -> void:
	if not _first_person_mode or _weapon_root == null or _reloading:
		return
	var reduced := StorageService and bool(StorageService.settings.get("reduced_motion", false))
	var sway_y := 0.0
	var sway_x := 0.0
	if not reduced:
		_idle_time += delta
		sway_y = sin(_idle_time * 2.1) * 0.004
		sway_x = cos(_idle_time * 1.3) * 0.003
	position = Vector3(sway_x, sway_y, 0.0) + _sensor_pos_offset
	rotation = _sensor_rot_offset

func _find_node_by_name(root_n: Node, target_name: String) -> Node3D:
	if root_n.name == target_name and root_n is Node3D:
		return root_n as Node3D
	for child in root_n.get_children():
		var found := _find_node_by_name(child, target_name)
		if found != null:
			return found
	return null
