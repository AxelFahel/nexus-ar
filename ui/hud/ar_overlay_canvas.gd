class_name ArOverlayCanvas
extends Control

# Draws live AR holographic target discs aligned identically to CameraService cover transform,
# customizable central crosshair reticle, animated hit-confirm X, floating hit popups,
# radial reload progress ring ("RECARREGANDO 0,8 s"), and radial weapon selector wheel.

var tracked_targets: Dictionary = {}   # tag_id -> target_state dict (from MarkerTracker)
var training_targets: Array = []       # Optional 2D projected virtual drones from Training mode
var peer_meta: Dictionary = {}         # peer_id -> { nickname, team, hp, max_hp, shield, protected }
var is_training: bool = false
var bodycam_minimal_mode: bool = false

var reticle_spread: float = 0.0
var hit_marker_timer: float = 0.0
var hit_marker_color: Color = NexusTheme.C_WHITE
var hit_marker_is_elim: bool = false

var reload_active: bool = false
var reload_progress: float = 0.0 # 0..1
var reload_remaining_sec: float = 0.0

var radial_open: bool = false
var radial_center: Vector2 = Vector2.ZERO
var radial_hover_slot: int = -1
var radial_slots: Array[Dictionary] = [] # [{slot, name, ammo_text, accent}]

var popups: Array[Dictionary] = [] # [{text, color, pos, age, duration, big}]
var ar_scan_status: String = ""
var ar_locked_count: int = 0
var _anim_t: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func trigger_reticle_pulse(amount: float = 12.0) -> void:
	reticle_spread = maxf(reticle_spread, amount)

func trigger_hit_marker(zone: String, elim: bool = false) -> void:
	hit_marker_timer = 0.32 if elim else 0.22
	hit_marker_is_elim = elim
	match zone:
		"core": hit_marker_color = NexusTheme.C_ORANGE_BRIGHT
		"shield": hit_marker_color = NexusTheme.C_CYAN
		"bonus": hit_marker_color = NexusTheme.C_YELLOW
		"invalid", "protected", "friendly_blocked": hit_marker_color = NexusTheme.C_GRAY
		_: hit_marker_color = NexusTheme.C_RED if elim else NexusTheme.C_TURQUOISE

func add_popup(text: String, color: Color, offset_y: float = -48.0, big: bool = false) -> void:
	popups.append({
		"text": text,
		"color": color,
		"offset": Vector2(0.0, offset_y),
		"age": 0.0,
		"duration": 0.95 if big else 0.75,
		"big": big,
	})

func _process(delta: float) -> void:
	_anim_t += delta
	reticle_spread = maxf(0.0, reticle_spread - delta * 65.0)
	if hit_marker_timer > 0.0:
		hit_marker_timer = maxf(0.0, hit_marker_timer - delta)
	for i in range(popups.size() - 1, -1, -1):
		popups[i]["age"] = float(popups[i]["age"]) + delta
		if float(popups[i]["age"]) >= float(popups[i]["duration"]):
			popups.remove_at(i)
	queue_redraw()

