class_name StartScreen
extends Control

const START_BG_PATH := "res://assets/ui/start_screen_bg.jpg"
const INTRO_MUSIC_PATH := "res://audio/intro_music.mp3"
const MAIN_GAME_SCENE := "res://scenes/Main.tscn"

var _bg_rect: TextureRect
var _overlay_draw: Control
var _start_btn: Button
var _fade_rect: ColorRect
var _music_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer

var _time: float = 0.0
var _hovered: bool = false
var _launching: bool = false
var _fade_alpha: float = 0.0
var _music_start_db: float = -4.0

var _verify_start_mode: bool = false
var _verify_timer: float = 0.0
var _verify_stage: int = 0

func _ready() -> void:
	# Allow existing automated gameplay verification flags to bypass the start menu cleanly
	for arg in OS.get_cmdline_user_args():
		if arg == "--verify-start":
			_verify_start_mode = true
		elif arg in ["--verify-shots", "--verify-boss", "--verify-explosions", "--verify-pickup", "--verify-lives", "--verify-debris", "--verify-enhancements", "--verify-level02"]:
			get_tree().change_scene_to_file.call_deferred(MAIN_GAME_SCENE)
			return

	SaveManager.load_data()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# 1. Fullscreen Operation Warpspeed background artwork
	_bg_rect = TextureRect.new()
	_bg_rect.name = "BackgroundArt"
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex_res: Resource = load(START_BG_PATH)
	if tex_res is Texture2D:
		_bg_rect.texture = tex_res as Texture2D
	else:
		push_warning("[StartScreen] Could not load start screen image at %s" % START_BG_PATH)
	add_child(_bg_rect)

	# 2. Custom sci-fi glowing "START GAME" frame & hover effects canvas
	_overlay_draw = Control.new()
	_overlay_draw.name = "StartButtonFx"
	_overlay_draw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_draw.draw.connect(_on_overlay_draw)
	add_child(_overlay_draw)

	# 3. Interactive clickable "START GAME" button (transparent native chrome, crisp custom sci-fi styling!)
	_start_btn = Button.new()
	_start_btn.name = "StartGameButton"
	_start_btn.text = "START GAME"
	_start_btn.flat = true
	_start_btn.focus_mode = Control.FOCUS_NONE
	_start_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_start_btn.add_theme_font_size_override("font_size", 32)
	_start_btn.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0, 1.0))
	_start_btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	_start_btn.add_theme_color_override("font_pressed_color", Color(0.55, 0.94, 1.0, 1.0))
	_start_btn.add_theme_color_override("font_outline_color", Color(0.02, 0.14, 0.28, 0.95))
	_start_btn.add_theme_constant_override("outline_size", 8)

	var empty_sb := StyleBoxEmpty.new()
	_start_btn.add_theme_stylebox_override("normal", empty_sb)
	_start_btn.add_theme_stylebox_override("hover", empty_sb)
	_start_btn.add_theme_stylebox_override("pressed", empty_sb)
	_start_btn.add_theme_stylebox_override("focus", empty_sb)

	_start_btn.pressed.connect(_on_start_game_pressed)
	_start_btn.mouse_entered.connect(_on_start_hovered.bind(true))
	_start_btn.mouse_exited.connect(_on_start_hovered.bind(false))
	add_child(_start_btn)
	_layout_start_button()

	# 4. Smooth fade-out curtain when launching Level 01
	_fade_rect = ColorRect.new()
	_fade_rect.name = "TransitionFade"
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.01, 0.02, 0.05, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)

	# 5. Start-screen-only intro music (stops cleanly before Level 01 begins!)
	_setup_audio()

	get_viewport().size_changed.connect(_layout_start_button)
	print("[StartScreen] Operation Warpspeed start screen ready!")

func _layout_start_button() -> void:
	if _start_btn == null:
		return
	var sz: Vector2 = get_viewport_rect().size
	if sz.x <= 0.0 or sz.y <= 0.0:
		sz = Vector2(1280.0, 720.0)
	var btn_w: float = 310.0
	var btn_h: float = 68.0
	# Positioned cleanly in the lower-left open warp field (keeps the hero starfighter & title 100% unobstructed!)
	# Actually wait: let's check both center-bottom & lower-left — centered bottom at y=86% is iconic, or lower-left at x=8%.
	# Placing cleanly in lower-left open warp corridor: x = 7%..31%, y = 76%..86% — zero overlap with title OR ship!
	var bx: float = clampf(sz.x * 0.085, 36.0, sz.x - btn_w - 36.0)
	var by: float = sz.y * 0.77
	_start_btn.position = Vector2(bx, by)
	_start_btn.size = Vector2(btn_w, btn_h)

