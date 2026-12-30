class_name PauseMenu
extends CanvasLayer

signal pause_toggled(is_paused: bool)
signal restart_requested()
signal main_menu_requested()
signal volumes_changed(music_vol: float, sfx_vol: float)

var _root: Control
var _panel_fx: Control
var _panel_rect := Rect2(410.0, 155.0, 460.0, 410.0)
var _music_slider: HSlider
var _sfx_slider: HSlider
var _music_lbl: Label
var _sfx_lbl: Label
var _btn_resume: Button
var _btn_restart: Button
var _btn_menu: Button
var _can_pause: bool = true

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	SaveManager.load_data()

	_root = Control.new()
	_root.name = "PauseRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.03, 0.07, 0.74)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	_panel_fx = Control.new()
	_panel_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_fx.draw.connect(_on_panel_draw)
	_root.add_child(_panel_fx)

	var title := Label.new()
	title.name = "PauseTitle"
	title.text = "MISSION PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.45, 0.94, 1.0))
	_root.add_child(title)

	_music_lbl = Label.new()
	_music_lbl.name = "MusicLabel"
	_music_lbl.add_theme_font_size_override("font_size", 14)
	_music_lbl.add_theme_color_override("font_color", Color(0.86, 0.95, 1.0))
	_root.add_child(_music_lbl)

	_music_slider = HSlider.new()
	_music_slider.name = "MusicSlider"
	_music_slider.min_value = 0.0
	_music_slider.max_value = 1.0
	_music_slider.step = 0.05
	_music_slider.value = SaveManager.music_volume
	_music_slider.value_changed.connect(_on_music_slider_changed)
	_root.add_child(_music_slider)

	_sfx_lbl = Label.new()
	_sfx_lbl.name = "SfxLabel"
	_sfx_lbl.add_theme_font_size_override("font_size", 14)
	_sfx_lbl.add_theme_color_override("font_color", Color(0.86, 0.95, 1.0))
	_root.add_child(_sfx_lbl)

	_sfx_slider = HSlider.new()
	_sfx_slider.name = "SfxSlider"
	_sfx_slider.min_value = 0.0
	_sfx_slider.max_value = 1.0
	_sfx_slider.step = 0.05
	_sfx_slider.value = SaveManager.sfx_volume
	_sfx_slider.value_changed.connect(_on_sfx_slider_changed)
	_root.add_child(_sfx_slider)

	_btn_resume = _make_menu_button("RESUME MISSION  [ESC]", Color(0.24, 0.86, 1.0))
	_btn_resume.pressed.connect(func(): set_paused(false))
	_root.add_child(_btn_resume)

	_btn_restart = _make_menu_button("RESTART LEVEL 01  [R]", Color(0.96, 0.78, 0.28))
	_btn_restart.pressed.connect(_on_restart_btn)
	_root.add_child(_btn_restart)

	_btn_menu = _make_menu_button("RETURN TO START SCREEN", Color(0.96, 0.42, 0.32))
	_btn_menu.pressed.connect(_on_menu_btn)
	_root.add_child(_btn_menu)

	_update_volume_labels()
	get_viewport().size_changed.connect(_layout_controls)
	_layout_controls()

func _make_menu_button(label_txt: String, accent: Color) -> Button:
	var btn := Button.new()
	btn.text = label_txt
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))

	var sb_norm := StyleBoxFlat.new()
	sb_norm.bg_color = Color(0.04, 0.11, 0.20, 0.92)
	sb_norm.border_color = Color(accent.r, accent.g, accent.b, 0.78)
	sb_norm.set_border_width_all(2)
	sb_norm.set_corner_radius_all(6)

	var sb_hov := StyleBoxFlat.new()
	sb_hov.bg_color = Color(accent.r * 0.24, accent.g * 0.28, accent.b * 0.34, 0.95)
	sb_hov.border_color = accent
	sb_hov.set_border_width_all(2)
	sb_hov.set_corner_radius_all(6)

	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hov)
	btn.add_theme_stylebox_override("pressed", sb_hov)
	return btn