func _draw() -> void:
	var vp := size
	var center := vp * 0.5

	# 1. Draw tracked AR AprilTag target discs (mapped identically via CameraService cover transform!)
	ar_locked_count = 0
	if CameraService and not is_training:
		CameraService.compute_cover_transform(vp)
		for tid in tracked_targets.keys():
			var t: Dictionary = tracked_targets[tid]
			var scr_c := CameraService.map_frame_norm_to_screen(t["center_norm"])
			var rad := float(t["radius_norm"]) * minf(CameraService.display_rect.size.x, CameraService.display_rect.size.y)
			rad = clampf(rad, 34.0, 210.0)
			var pid := int(t.get("peer_id", -1))
			var meta: Dictionary = peer_meta.get(pid, {})
			# Draw live perspective quad lock brackets around physical AprilTag corners
			var corners: Array = t.get("corners_norm", [])
			if corners.size() == 4:
				var pts: Array[Vector2] = []
				for cn in corners:
					pts.append(CameraService.map_frame_norm_to_screen(cn))
				for ci in range(4):
					var p_a: Vector2 = pts[ci]
					var p_b: Vector2 = pts[(ci + 1) % 4]
					draw_line(p_a, p_a.lerp(p_b, 0.28), NexusTheme.C_TURQUOISE, 2.5, true)
					draw_line(p_b, p_b.lerp(p_a, 0.28), NexusTheme.C_TURQUOISE, 2.5, true)
			# Approximate range estimate from apparent card size (standard 14 cm printed card)
			var est_m := clampf(0.24 / maxf(0.03, float(t["radius_norm"])), 0.5, 12.0)
			var meta_with_dist := meta.duplicate()
			meta_with_dist["dist_label"] = ("%.1f m" % est_m).replace(".", ",")
			_draw_hologram_target(scr_c, rad, meta_with_dist, bool(t.get("has_bonus", false)))
			ar_locked_count += 1

	# 1b. Draw subtle AR scanning sweep brackets when searching for live opponents in camera
	if not is_training and ar_locked_count == 0 and not ar_scan_status.is_empty():
		var sweep_r := 86.0 + 10.0 * sin(_anim_t * 3.0)
		var sc_col := Color(0.0, 0.898, 0.937, 0.42)
		draw_arc(center, sweep_r, _anim_t * 1.8, _anim_t * 1.8 + 1.1, 20, sc_col, 2.0, true)
		draw_arc(center, sweep_r, _anim_t * 1.8 + PI, _anim_t * 1.8 + PI + 1.1, 20, sc_col, 2.0, true)
		var fs := NexusTheme.font_ui_bold()
		var sw := fs.get_string_size(ar_scan_status, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var pill := Rect2(center.x - sw * 0.5 - 14.0, 74.0, sw + 28.0, 28.0)
		draw_rect(pill, Color(0.02, 0.08, 0.13, 0.78), true)
		draw_rect(pill, Color(0.0, 0.898, 0.937, 0.55), false, 1.2)
		draw_string(fs, Vector2(center.x - sw * 0.5, 93.0), ar_scan_status, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, NexusTheme.C_TURQUOISE)

	# 2. Draw training virtual targets if present
	if is_training:
		for dt in training_targets:
			var scr_c: Vector2 = dt.get("screen_pos", center)
			var rad: float = float(dt.get("screen_radius", 64.0))
			_draw_hologram_target(scr_c, rad, dt, bool(dt.get("has_bonus", false)))

	# 3. Draw customizable central crosshair reticle
	_draw_crosshair(center)

	# 4. Draw animated hit-confirmation X marker
	if hit_marker_timer > 0.0:
		var a := clampf(hit_marker_timer / 0.25, 0.0, 1.0)
		var col := Color(hit_marker_color.r, hit_marker_color.g, hit_marker_color.b, a)
		var inner := 10.0
		var outer := 28.0 if hit_marker_is_elim else 22.0
		var w := 4.0 if hit_marker_is_elim else 3.0
		for dir in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var dn: Vector2 = dir.normalized()
			draw_line(center + dn * inner, center + dn * outer, col, w, true)

	# 5. Draw floating Reload ring ("RECARREGANDO 0,8 s") matching Board 2 Panel 2!
	if reload_active:
		_draw_reload_indicator(Vector2(vp.x * 0.72, vp.y * 0.27))

	# 6. Draw floating popups (+10, +20 NÚCLEO, « −25 PV »)
	var f_num := NexusTheme.font_numbers()
	var f_title := NexusTheme.font_title()
	for p in popups:
		var age: float = float(p["age"])
		var dur: float = float(p["duration"])
		var prog := age / maxf(0.01, dur)
		var alpha := 1.0 - smoothstep(0.55, 1.0, prog)
		var pos := center + (p["offset"] as Vector2) + Vector2(0.0, -prog * 34.0)
		var col: Color = p["color"]
		var is_big := bool(p["big"])
		var fnt := f_title if is_big else f_num
		var fsize := 40 if is_big else 26
		var txt := str(p["text"])
		var tsize := fnt.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		var draw_pos := Vector2(pos.x - tsize.x * 0.5, pos.y)
		# Dark outline shadow for guaranteed contrast over bright or dark live camera!
		draw_string(fnt, draw_pos + Vector2(2, 2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0, 0, 0, alpha * 0.85))
		draw_string(fnt, draw_pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(col.r, col.g, col.b, alpha))

	# 7. Draw radial weapon selector wheel (long press on ammo indicator)
	if radial_open and radial_slots.size() >= 2:
		_draw_radial_selector()

func _draw_hologram_target(c: Vector2, r: float, meta: Dictionary, has_bonus: bool) -> void:
	if bodycam_minimal_mode:
		# Minimalist optical tactical lock brackets (no loud arcade neon rings!)
		var col := Color(0.92, 0.94, 0.96, 0.58)
		var b := r * 0.72
		var arm := clampf(r * 0.24, 10.0, 22.0)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var corner := c + Vector2(sx * b, sy * b)
				draw_line(corner, corner + Vector2(-sx * arm, 0.0), col, 1.6, true)
				draw_line(corner, corner + Vector2(0.0, -sy * arm), col, 1.6, true)
		var hp_b := int(meta.get("hp", 100))
		var mhp_b := maxi(1, int(meta.get("max_hp", 100)))
		var pct := clampf(float(hp_b) / float(mhp_b), 0.0, 1.0)
		draw_line(Vector2(c.x - b * 0.6, c.y - b - 8.0), Vector2(c.x + b * 0.6, c.y - b - 8.0), Color(0.0, 0.0, 0.0, 0.45), 3.0)
		draw_line(Vector2(c.x - b * 0.6, c.y - b - 8.0), Vector2(c.x - b * 0.6 + b * 1.2 * pct, c.y - b - 8.0), Color(0.92, 0.92, 0.92, 0.78), 2.0)
		return
	var team_idx := int(meta.get("team", 0))
	var tinfo := NexusTheme.get_team_info(team_idx)
	var outer_col: Color = tinfo["color"] if not is_training else NexusTheme.C_CYAN
	var core_col := Color(1.0, 0.22, 0.65, 0.92) # Iconic cyan-magenta target hologram from Board 2!
	var has_shield := int(meta.get("shield", 0)) > 0
	var is_protected := bool(meta.get("protected", false))

	# Soft translucent disc fill
	draw_circle(c, r * 0.96, Color(outer_col.r, outer_col.g, outer_col.b, 0.10))
	# Rotating segmented outer ring
	var seg_count := 4
	for i in range(seg_count):
		var a0 := _anim_t * 1.4 + float(i) * TAU / float(seg_count)
		draw_arc(c, r, a0, a0 + 1.15, 20, outer_col, 4.0, true)
	# Mid magenta holographic ring
	draw_arc(c, r * 0.68, 0.0, TAU, 36, core_col, 3.5, true)
	# Inner core bullseye disc (+20 pts)
	draw_circle(c, r * 0.34, Color(core_col.r, core_col.g, core_col.b, 0.28))
	draw_arc(c, r * 0.34, 0.0, TAU, 24, Color(1.0, 0.65, 0.85, 0.95), 2.5, true)
	# Cardinal alignment ticks
	for ang in [0.0, PI * 0.5, PI, PI * 1.5]:
		var v := Vector2(cos(ang), sin(ang))
		draw_line(c + v * (r * 0.78), c + v * (r * 1.12), outer_col, 2.5, true)

	# Outer shield barrier ring when target has active shield
	if has_shield:
		draw_arc(c, r * 1.24, 0.0, TAU, 40, Color(0.2, 0.92, 1.0, 0.85), 4.5, true)
	if is_protected:
		draw_arc(c, r * 1.32, _anim_t * 3.0, _anim_t * 3.0 + PI * 1.4, 32, NexusTheme.C_TURQUOISE, 3.0, true)

	# Temporary bonus orb at upper-right rim
	if has_bonus:
		var bp := c + Vector2(r * 0.85, -r * 0.85)
		var pulse := 1.0 + 0.14 * sin(_anim_t * 8.0)
		draw_circle(bp, r * 0.24 * pulse, Color(1.0, 0.82, 0.18, 0.32))
		draw_arc(bp, r * 0.24 * pulse, 0.0, TAU, 20, NexusTheme.C_YELLOW, 3.0, true)
		var fb := NexusTheme.font_numbers()
		draw_string(fb, bp + Vector2(-12, 6), "+35", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, NexusTheme.C_YELLOW)

	# Name & mini HP bar above disc (high contrast pill)
	var nick := str(meta.get("nickname", "ALVO"))
	var dist_lbl := str(meta.get("dist_label", ""))
	var hp := int(meta.get("hp", 100))
	var max_hp := maxi(1, int(meta.get("max_hp", 100)))
	var f_ui := NexusTheme.font_ui_bold()
	var label_txt := ("%s %s" % [tinfo["symbol"], nick] + (" • " + dist_lbl if not dist_lbl.is_empty() else "")) if not is_training else nick
	var tw := f_ui.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var pill_rect := Rect2(c.x - maxf(54.0, tw * 0.5 + 10.0), c.y - r - 38.0, maxf(108.0, tw + 20.0), 28.0)
	draw_rect(pill_rect, Color(0.025, 0.075, 0.125, 0.82), true)
	draw_rect(pill_rect, outer_col, false, 1.5)
	draw_string(f_ui, Vector2(c.x - tw * 0.5, pill_rect.position.y + 17.0), label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, NexusTheme.C_WHITE)
	var bar_w := pill_rect.size.x - 10.0
	var bar_pos := Vector2(pill_rect.position.x + 5.0, pill_rect.position.y + 21.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, 4.0)), Color(0.1, 0.2, 0.28, 0.9), true)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * clampf(float(hp) / float(max_hp), 0.0, 1.0), 4.0)), NexusTheme.get_hp_color(hp, max_hp), true)