func _setup_audio() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "StartScreenMusicPlayer"
	var m_gain: float = -80.0 if SaveManager.music_volume <= 0.005 else linear_to_db(SaveManager.music_volume)
	_music_start_db = maxf(-80.0, -4.0 + m_gain)
	_music_player.volume_db = _music_start_db
	add_child(_music_player)

	var music_res: Resource = load(INTRO_MUSIC_PATH)
	if music_res is AudioStreamMP3:
		var mp3: AudioStreamMP3 = music_res as AudioStreamMP3
		mp3.loop = true
		_music_player.stream = mp3
	elif music_res is AudioStreamOggVorbis:
		var ogg: AudioStreamOggVorbis = music_res as AudioStreamOggVorbis
		ogg.loop = true
		_music_player.stream = ogg
	elif music_res is AudioStream:
		_music_player.stream = music_res as AudioStream
	else:
		push_warning("[StartScreen] Could not load start screen music at %s" % INTRO_MUSIC_PATH)

	if _music_player.stream != null:
		_music_player.play()
		print("[StartScreen] Playing start screen music ONLY: %s (length=%.1fs, playing=%s)" % [
			INTRO_MUSIC_PATH, _music_player.stream.get_length(), str(_music_player.playing)
		])

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "UiClickPlayer"
	var s_gain: float = -80.0 if SaveManager.sfx_volume <= 0.005 else linear_to_db(SaveManager.sfx_volume)
	_sfx_player.volume_db = maxf(-80.0, -3.0 + s_gain)
	_sfx_player.stream = _gen_launch_chime()
	add_child(_sfx_player)

func _gen_launch_chime() -> AudioStreamWAV:
	var sr: int = 22050
	var dur: float = 0.34
	var n: int = int(dur * float(sr))
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var notes: Array[float] = [523.25, 783.99, 1046.5]
	for i in range(n):
		var t: float = float(i) / float(n)
		var idx: int = mini(2, int(t * 3.0))
		var lt: float = fmod(t * 3.0, 1.0)
		var env: float = minf(lt * 24.0, 1.0) * pow(1.0 - lt * 0.85, 1.3)
		var tt: float = float(i) / float(sr)
		var f: float = notes[idx]
		var s: float = (sin(TAU * f * tt) * 0.72 + sin(TAU * f * 2.0 * tt) * 0.28) * env * 0.34
		bytes.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.data = bytes
	return wav

func _on_start_hovered(is_hover: bool) -> void:
	_hovered = is_hover

func _on_start_game_pressed() -> void:
	if _launching:
		return
	_launching = true
	SaveManager.pending_start_level = 1
	_start_btn.disabled = true
	if _sfx_player != null:
		_sfx_player.play()
	print("[StartScreen] Launching Level 01! Stopping start screen music...")

func _input(event: InputEvent) -> void:
	if _launching:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_SPACE:
			_on_start_game_pressed()

func _process(delta: float) -> void:
	_time += delta
	_layout_start_button()

	if _overlay_draw != null:
		_overlay_draw.queue_redraw()

	if _launching:
		_fade_alpha = minf(1.0, _fade_alpha + delta * 2.8)
		_fade_rect.color = Color(0.01, 0.02, 0.05, _fade_alpha)
		if _music_player != null and _music_player.playing:
			_music_player.volume_db = lerpf(_music_start_db, -55.0, _fade_alpha)
		if _fade_alpha >= 1.0:
			if _music_player != null:
				_music_player.stop()
			get_tree().change_scene_to_file(MAIN_GAME_SCENE)
			return

	if _verify_start_mode:
		_process_verify_start(delta)

