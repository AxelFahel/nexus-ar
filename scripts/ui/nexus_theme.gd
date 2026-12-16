class_name NexusTheme
extends RefCounted

# Official NEXUS AR visual palette (Section 04)
const C_DEEP_BLUE := Color("#07131F")
const C_METAL_BLUE := Color("#102A3B")
const C_GLASS_DARK := Color(0.035, 0.095, 0.155, 0.86)
const C_GLASS_CARD := Color(0.055, 0.145, 0.215, 0.84)
const C_CYAN := Color("#00E5EF")
const C_TURQUOISE := Color("#00FFD0")
const C_ORANGE := Color("#FF650D")
const C_ORANGE_BRIGHT := Color("#FF8826")
const C_RED := Color("#FF3434")
const C_YELLOW := Color("#FFC42E")
const C_GREEN := Color("#00FF87")
const C_PURPLE := Color("#B25CFF")
const C_WHITE := Color("#F5F8FC")
const C_GRAY := Color("#89A0AF")

static var _font_title: Font = null
static var _font_ui: Font = null
static var _font_ui_bold: Font = null
static var _font_num: Font = null
static var _cached_theme: Theme = null

static func font_title() -> Font:
	if _font_title == null:
		var fv := FontVariation.new()
		var base := load("res://assets/fonts/Oxanium-Variable.ttf") as FontFile
		if base != null:
			fv.base_font = base
			var ts := TextServerManager.get_primary_interface()
			var wght_tag := ts.name_to_tag("wght") if ts != null else 2003265652
			fv.variation_opentype = {wght_tag: 800}
			fv.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.12, 1.0), Vector2.ZERO)
			_font_title = fv
		else:
			_font_title = load("res://assets/fonts/BarlowCondensed-Bold.ttf")
	return _font_title

static func font_ui() -> Font:
	if _font_ui == null:
		_font_ui = load("res://assets/fonts/Rajdhani-SemiBold.ttf")
	return _font_ui

static func font_ui_bold() -> Font:
	if _font_ui_bold == null:
		_font_ui_bold = load("res://assets/fonts/Rajdhani-Bold.ttf")
	return _font_ui_bold

static func font_numbers() -> Font:
	if _font_num == null:
		_font_num = load("res://assets/fonts/BarlowCondensed-Bold.ttf")
	return _font_num

## Returns team metadata (name, icon path, symbol, color adapted for colorblind mode)
static func get_team_info(team_idx: int) -> Dictionary:
	var cb := str(StorageService.settings.get("colorblind_mode", "none")) if StorageService else "none"
	var base := [
		{"name": "EQUIPE AZUL", "short": "AZUL", "symbol": "◆", "icon": "res://assets/icons/icon_team_blue.png", "color": C_CYAN},
		{"name": "EQUIPE LARANJA", "short": "LARANJA", "symbol": "⟫", "icon": "res://assets/icons/icon_team_orange.png", "color": C_ORANGE},
		{"name": "EQUIPE VERDE", "short": "VERDE", "symbol": "▲", "icon": "res://assets/icons/icon_team_green.png", "color": C_GREEN},
		{"name": "EQUIPE VIOLETA", "short": "VIOLETA", "symbol": "✦", "icon": "res://assets/icons/icon_team_purple.png", "color": C_PURPLE},
	]
	var info: Dictionary = base[clampi(team_idx, 0, 3)].duplicate()
	if cb == "deuteranopia" or cb == "protanopia":
		var pal := [Color("#00B4FF"), Color("#FFB000"), Color("#FFFFFF"), Color("#A66CFF")]
		info["color"] = pal[clampi(team_idx, 0, 3)]
	elif cb == "tritanopia":
		var pal := [Color("#00E5C8"), Color("#FF5566"), Color("#FFD94A"), Color("#D0E8FF")]
		info["color"] = pal[clampi(team_idx, 0, 3)]
	return info