func _draw_crosshair(c: Vector2) -> void:
	if bodycam_minimal_mode:
		# Subtle bodycam optical center reference dot (non-intrusive, natural realism)
		var spread_a := clampf(0.45 + reticle_spread * 0.02, 0.35, 0.85)
		draw_circle(c, 3.2, Color(0.0, 0.0, 0.0, 0.48))
		draw_circle(c, 1.8, Color(0.96, 0.96, 0.96, spread_a))
		return
	var col := Color.html(str(StorageService.settings.get("crosshair_color", "#00E5EF"))) if StorageService else NexusTheme.C_CYAN
	var scale_f := float(StorageService.settings.get("crosshair_size", 1.0)) if StorageService else 1.0
	var style := int(StorageService.settings.get("crosshair_style", 0)) if StorageService else 0
	var gap := (8.0 + reticle_spread) * scale_f
	var arm := 14.0 * scale_f
	var shadow := Color(0.0, 0.0, 0.0, 0.72)

	# Dark shadow strokes first for guaranteed readability on bright daylight OR dark indoor camera
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + dir * gap, c + dir * (gap + arm), shadow, 4.5, true)
		draw_line(c + dir * gap, c + dir * (gap + arm), col, 2.5, true)
	if style == 1:
		draw_arc(c, gap + arm * 0.85, 0.0, TAU, 32, shadow, 3.5, true)
		draw_arc(c, gap + arm * 0.85, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.8), 1.8, true)
	elif style == 2:
		# Precision dot + bracket arcs
		draw_arc(c, gap + arm, -0.5, 0.5, 12, col, 2.4, true)
		draw_arc(c, gap + arm, PI - 0.5, PI + 0.5, 12, col, 2.4, true)
	draw_circle(c, 3.0 * scale_f, shadow)
	draw_circle(c, 2.0 * scale_f, NexusTheme.C_WHITE)