func _on_overlay_draw() -> void:
	if _start_btn == null:
		return
	var r: Rect2 = Rect2(_start_btn.position, _start_btn.size)
	var pulse: float = 0.5 + 0.5 * sin(_time * 3.4)
	var hover_boost: float = 1.0 if _hovered else 0.0

	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.end.x
	var y1: float = r.end.y
	var cut: float = 14.0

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
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])

	# Translucent deep-space glass backdrop so "START GAME" pops cleanly over warp streaks
	var fill_col := Color(0.02, 0.09, 0.18, 0.62 + hover_boost * 0.18 + pulse * 0.06)
	_overlay_draw.draw_colored_polygon(pts, fill_col)

	# Outer luminous cyan bloom aura
	var glow_a: float = 0.24 + pulse * 0.18 + hover_boost * 0.25
	_overlay_draw.draw_polyline(closed, Color(0.24, 0.84, 1.0, glow_a), 7.5 + hover_boost * 3.0, true)

	# Crisp primary metallic-cyan chamfer border
	var border_col := Color(0.45, 0.92, 1.0, 0.86 + pulse * 0.14).lerp(Color(0.88, 0.99, 1.0, 1.0), hover_boost * 0.65)
	_overlay_draw.draw_polyline(closed, border_col, 2.4 + hover_boost * 0.8, true)

	# Bright corner energy accent pips on left & right edges
	var mid_y: float = (y0 + y1) * 0.5
	var tick_col := Color(0.55, 0.95, 1.0, 0.78 + pulse * 0.22)
	_overlay_draw.draw_line(Vector2(x0 - 14.0, mid_y), Vector2(x0 - 3.0, mid_y), tick_col, 2.5)
	_overlay_draw.draw_line(Vector2(x1 + 3.0, mid_y), Vector2(x1 + 14.0, mid_y), tick_col, 2.5)

	# Subtle animated cyan sweep shine across button interior
	var sweep_t: float = fmod(_time * 0.55, 1.6)
	if sweep_t < 1.0:
		var sx: float = lerpf(x0 + 18.0, x1 - 18.0, sweep_t)
		var sa: float = sin(sweep_t * PI) * (0.18 + hover_boost * 0.12)
		_overlay_draw.draw_line(Vector2(sx - 10.0, y1 - 4.0), Vector2(sx + 10.0, y0 + 4.0), Color(0.75, 0.96, 1.0, sa), 14.0)

	# Sleek translucent Pilot Records badge in lower-right corner when player has recorded a run!
	if SaveManager.best_score > 0:
		var vp: Vector2 = get_viewport_rect().size
		var rec_w: float = 248.0
		var rec_h: float = 78.0
		var rx0: float = vp.x - 32.0 - rec_w
		var ry0: float = vp.y - 32.0 - rec_h
		var rx1: float = rx0 + rec_w
		var ry1: float = ry0 + rec_h
		var rpts := PackedVector2Array([
			Vector2(rx0 + 12.0, ry0),
			Vector2(rx1 - 8.0, ry0),
			Vector2(rx1, ry0 + 8.0),
			Vector2(rx1, ry1 - 10.0),
			Vector2(rx1 - 10.0, ry1),
			Vector2(rx0 + 8.0, ry1),
			Vector2(rx0, ry1 - 8.0),
			Vector2(rx0, ry0 + 12.0),
		])
		var rclosed := PackedVector2Array(rpts)
		rclosed.append(rpts[0])
		_overlay_draw.draw_colored_polygon(rpts, Color(0.02, 0.08, 0.16, 0.72))
		_overlay_draw.draw_polyline(rclosed, Color(0.36, 0.86, 1.0, 0.78), 1.8, true)
		var fnt: Font = ThemeDB.fallback_font
		_overlay_draw.draw_string(fnt, Vector2(rx0 + 14.0, ry0 + 22.0), "MISSION RECORDS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.48, 0.92, 1.0, 0.95))
		_overlay_draw.draw_string(fnt, Vector2(rx0 + 14.0, ry0 + 44.0), "BEST SCORE: %d" % SaveManager.best_score, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.88, 0.36, 0.98))
		_overlay_draw.draw_string(fnt, Vector2(rx0 + 14.0, ry0 + 64.0), "FASTEST CLEAR: %s  |  ACC: %.0f%%" % [
			SaveManager.format_time(SaveManager.best_clear_time), SaveManager.best_accuracy
		], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.84, 0.94, 1.0, 0.92))

func _process_verify_start(delta: float) -> void:
	_verify_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_timer >= 0.45:
		_verify_stage = 1
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(out_dir + "/verify_v12_01_start_screen.png")
			print("[VERIFY_V12] Saved start screen screenshot! intro_music_playing=%s, btn_text='%s'" % [
				str(_music_player != null and _music_player.playing), _start_btn.text
			])
		# Programmatically trigger clicking "START GAME" to verify launch + intro music stop!
		_start_btn.pressed.emit()
	elif _verify_stage == 1 and _verify_timer >= 1.2:
		# Note: once change_scene_to_file switches to Main.tscn, this node is freed; safety fallback only
		get_tree().quit()