static func get_hp_color(hp: int, max_hp: int) -> Color:
	var pct := float(hp) / maxf(1.0, float(max_hp))
	if pct > 0.60:
		return C_TURQUOISE
	elif pct > 0.30:
		return C_YELLOW
	return C_RED

static func build_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	var t := Theme.new()
	t.default_font = font_ui()
	t.default_font_size = 20

	# Label defaults
	t.set_color("font_color", "Label", C_WHITE)
	t.set_font("font", "Label", font_ui())

	# Default glass sci-fi Button
	t.set_stylebox("normal", "Button", make_panel_style(Color(0.05, 0.14, 0.21, 0.88), Color(0.0, 0.898, 0.937, 0.55), 2, 6))
	t.set_stylebox("hover", "Button", make_panel_style(Color(0.08, 0.22, 0.32, 0.95), C_CYAN, 2, 6))
	t.set_stylebox("pressed", "Button", make_panel_style(Color(0.0, 0.45, 0.52, 0.95), C_TURQUOISE, 2, 6))
	t.set_stylebox("disabled", "Button", make_panel_style(Color(0.05, 0.09, 0.13, 0.55), Color(0.4, 0.5, 0.58, 0.3), 1, 6))
	t.set_color("font_color", "Button", C_WHITE)
	t.set_color("font_hover_color", "Button", C_WHITE)
	t.set_color("font_pressed_color", "Button", C_DEEP_BLUE)
	t.set_color("font_disabled_color", "Button", C_GRAY)
	t.set_font("font", "Button", font_ui_bold())
	t.set_font_size("font_size", "Button", 20)

	# CheckButton (keep bright white text in all states for maximum readability)
	t.set_color("font_color", "CheckButton", C_WHITE)
	t.set_color("font_hover_color", "CheckButton", C_CYAN)
	t.set_color("font_pressed_color", "CheckButton", C_TURQUOISE)
	t.set_color("font_hover_pressed_color", "CheckButton", C_WHITE)
	t.set_font("font", "CheckButton", font_ui_bold())
	t.set_font_size("font_size", "CheckButton", 17)

	# PanelContainer
	t.set_stylebox("panel", "PanelContainer", make_panel_style(C_GLASS_DARK, Color(0.0, 0.898, 0.937, 0.45), 2, 8))

	# LineEdit
	t.set_stylebox("normal", "LineEdit", make_panel_style(Color(0.03, 0.08, 0.13, 0.95), Color(0.0, 0.898, 0.937, 0.45), 2, 6))
	t.set_stylebox("focus", "LineEdit", make_panel_style(Color(0.05, 0.13, 0.20, 0.98), C_CYAN, 2, 6))
	t.set_color("font_color", "LineEdit", C_WHITE)
	t.set_color("font_placeholder_color", "LineEdit", C_GRAY)
	t.set_font("font", "LineEdit", font_ui_bold())
	t.set_font_size("font_size", "LineEdit", 20)

	# HSlider
	var grab := make_panel_style(C_CYAN, C_WHITE, 1, 4)
	grab.content_margin_left = 6; grab.content_margin_right = 6
	var sl_bg := make_panel_style(Color(0.06, 0.15, 0.22, 0.95), Color(0.0, 0.898, 0.937, 0.35), 1, 4)
	sl_bg.content_margin_top = 4; sl_bg.content_margin_bottom = 4
	var sl_fill := make_panel_style(C_TURQUOISE, C_TURQUOISE, 0, 4)
	t.set_stylebox("slider", "HSlider", sl_bg)
	t.set_stylebox("grabber_area", "HSlider", sl_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)

	# ProgressBar
	t.set_stylebox("background", "ProgressBar", make_panel_style(Color(0.04, 0.11, 0.17, 0.95), Color(0.0, 0.898, 0.937, 0.35), 1, 4))
	t.set_stylebox("fill", "ProgressBar", make_panel_style(C_CYAN, C_TURQUOISE, 0, 4))

	_cached_theme = t
	return t