func _layout_controls() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280.0, 720.0)
	var pw: float = 460.0
	var ph: float = 404.0
	var px: float = (vp.x - pw) * 0.5
	var py: float = (vp.y - ph) * 0.5
	_panel_rect = Rect2(px, py, pw, ph)

	var title := _root.get_node_or_null("PauseTitle") as Label
	if title != null:
		title.position = Vector2(px + 20.0, py + 24.0)
		title.size = Vector2(pw - 40.0, 36.0)

	var lx: float = px + 42.0
	var sw: float = pw - 84.0
	_music_lbl.position = Vector2(lx, py + 80.0)
	_music_lbl.size = Vector2(sw, 22.0)
	_music_slider.position = Vector2(lx, py + 104.0)
	_music_slider.size = Vector2(sw, 24.0)

	_sfx_lbl.position = Vector2(lx, py + 140.0)
	_sfx_lbl.size = Vector2(sw, 22.0)
	_sfx_slider.position = Vector2(lx, py + 164.0)
	_sfx_slider.size = Vector2(sw, 24.0)

	var bx: float = px + 56.0
	var bw: float = pw - 112.0
	_btn_resume.position = Vector2(bx, py + 214.0)
	_btn_resume.size = Vector2(bw, 44.0)
	_btn_restart.position = Vector2(bx, py + 270.0)
	_btn_restart.size = Vector2(bw, 44.0)
	_btn_menu.position = Vector2(bx, py + 326.0)
	_btn_menu.size = Vector2(bw, 44.0)

	if _panel_fx != null:
		_panel_fx.queue_redraw()

func _on_panel_draw() -> void:
	var r: Rect2 = _panel_rect
	var cut: float = 18.0
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	var pts := PackedVector2Array([
		Vector2(x0 + cut, y0),
		Vector2(x1 - cut, y0),
		Vector2(x1, y0 + cut),
		Vector2(x1, y1 - cut),
		Vector2(x1 - cut, y1),
		Vector2(x0 + cut, y1),
		Vector2(x0, y1 - cut),
		Vector2(x0, y0 + cut),
	])
	_panel_fx.draw_colored_polygon(pts, Color(0.025, 0.075, 0.14, 0.94))
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	_panel_fx.draw_polyline(closed, Color(0.28, 0.84, 1.0, 0.28), 7.0, true)
	_panel_fx.draw_polyline(closed, Color(0.36, 0.88, 1.0, 0.95), 2.2, true)
	_panel_fx.draw_line(Vector2(x0 + 30.0, y0 + 66.0), Vector2(x1 - 30.0, y0 + 66.0), Color(0.32, 0.82, 1.0, 0.40), 1.2)

func set_can_pause(allowed: bool) -> void:
	_can_pause = allowed
	if not allowed and visible:
		set_paused(false)

func set_level_label(lvl: int) -> void:
	if _btn_restart != null:
		_btn_restart.text = "RESTART LEVEL %02d  [R]" % lvl

func set_paused(paused_state: bool) -> void:
	if paused_state and not _can_pause:
		return
	visible = paused_state
	get_tree().paused = paused_state
	if paused_state:
		_layout_controls()
	pause_toggled.emit(paused_state)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game"):
		if _can_pause:
			set_paused(not visible)
			get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("restart"):
		_on_restart_btn()
		get_viewport().set_input_as_handled()

func _update_volume_labels() -> void:
	if _music_lbl != null:
		_music_lbl.text = "MUSIC VOLUME:  %d%%" % int(round(_music_slider.value * 100.0))
	if _sfx_lbl != null:
		_sfx_lbl.text = "SFX VOLUME:  %d%%" % int(round(_sfx_slider.value * 100.0))

func _on_music_slider_changed(val: float) -> void:
	_update_volume_labels()
	SaveManager.set_audio_volumes(val, _sfx_slider.value)
	volumes_changed.emit(val, _sfx_slider.value)

func _on_sfx_slider_changed(val: float) -> void:
	_update_volume_labels()
	SaveManager.set_audio_volumes(_music_slider.value, val)
	volumes_changed.emit(_music_slider.value, val)

func _on_restart_btn() -> void:
	set_paused(false)
	restart_requested.emit()

func _on_menu_btn() -> void:
	set_paused(false)
	main_menu_requested.emit()