func _draw_reload_indicator(pos: Vector2) -> void:
	if bodycam_minimal_mode:
		var secs_b := ("%.1f s" % maxf(0.0, reload_remaining_sec)).replace(".", ",")
		var f_b := NexusTheme.font_numbers()
		var txt_b := "RECARREGANDO  %s" % secs_b
		var p_b := Vector2(size.x * 0.5 - 88.0, size.y - 62.0)
		draw_string(f_b, p_b + Vector2(1, 1), txt_b, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0, 0, 0, 0.75))
		draw_string(f_b, p_b, txt_b, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.92, 0.94, 0.96, 0.88))
		draw_line(Vector2(p_b.x, p_b.y + 8.0), Vector2(p_b.x + 176.0, p_b.y + 8.0), Color(1, 1, 1, 0.22), 2.0)
		draw_line(Vector2(p_b.x, p_b.y + 8.0), Vector2(p_b.x + 176.0 * clampf(reload_progress, 0.0, 1.0), p_b.y + 8.0), Color(0.96, 0.96, 0.96, 0.85), 2.5)
		return
	var rad := 36.0
	# Dark translucent circular backing
	draw_circle(pos, rad + 8.0, Color(0.025, 0.075, 0.125, 0.78))
	draw_arc(pos, rad, 0.0, TAU, 48, Color(0.0, 0.898, 0.937, 0.22), 8.0, true)
	var sweep := clampf(reload_progress, 0.02, 1.0) * TAU
	draw_arc(pos, rad, -PI * 0.5, -PI * 0.5 + sweep, 48, NexusTheme.C_TURQUOISE, 8.0, true)
	# Callout label "RECARREGANDO 0,8 s" matching Board 2 Panel 2!
	var f_t := NexusTheme.font_title()
	var f_n := NexusTheme.font_numbers()
	var tx := pos.x + rad + 22.0
	var ty := pos.y - 6.0
	var secs_txt := ("%.1f s" % maxf(0.0, reload_remaining_sec)).replace(".", ",")
	draw_string(f_t, Vector2(tx + 2, ty + 2), "RECARREGANDO", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0, 0, 0, 0.8))
	draw_string(f_t, Vector2(tx, ty), "RECARREGANDO", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, NexusTheme.C_WHITE)
	draw_string(f_n, Vector2(tx + 2, ty + 32), secs_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0, 0, 0, 0.8))
	draw_string(f_n, Vector2(tx, ty + 30), secs_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, NexusTheme.C_TURQUOISE)
	draw_line(Vector2(tx, ty + 38), Vector2(tx + 145, ty + 38), NexusTheme.C_CYAN, 2.0, true)