static func make_panel_style(bg: Color, border: Color, border_w: int = 2, corner: int = 8, shadow_col: Color = Color(0, 0, 0, 0), shadow_size: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	# Angled sci-fi chamfer feel using corner detail = 1 (true diagonal chamfer cut!)
	sb.corner_radius_top_left = corner
	sb.corner_radius_top_right = corner
	sb.corner_radius_bottom_left = corner
	sb.corner_radius_bottom_right = corner
	sb.corner_detail = 1
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	if shadow_size > 0:
		sb.shadow_color = shadow_col
		sb.shadow_size = shadow_size
	return sb

static func style_primary_cta(btn: Button, accent: Color = C_ORANGE) -> void:
	var hi := accent.lightened(0.16)
	var pressed := accent.darkened(0.18)
	btn.add_theme_stylebox_override("normal", make_panel_style(accent, hi, 2, 10, Color(accent.r, accent.g, accent.b, 0.45), 10))
	btn.add_theme_stylebox_override("hover", make_panel_style(hi, C_WHITE, 2, 10, Color(accent.r, accent.g, accent.b, 0.65), 14))
	btn.add_theme_stylebox_override("pressed", make_panel_style(pressed, accent, 2, 10))
	btn.add_theme_stylebox_override("disabled", make_panel_style(Color(0.16, 0.20, 0.24, 0.72), Color(0.35, 0.42, 0.48, 0.4), 1, 10))
	btn.add_theme_color_override("font_color", C_WHITE if accent != C_TURQUOISE else C_DEEP_BLUE)
	btn.add_theme_color_override("font_hover_color", C_WHITE if accent != C_TURQUOISE else C_DEEP_BLUE)
	btn.add_theme_font_override("font", font_title())
	btn.add_theme_font_size_override("font_size", 24)

static func style_secondary_btn(btn: Button, border_col: Color = C_CYAN) -> void:
	btn.add_theme_stylebox_override("normal", make_panel_style(Color(0.04, 0.12, 0.19, 0.88), Color(border_col.r, border_col.g, border_col.b, 0.65), 2, 8))
	btn.add_theme_stylebox_override("hover", make_panel_style(Color(0.08, 0.21, 0.31, 0.95), border_col, 2, 8, Color(border_col.r, border_col.g, border_col.b, 0.32), 8))
	btn.add_theme_stylebox_override("pressed", make_panel_style(border_col, C_WHITE, 2, 8))
	btn.add_theme_color_override("font_color", C_WHITE)
	btn.add_theme_color_override("font_pressed_color", C_DEEP_BLUE)
	btn.add_theme_font_override("font", font_title())
	btn.add_theme_font_size_override("font_size", 20)

static func style_pill_toggle(btn: Button, active: bool, active_col: Color = C_TURQUOISE) -> void:
	if active:
		btn.add_theme_stylebox_override("normal", make_panel_style(active_col, C_WHITE, 1, 8, Color(active_col.r, active_col.g, active_col.b, 0.35), 6))
		btn.add_theme_stylebox_override("hover", make_panel_style(active_col.lightened(0.1), C_WHITE, 1, 8))
		btn.add_theme_color_override("font_color", C_DEEP_BLUE)
		btn.add_theme_color_override("font_hover_color", C_DEEP_BLUE)
	else:
		btn.add_theme_stylebox_override("normal", make_panel_style(Color(0.05, 0.13, 0.20, 0.85), Color(0.28, 0.48, 0.58, 0.45), 1, 8))
		btn.add_theme_stylebox_override("hover", make_panel_style(Color(0.09, 0.20, 0.29, 0.92), C_CYAN, 1, 8))
		btn.add_theme_color_override("font_color", C_WHITE)
		btn.add_theme_color_override("font_hover_color", C_CYAN)
	btn.add_theme_font_override("font", font_ui_bold())
	btn.add_theme_font_size_override("font_size", 18)

## Builds the standardized NEXUS AR top header bar seen across Lobby, Arsenal, Configurar Partida, etc.
static func build_top_header(title_text: String, on_back: Callable, show_wifi: bool = false, on_profile: Callable = Callable(), on_settings: Callable = Callable()) -> PanelContainer:
	var bar := PanelContainer.new()
	bar.custom_minimum_size = Vector2(0, 60)
	bar.add_theme_stylebox_override("panel", make_panel_style(Color(0.025, 0.070, 0.115, 0.92), Color(0.0, 0.898, 0.937, 0.45), 1, 0))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	bar.add_child(hb)

	if on_back.is_valid():
		var back_btn := Button.new()
		back_btn.custom_minimum_size = Vector2(48, 42)
		back_btn.icon = load("res://assets/icons/icon_back.png")
		back_btn.expand_icon = true
		back_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		style_secondary_btn(back_btn)
		back_btn.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_back")
			on_back.call()
		)
		hb.add_child(back_btn)

	# Brand mark + NEXUS AR
	var mark := TextureRect.new()
	mark.texture = load("res://assets/branding/nexus_mark.png")
	mark.custom_minimum_size = Vector2(36, 36)
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(mark)

	var brand_lbl := RichTextLabel.new()
	brand_lbl.bbcode_enabled = true
	brand_lbl.fit_content = true
	brand_lbl.scroll_active = false
	brand_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	brand_lbl.custom_minimum_size = Vector2(148, 34)
	brand_lbl.add_theme_font_override("bold_font", font_title())
	brand_lbl.add_theme_font_size_override("bold_font_size", 24)
	brand_lbl.text = "[b][color=#F5F8FC]NEXUS [/color][color=#FF650D]AR[/color][/b]"
	hb.add_child(brand_lbl)

	if not title_text.is_empty():
		var sep := Label.new()
		sep.text = "//"
		sep.add_theme_color_override("font_color", Color(0.0, 0.898, 0.937, 0.65))
		sep.add_theme_font_override("font", font_title())
		sep.add_theme_font_size_override("font_size", 22)
		hb.add_child(sep)

		var ttl := Label.new()
		ttl.text = title_text.to_upper()
		ttl.add_theme_font_override("font", font_title())
		ttl.add_theme_font_size_override("font_size", 24)
		ttl.add_theme_color_override("font_color", C_WHITE)
		hb.add_child(ttl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)

	if show_wifi:
		var wifi := AppState.get_local_wifi_info() if AppState else {"connected": false, "label": "OFFLINE", "ip": ""}
		var pill := PanelContainer.new()
		var ok := bool(wifi.get("connected", false))
		pill.add_theme_stylebox_override("panel", make_panel_style(Color(0.04, 0.13, 0.20, 0.9), C_TURQUOISE if ok else C_ORANGE, 1, 6))
		var wh := HBoxContainer.new()
		wh.add_theme_constant_override("separation", 8)
		pill.add_child(wh)
		var wi := TextureRect.new()
		wi.texture = load("res://assets/icons/icon_wifi.png")
		wi.custom_minimum_size = Vector2(22, 22)
		wi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		wi.modulate = C_TURQUOISE if ok else C_ORANGE
		wh.add_child(wi)
		var wl := Label.new()
		wl.text = str(wifi.get("label", "REDE LOCAL"))
		wl.add_theme_font_override("font", font_ui_bold())
		wl.add_theme_font_size_override("font_size", 16)
		wl.add_theme_color_override("font_color", C_WHITE if ok else C_ORANGE)
		wh.add_child(wl)
		hb.add_child(pill)

	if on_profile.is_valid():
		var pb := Button.new()
		pb.custom_minimum_size = Vector2(44, 42)
		pb.icon = load("res://assets/icons/icon_profile.png")
		pb.expand_icon = true
		pb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		style_secondary_btn(pb)
		pb.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			on_profile.call()
		)
		hb.add_child(pb)

	if on_settings.is_valid():
		var sb_btn := Button.new()
		sb_btn.custom_minimum_size = Vector2(44, 42)
		sb_btn.icon = load("res://assets/icons/icon_settings.png")
		sb_btn.expand_icon = true
		sb_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		style_secondary_btn(sb_btn)
		sb_btn.pressed.connect(func():
			if AudioService: AudioService.play_sfx("ui_click")
			on_settings.call()
		)
		hb.add_child(sb_btn)

	return bar