func _draw_radial_selector() -> void:
	var c := radial_center
	var r := 96.0
	draw_circle(c, r + 14.0, Color(0.025, 0.075, 0.125, 0.88))
	draw_arc(c, r + 14.0, 0.0, TAU, 48, NexusTheme.C_CYAN, 2.0, true)
	var f_t := NexusTheme.font_title()
	var f_n := NexusTheme.font_numbers()
	for i in range(radial_slots.size()):
		var slot_data: Dictionary = radial_slots[i]
		var hovered := (i == radial_hover_slot)
		var ang_start := -PI if i == 0 else 0.0
		var ang_end := 0.0 if i == 0 else PI
		var accent: Color = slot_data.get("accent", NexusTheme.C_CYAN)
		if hovered:
			draw_arc(c, r - 6.0, ang_start + 0.08, ang_end - 0.08, 28, accent, 16.0, true)
		var label_pos := c + Vector2(0, -34.0 if i == 0 else 44.0)
		var nm := str(slot_data.get("name", "BLASTER"))
		var am := str(slot_data.get("ammo_text", "24/24"))
		var nm_w := f_t.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var am_w := f_n.get_string_size(am, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(f_t, Vector2(label_pos.x - nm_w * 0.5, label_pos.y), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, accent if hovered else NexusTheme.C_WHITE)
		draw_string(f_n, Vector2(label_pos.x - am_w * 0.5, label_pos.y + 20.0), am, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, NexusTheme.C_GRAY)
	draw_string(NexusTheme.font_ui_bold(), Vector2(c.x - 42, c.y + 5), "SOLTE P/ TROCAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, NexusTheme.C_GRAY)