## Creates a crisp segmented stat bar row matching the Arsenal reference panel
static func build_stat_bar_row(icon_path: String, label_text: String, value_0_100: int, bar_color: Color = C_TURQUOISE) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var ic := TextureRect.new()
	ic.texture = load(icon_path)
	ic.custom_minimum_size = Vector2(20, 20)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.modulate = C_CYAN
	row.add_child(ic)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_font_override("font", font_ui_bold())
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", C_GRAY)
	row.add_child(lbl)

	var segs := HBoxContainer.new()
	segs.add_theme_constant_override("separation", 4)
	segs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var filled := int(round(clampf(float(value_0_100) / 100.0, 0.0, 1.0) * 8.0))
	for i in range(8):
		var seg := Panel.new()
		seg.custom_minimum_size = Vector2(18, 12)
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var active := i < filled
		seg.add_theme_stylebox_override("panel", make_panel_style(
			bar_color if active else Color(0.08, 0.18, 0.25, 0.8),
			bar_color.lightened(0.2) if active else Color(0.2, 0.35, 0.45, 0.45),
			1, 2
		))
		segs.add_child(seg)
	row.add_child(segs)

	var val := Label.new()
	val.text = str(value_0_100)
	val.custom_minimum_size = Vector2(32, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_font_override("font", font_numbers())
	val.add_theme_font_size_override("font_size", 20)
	val.add_theme_color_override("font_color", C_WHITE)
	row.add_child(val)
	return row

## Reusable safety & environment confirmation overlay (Section 18)
static func show_safety_modal(parent: Node, on_accept: Callable, on_cancel: Callable = Callable()) -> Control:
	var overlay := ColorRect.new()
	overlay.color = Color(0.015, 0.04, 0.07, 0.86)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 90
	parent.add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(640, 340)
	card.add_theme_stylebox_override("panel", make_panel_style(Color(0.035, 0.095, 0.155, 0.97), C_ORANGE, 2, 12))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	var title := Label.new()
	title.text = "SEGURANÇA E AMBIENTE DE JOGO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", font_title())
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", C_ORANGE)
	vb.add_child(title)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = "Antes de iniciar, confirme que você está em um ambiente privado, autorizado, livre de trânsito, escadas, vidro ou obstáculos perigosos.\n\n• Não é necessário correr ou fazer movimentos bruscos.\n• A câmera é processada apenas no aparelho — nenhuma imagem é gravada ou transmitida.\n• Você pode sair rapidamente a qualquer momento pelo menu superior."
	body.add_theme_font_override("font", font_ui())
	body.add_theme_font_size_override("font_size", 18)
	body.add_theme_color_override("font_color", C_WHITE)
	vb.add_child(body)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 18)
	vb.add_child(btns)

	var cancel_btn := Button.new()
	cancel_btn.text = "VOLTAR"
	cancel_btn.custom_minimum_size = Vector2(180, 50)
	style_secondary_btn(cancel_btn, C_GRAY)
	cancel_btn.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_back")
		overlay.queue_free()
		if on_cancel.is_valid():
			on_cancel.call()
	)
	btns.add_child(cancel_btn)

	var ok_btn := Button.new()
	ok_btn.text = "CONFIRMAR E ENTRAR"
	ok_btn.custom_minimum_size = Vector2(260, 50)
	style_primary_cta(ok_btn, C_ORANGE)
	ok_btn.pressed.connect(func():
		if AudioService: AudioService.play_sfx("ui_confirm")
		if StorageService:
			StorageService.settings["safety_accepted"] = true
			StorageService.save_settings()
		overlay.queue_free()
		if on_accept.is_valid():
			on_accept.call()
	)
	btns.add_child(ok_btn)
	return overlay
