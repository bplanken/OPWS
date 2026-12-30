class_name GameHud
extends CanvasLayer

const EMPRESS_SHEET_COLS := 6
const EMPRESS_SHEET_ROWS := 5
const EMPRESS_SHEET_FRAMES := 30
const EMPRESS_FRAME_W := 264.0
const EMPRESS_FRAME_H := 240.0
const EMPRESS_ANIM_FPS := 10.0

var hp: int = 4000
var max_hp: int = 4000
var shield: float = 100.0
var lives: int = 2
var score: int = 0
var combo: int = 1
var combo_timer: float = 0.0
var overdrive_charge: float = 0.0
var last_score_gain: int = 0
var kills: int = 0

var weapon_charge: float = 100.0
var weapon_heat: float = 0.0
var overheated: bool = false
var equipped_cannon: String = "photon_mkv" # "photon_mkv" | "pink_beam" | "minigun"
var pink_beam_merged: bool = false
var pink_beam_hold_ratio: float = 0.0
var rapid_fire_timer: float = 0.0
var shield_boost_timer: float = 0.0
var roll_cd_ratio: float = 0.0
var warp_velocity: float = 1.05
var intro_skippable: bool = false

var reticle_pos := Vector2(640.0, 340.0)
var locked_enemy_screen := Vector2.ZERO
var has_lock: bool = false

var _hit_flash: float = 0.0
var _shield_flash: float = 0.0
var _heal_flash: float = 0.0
var _heal_popup_timer: float = 0.0
var _heal_popup_text: String = "+25% HEALTH"
var _one_up_flash: float = 0.0
var _one_up_popup_timer: float = 0.0
var _life_lost_popup_timer: float = 0.0
var _life_lost_popup_text: String = ""
var _powerup_flash: float = 0.0
var _powerup_flash_col := Color(0.24, 0.92, 1.0)
var _powerup_popup_timer: float = 0.0
var _powerup_popup_text: String = ""
var _cannon_flash: float = 0.0
var _cannon_flash_col := Color(1.0, 0.42, 0.82)
var _cannon_popup_timer: float = 0.0
var _cannon_popup_text: String = ""
var _hitmarker_timer: float = 0.0
var _hitmarker_is_kill: bool = false
var _kill_popups: Array[Dictionary] = []
var _enemy_hp_bars: Array[Dictionary] = []
var _incoming_angles: Array[float] = []
var _hint_timer: float = 10.0
var _game_over: bool = false
var _level_complete: bool = false

# Post-Run Record Summary State
var _run_accuracy: float = 0.0
var _run_clear_time: float = -1.0
var _run_best_score: int = 0
var _run_new_record: bool = false

# Level & Boss HUD State
var current_level: int = 1
var level_kills: int = 0
var _level_intro_timer: float = 0.0
var _level_intro_title: String = ""
var _level_intro_sub: String = ""
var _kills_for_boss: int = 50
var _boss_active: bool = false
var _boss_variant: String = "onyx"
var _boss_name: String = "ONYX FRIGATE"
var _boss_phase: int = 1
var _boss_hits_taken: int = 0
var _boss_max_hits: int = 500
var _boss_warning_timer: float = 0.0
var _boss_banner_text: String = "WARNING: ONYX-CLASS FRIGATE APPROACHING!"

# Empress Mona Clean Cyan Transmission State (no text, no red lines!)
var _empress_active: bool = false
var _empress_elapsed: float = 0.0
var _empress_duration: float = 4.81
var _empress_voice_duration: float = 4.56
var _empress_alpha: float = 0.0
var _empress_anim_time: float = 0.0
var _empress_fading_out: bool = false

# "GET READY!" Flashing Title State (3.0s flashing + smooth fade out before enemies spawn!)
var _get_ready_active: bool = false
var _get_ready_elapsed: float = 0.0
var _get_ready_flash_dur: float = 3.0
var _get_ready_fade_dur: float = 0.75

# Level 01 -> Level 02 Performance Rating Title State (2.0s display before GET READY!)
var _rating_active: bool = false
var _rating_elapsed: float = 0.0
var _rating_duration: float = 2.0
var _rating_text: String = ""
var _rating_subtext: String = "LEVEL 01 COMPLETE  //  ENTERING LEVEL 02"
var _rating_accent := Color(0.24, 0.86, 1.0)

var _pilot_tex: Texture2D
var _cannon_tex: Texture2D
var _cannon_pink_tex: Texture2D
var _cannon_minigun_tex: Texture2D
var _life_icon_tex: Texture2D
var _empress_idle_tex: Texture2D
var _empress_talking_sheet: Texture2D
var _draw_ctrl: Control
var _font: Font
var _title_font: Font

func _ready() -> void:
	layer = 10
	_pilot_tex = load("res://assets/ui/pilot_vance.png")
	_cannon_tex = load("res://assets/ui/cannon_mkv.png")
	if ResourceLoader.exists("res://assets/ui/cannon_pink_beam.png"):
		_cannon_pink_tex = load("res://assets/ui/cannon_pink_beam.png")
	if ResourceLoader.exists("res://assets/ui/cannon_minigun.png"):
		_cannon_minigun_tex = load("res://assets/ui/cannon_minigun.png")
	_life_icon_tex = load("res://assets/ui/starfighter_topdown_icon.png")
	_empress_idle_tex = load("res://assets/ui/empress_mona_clean.png")
	_empress_talking_sheet = load("res://assets/ui/empress_mona_talking_sheet.png")
	_font = ThemeDB.fallback_font

	# Wide bold geometric sci-fi display font matching the OPERATION WARPSPEED title lettering
	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray(["Bahnschrift", "Eurostile", "Segoe UI", "Arial"])
	sys_font.font_weight = 900
	sys_font.font_stretch = 125
	var fv := FontVariation.new()
	fv.base_font = sys_font
	fv.variation_embolden = 0.42
	fv.spacing_glyph = 10
	_title_font = fv

	_draw_ctrl = Control.new()
	_draw_ctrl.name = "HudCanvas"
	_draw_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_draw_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_ctrl.draw.connect(_on_hud_draw)
	add_child(_draw_ctrl)

func update_health(new_hp: int, new_max: int, new_shield: float) -> void:
	hp = new_hp
	max_hp = new_max
	shield = new_shield

func update_weapon(charge: float, heat: float, is_overheated: bool) -> void:
	weapon_charge = charge
	weapon_heat = heat
	overheated = is_overheated

func set_equipped_cannon(cannon_id: String, show_popup: bool = true) -> void:
	equipped_cannon = cannon_id
	if _cannon_pink_tex == null and cannon_id == "pink_beam" and ResourceLoader.exists("res://assets/ui/cannon_pink_beam.png"):
		_cannon_pink_tex = load("res://assets/ui/cannon_pink_beam.png")
	if _cannon_minigun_tex == null and cannon_id == "minigun" and ResourceLoader.exists("res://assets/ui/cannon_minigun.png"):
		_cannon_minigun_tex = load("res://assets/ui/cannon_minigun.png")
	if show_popup and cannon_id == "pink_beam":
		_cannon_flash = 1.0
		_cannon_flash_col = Color(1.0, 0.42, 0.82)
		_cannon_popup_timer = 3.0
		_cannon_popup_text = "NEW CANNON: PRISM PINK BEAM [MK-VII]!"
	elif show_popup and cannon_id == "minigun":
		_cannon_flash = 1.0
		_cannon_flash_col = Color(1.0, 0.66, 0.16)
		_cannon_popup_timer = 3.0
		_cannon_popup_text = "NEW CANNON: VULCAN ROTARY MINIGUN [MK-IX]!"
	elif show_popup and cannon_id == "photon_mkv":
		_cannon_flash = 1.0
		_cannon_flash_col = Color(0.22, 0.84, 1.0)
		_cannon_popup_timer = 3.0
		_cannon_popup_text = "NEW CANNON: HEAVY PHOTON PULSE [MK-V]!"

func trigger_hit_flash(had_shield: bool) -> void:
	_hit_flash = 1.0
	if had_shield:
		_shield_flash = 1.0
	# Taking damage breaks active combo streak back to x1
	combo = 1
	combo_timer = 0.0

func trigger_heal_feedback(heal_amount: int) -> void:
	_heal_flash = 1.0
	_heal_popup_timer = 2.2
	_heal_popup_text = "+25%% HEALTH (+%s HP)" % _fmt_int(heal_amount)

func trigger_powerup_feedback(p_type: String, duration: float) -> void:
	_powerup_flash = 1.0
	_powerup_popup_timer = 2.4
	if p_type == "rapid_fire":
		_powerup_flash_col = Color(0.20, 0.92, 1.0)
		_powerup_popup_text = "OVERCLOCK ACTIVE! (ZERO HEAT %.0fs)" % duration
	else:
		_powerup_flash_col = Color(0.62, 0.44, 1.0)
		_powerup_popup_text = "SHIELD+ REINFORCED! (%.0fs)" % duration

func trigger_hitmarker(is_kill: bool = false) -> void:
	_hitmarker_timer = 0.16 if not is_kill else 0.24
	_hitmarker_is_kill = is_kill

func update_overdrive(charge: float) -> void:
	overdrive_charge = clampf(charge, 0.0, 100.0)

func update_combat_timers(rapid_t: float, shield_t: float, roll_ratio: float, can_skip_intro: bool) -> void:
	rapid_fire_timer = rapid_t
	shield_boost_timer = shield_t
	roll_cd_ratio = clampf(roll_ratio, 0.0, 1.0)
	intro_skippable = can_skip_intro

func update_pink_beam_state(merged: bool, hold_ratio: float) -> void:
	pink_beam_merged = merged
	pink_beam_hold_ratio = clampf(hold_ratio, 0.0, 1.0)

func set_tactical_markers(enemy_bars: Array[Dictionary], incoming_angles: Array[float]) -> void:
	_enemy_hp_bars = enemy_bars
	_incoming_angles = incoming_angles

func set_run_summary(accuracy_pct: float, clear_time: float, best_sc: int, is_new_rec: bool) -> void:
	_run_accuracy = accuracy_pct
	_run_clear_time = clear_time
	_run_best_score = best_sc
	_run_new_record = is_new_rec

func update_lives(new_lives: int) -> void:
	lives = maxi(0, new_lives)

func trigger_one_up_feedback(new_lives: int) -> void:
	lives = maxi(0, new_lives)
	_one_up_flash = 1.0
	_one_up_popup_timer = 2.6

func trigger_life_lost_feedback(remaining_lives: int) -> void:
	lives = maxi(0, remaining_lives)
	_hit_flash = 1.0
	combo = 1
	combo_timer = 0.0
	_life_lost_popup_timer = 2.4
	_life_lost_popup_text = "LIFE LOST — %d %s REMAINING" % [remaining_lives, "SHIP" if remaining_lives == 1 else "SHIPS"]

func add_xp_and_destroy(base_points: int, screen_pos: Vector2) -> void:
	kills += 1
	level_kills += 1
	if combo_timer > 0.0:
		combo = mini(4, combo + 1)
	else:
		combo = 1
	combo_timer = 4.6
	var gained: int = base_points * combo
	score += gained
	last_score_gain = gained
	var label_pts: String = "+%s" % _fmt_int(gained)
	if combo > 1:
		label_pts += " (x%d)" % combo
	_kill_popups.append({
		"pos": screen_pos,
		"age": 0.0,
		"dur": 1.35,
		"pts": label_pts,
		"is_boss": base_points >= 1500,
	})
	if _kill_popups.size() > 6:
		_kill_popups.pop_front()
	trigger_hitmarker(true)

func set_reticle(pos: Vector2, locked: bool, lock_pos: Vector2) -> void:
	reticle_pos = pos
	has_lock = locked
	locked_enemy_screen = lock_pos

func set_game_over(is_over: bool) -> void:
	_game_over = is_over

func set_level_complete(completed: bool) -> void:
	_level_complete = completed

func set_boss_target_kills(target_kills: int) -> void:
	_kills_for_boss = target_kills

func set_current_level(lvl: int, target_kills: int = 50) -> void:
	current_level = lvl
	level_kills = 0
	_kills_for_boss = target_kills
	_level_complete = false
	_boss_active = false
	_boss_hits_taken = 0

func show_level_banner(title: String, subtitle: String, duration: float = 3.2) -> void:
	_level_intro_title = title
	_level_intro_sub = subtitle
	_level_intro_timer = duration

func set_boss_active(active: bool, max_hits: int = 500, boss_variant: String = "onyx") -> void:
	_boss_active = active
	_boss_max_hits = max_hits
	if active:
		_level_intro_timer = 0.0
		_boss_variant = boss_variant
		_boss_name = "ASTRAEA CRUISER" if boss_variant == "astraea" else "ONYX FRIGATE"
		_boss_phase = 1
		_boss_hits_taken = 0
		if boss_variant == "astraea":
			_boss_banner_text = "WARNING: ASTRAEA-CLASS CRUISER APPROACHING!"
		else:
			_boss_banner_text = "WARNING: ONYX-CLASS FRIGATE APPROACHING!"
		_boss_warning_timer = 3.2

func set_boss_phase(phase: int) -> void:
	_boss_phase = phase
	if _boss_variant == "astraea":
		if phase == 2:
			_boss_banner_text = "BOSS PHASE II — MANTIS VEIL ESCORTS INBOUND!"
			_boss_warning_timer = 2.8
		elif phase >= 3:
			_boss_banner_text = "BOSS PHASE III — QUANTUM CORE OVERLOAD!"
			_boss_warning_timer = 3.0
	else:
		if phase == 2:
			_boss_banner_text = "BOSS PHASE II — ESCORT FIGHTERS INBOUND!"
			_boss_warning_timer = 2.8
		elif phase >= 3:
			_boss_banner_text = "BOSS PHASE III — REACTOR CRITICAL!"
			_boss_warning_timer = 3.0

func update_boss_health(hits_taken: int, max_hits: int) -> void:
	_boss_hits_taken = hits_taken
	_boss_max_hits = max_hits

func show_empress_transmission(voice_duration_sec: float = 4.56, post_speech_hold_sec: float = 0.25) -> void:
	_empress_voice_duration = voice_duration_sec
	_empress_duration = voice_duration_sec + post_speech_hold_sec
	_empress_elapsed = 0.0
	_empress_anim_time = 0.0
	_empress_alpha = 0.0
	_empress_fading_out = false
	_empress_active = true

func hide_empress_transmission() -> void:
	_empress_active = false
	_empress_fading_out = false
	_empress_alpha = 0.0
	_empress_elapsed = 0.0

func is_empress_visible() -> bool:
	return _empress_active or _empress_alpha > 0.005

func show_get_ready(flash_duration: float = 3.0, fade_duration: float = 0.75) -> void:
	_get_ready_flash_dur = maxf(0.1, flash_duration)
	_get_ready_fade_dur = maxf(0.1, fade_duration)
	_get_ready_elapsed = 0.0
	_get_ready_active = true

func hide_get_ready() -> void:
	_get_ready_active = false
	_get_ready_elapsed = 0.0

func is_get_ready_visible() -> bool:
	return _get_ready_active

func show_rating_message(text: String, duration: float = 2.0, accent: Color = Color(0.24, 0.86, 1.0), subtext: String = "LEVEL 01 COMPLETE  //  ENTERING LEVEL 02") -> void:
	_rating_text = text
	_rating_subtext = subtext
	_rating_accent = accent
	_rating_duration = maxf(0.3, duration)
	_rating_elapsed = 0.0
	_rating_active = true

func hide_rating_message() -> void:
	_rating_active = false
	_rating_elapsed = 0.0

func is_rating_visible() -> bool:
	return _rating_active

func reset_hud() -> void:
	hp = 4000
	max_hp = 4000
	shield = 100.0
	lives = 2
	score = 0
	combo = 1
	combo_timer = 0.0
	overdrive_charge = 0.0
	last_score_gain = 0
	kills = 0
	level_kills = 0
	current_level = 1
	_level_intro_timer = 0.0
	weapon_charge = 100.0
	weapon_heat = 0.0
	overheated = false
	equipped_cannon = "photon_mkv"
	pink_beam_merged = false
	pink_beam_hold_ratio = 0.0
	_cannon_flash = 0.0
	_cannon_popup_timer = 0.0
	rapid_fire_timer = 0.0
	shield_boost_timer = 0.0
	roll_cd_ratio = 0.0
	_hit_flash = 0.0
	_shield_flash = 0.0
	_heal_flash = 0.0
	_heal_popup_timer = 0.0
	_one_up_flash = 0.0
	_one_up_popup_timer = 0.0
	_life_lost_popup_timer = 0.0
	_powerup_flash = 0.0
	_powerup_popup_timer = 0.0
	_hitmarker_timer = 0.0
	_kill_popups.clear()
	_enemy_hp_bars.clear()
	_incoming_angles.clear()
	_game_over = false
	_level_complete = false
	_boss_active = false
	_boss_phase = 1
	_boss_hits_taken = 0
	_boss_warning_timer = 0.0
	_run_new_record = false
	hide_empress_transmission()
	hide_rating_message()
	hide_get_ready()

func _process(delta: float) -> void:
	_hit_flash = maxf(0.0, _hit_flash - delta * 2.4)
	_shield_flash = maxf(0.0, _shield_flash - delta * 2.0)
	_heal_flash = maxf(0.0, _heal_flash - delta * 1.9)
	_heal_popup_timer = maxf(0.0, _heal_popup_timer - delta)
	_one_up_flash = maxf(0.0, _one_up_flash - delta * 1.4)
	_one_up_popup_timer = maxf(0.0, _one_up_popup_timer - delta)
	_life_lost_popup_timer = maxf(0.0, _life_lost_popup_timer - delta)
	_powerup_flash = maxf(0.0, _powerup_flash - delta * 1.8)
	_powerup_popup_timer = maxf(0.0, _powerup_popup_timer - delta)
	_cannon_flash = maxf(0.0, _cannon_flash - delta * 1.5)
	_cannon_popup_timer = maxf(0.0, _cannon_popup_timer - delta)
	_hitmarker_timer = maxf(0.0, _hitmarker_timer - delta)
	_boss_warning_timer = maxf(0.0, _boss_warning_timer - delta)
	_level_intro_timer = maxf(0.0, _level_intro_timer - delta)
	_hint_timer = maxf(0.0, _hint_timer - delta)
	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - delta)
		if combo_timer <= 0.0:
			combo = 1
	var kept_popups: Array[Dictionary] = []
	for kp: Dictionary in _kill_popups:
		kp["age"] = float(kp["age"]) + delta
		if float(kp["age"]) < float(kp["dur"]):
			kept_popups.append(kp)
	_kill_popups = kept_popups
	var target_warp: float = 0.0 if _boss_active else (1.05 + sin(Time.get_ticks_msec() * 0.0021) * 0.01)
	warp_velocity = lerpf(warp_velocity, target_warp, clampf(delta * 2.5, 0.0, 1.0))
	if _boss_active and warp_velocity < 0.01:
		warp_velocity = 0.0

	# Empress Mona appears smoothly, animates while speaking, then disappears right after speech ends!
	if _empress_active:
		_empress_elapsed += delta
		if _empress_elapsed < _empress_duration:
			_empress_alpha = minf(1.0, _empress_elapsed / 0.24)
			if _empress_elapsed <= _empress_voice_duration:
				_empress_anim_time += delta
		else:
			_empress_fading_out = true
			_empress_alpha = maxf(0.0, _empress_alpha - delta * 4.2)
			if _empress_alpha <= 0.005:
				_empress_alpha = 0.0
				_empress_active = false
				_empress_fading_out = false

	if _rating_active:
		_rating_elapsed += delta
		if _rating_elapsed >= _rating_duration:
			_rating_active = false
			_rating_elapsed = 0.0

	if _get_ready_active:
		_get_ready_elapsed += delta
		if _get_ready_elapsed >= (_get_ready_flash_dur + _get_ready_fade_dur):
			_get_ready_active = false
			_get_ready_elapsed = 0.0

	if _draw_ctrl != null:
		_draw_ctrl.queue_redraw()

func _fmt_int(n: int) -> String:
	var s := str(n)
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0:
			out = "," + out
		out = s[i] + out
		cnt += 1
	return out

func _draw_chamfer_panel(c: Control, rect: Rect2, cut_tl: float, cut_tr: float, cut_br: float, cut_bl: float, fill: Color, border: Color, border_w: float = 2.0) -> void:
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	var max_cut: float = minf(rect.size.x, rect.size.y) * 0.44
	cut_tl = minf(cut_tl, max_cut)
	cut_tr = minf(cut_tr, max_cut)
	cut_br = minf(cut_br, max_cut)
	cut_bl = minf(cut_bl, max_cut)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var pts := PackedVector2Array([
		Vector2(x0 + cut_tl, y0),
		Vector2(x1 - cut_tr, y0),
		Vector2(x1, y0 + cut_tr),
		Vector2(x1, y1 - cut_br),
		Vector2(x1 - cut_br, y1),
		Vector2(x0 + cut_bl, y1),
		Vector2(x0, y1 - cut_bl),
		Vector2(x0, y0 + cut_tl),
	])
	c.draw_colored_polygon(pts, fill)
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	# Outer soft glow stroke
	c.draw_polyline(closed, Color(border.r, border.g, border.b, border.a * 0.28), border_w + 4.0, true)
	# Crisp primary sci-fi border
	c.draw_polyline(closed, border, border_w, true)

	# Subtle horizontal HUD scanlines inside panel
	var scan_col := Color(0.25, 0.72, 0.95, 0.045 * fill.a)
	var y := y0 + 5.0
	while y < y1 - 4.0:
		c.draw_line(Vector2(x0 + 6.0, y), Vector2(x1 - 6.0, y), scan_col, 1.0)
		y += 4.0

func _draw_empress_transmission(c: Control, p_rect: Rect2) -> void:
	var a: float = _empress_alpha
	if a <= 0.005:
		return

	# Clean cool-cyan sci-fi frame matching the reference image (no red lines, no speech text!)
	var unfold: float = clampf(a * 1.15, 0.06, 1.0)
	var speaking_now: bool = (not _empress_fading_out) and _empress_elapsed <= _empress_voice_duration

	var full_h: float = p_rect.size.y
	var cur_h: float = full_h * unfold
	var e_x: float = p_rect.end.x + 14.0
	var e_y: float = p_rect.position.y + (full_h - cur_h) * 0.5
	var e_w: float = 234.0
	var e_rect := Rect2(e_x, e_y, e_w, cur_h)

	var frame_cyan := Color(0.36, 0.78, 0.96, 0.92 * a)
	var e_bg := Color(0.025, 0.085, 0.145, 0.78 * a)
	_draw_chamfer_panel(c, e_rect, 10.0, 14.0, 12.0, 10.0, e_bg, frame_cyan, 2.2)

	# Draw clean animated Empress Mona portrait inside a double-lined cyan bezel
	if unfold > 0.22:
		var pad: float = 6.0
		var img_rect := Rect2(
			e_rect.position.x + pad,
			e_rect.position.y + pad,
			e_rect.size.x - pad * 2.0,
			e_rect.size.y - pad * 2.0
		)
		var tint := Color(1.0, 1.0, 1.0, a)
		if speaking_now and _empress_talking_sheet != null:
			var frame_idx: int = int(floor(_empress_anim_time * EMPRESS_ANIM_FPS)) % EMPRESS_SHEET_FRAMES
			var col_i: int = frame_idx % EMPRESS_SHEET_COLS
			var row_i: int = int(frame_idx / EMPRESS_SHEET_COLS)
			var src_rect := Rect2(
				float(col_i) * EMPRESS_FRAME_W,
				float(row_i) * EMPRESS_FRAME_H,
				EMPRESS_FRAME_W,
				EMPRESS_FRAME_H
			)
			c.draw_texture_rect_region(_empress_talking_sheet, img_rect, src_rect, tint)
		elif _empress_idle_tex != null:
			c.draw_texture_rect(_empress_idle_tex, img_rect, false, tint)

		# Subtle inner cyan hairline border matching reference double-frame
		c.draw_rect(img_rect, Color(0.40, 0.82, 0.98, 0.50 * a), false, 1.4)

		# Crisp thin horizontal cyan holographic scanline across portrait (like reference!)
		var scan_y: float = img_rect.position.y + fmod(Time.get_ticks_msec() * 0.065, maxf(1.0, img_rect.size.y))
		c.draw_line(
			Vector2(img_rect.position.x + 1.0, scan_y),
			Vector2(img_rect.end.x - 1.0, scan_y),
			Color(0.45, 0.90, 1.0, 0.34 * a),
			1.5
		)

func _draw_rating_message(c: Control, w: float, h: float) -> void:
	if not _rating_active or _rating_text.is_empty():
		return
	var fade_in: float = clampf(_rating_elapsed / 0.18, 0.0, 1.0)
	var fade_out: float = clampf((_rating_duration - _rating_elapsed) / 0.28, 0.0, 1.0)
	var alpha: float = minf(fade_in, fade_out)
	if alpha <= 0.008:
		return

	var fnt: Font = _title_font if _title_font != null else _font
	var fsize: int = 58
	var measured_w: float = fnt.get_string_size(_rating_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize).x
	var max_text_w: float = w * 0.55
	if measured_w > max_text_w and measured_w > 1.0:
		fsize = maxi(36, int(floor(float(fsize) * (max_text_w / measured_w))))
		measured_w = fnt.get_string_size(_rating_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize).x

	var baseline_y: float = h * 0.355
	var center_y: float = baseline_y - float(fsize) * 0.34
	var pulse: float = 0.90 + 0.10 * sin(_rating_elapsed * TAU * 2.2)
	var flare_half_w: float = minf(w * 0.42, maxf(320.0, measured_w * 0.58 + 54.0)) * pulse

	# Horizontal lightspeed lens-flare bar behind lettering extending past both ends
	c.draw_line(
		Vector2(w * 0.5 - flare_half_w, center_y),
		Vector2(w * 0.5 + flare_half_w, center_y),
		Color(_rating_accent.r, _rating_accent.g, _rating_accent.b, 0.22 * alpha),
		20.0
	)
	c.draw_line(
		Vector2(w * 0.5 - flare_half_w * 0.86, center_y),
		Vector2(w * 0.5 + flare_half_w * 0.86, center_y),
		Color(minf(1.0, _rating_accent.r + 0.55), minf(1.0, _rating_accent.g + 0.55), minf(1.0, _rating_accent.b + 0.55), 0.38 * alpha),
		3.0
	)

	# Sleek top/bottom framing rails + concise sector transition tag
	var rail_w: float = minf(w * 0.32, maxf(250.0, measured_w * 0.48))
	var rail_col := Color(_rating_accent.r, _rating_accent.g, _rating_accent.b, 0.72 * alpha)
	c.draw_line(Vector2(w * 0.5 - rail_w, center_y - 44.0), Vector2(w * 0.5 + rail_w, center_y - 44.0), rail_col, 2.0)
	c.draw_line(Vector2(w * 0.5 - rail_w, center_y + 44.0), Vector2(w * 0.5 + rail_w, center_y + 44.0), rail_col, 2.0)

	if not _rating_subtext.is_empty():
		var sub_pos := Vector2(0.0, center_y - 54.0)
		c.draw_string_outline(_font, sub_pos, _rating_subtext, HORIZONTAL_ALIGNMENT_CENTER, w, 14, 5, Color(0.02, 0.06, 0.14, 0.90 * alpha))
		c.draw_string(_font, sub_pos, _rating_subtext, HORIZONTAL_ALIGNMENT_CENTER, w, 14, Color(minf(1.0, _rating_accent.r + 0.40), minf(1.0, _rating_accent.g + 0.40), minf(1.0, _rating_accent.b + 0.40), 0.95 * alpha))

	# Multi-pass metallic beveled chrome typography matching OPERATION WARPSPEED & GET READY!
	var pos := Vector2(0.0, baseline_y)
	c.draw_string_outline(fnt, pos, _rating_text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, 22, Color(_rating_accent.r, _rating_accent.g, _rating_accent.b, 0.36 * alpha))
	c.draw_string_outline(fnt, pos, _rating_text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, 11, Color(0.03, 0.08, 0.18, 0.96 * alpha))
	c.draw_string(fnt, pos + Vector2(0.0, 3.0), _rating_text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, Color(0.38, 0.52, 0.66, 0.95 * alpha))
	c.draw_string(fnt, pos, _rating_text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, Color(0.90, 0.95, 1.0, 0.98 * alpha))
	c.draw_string(fnt, pos + Vector2(0.0, -2.0), _rating_text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, Color(1.0, 1.0, 1.0, 0.84 * alpha))

func _draw_get_ready(c: Control, w: float, h: float) -> void:
	if not _get_ready_active:
		return
	var alpha: float = 1.0
	var flare_boost: float = 1.0
	if _get_ready_elapsed < _get_ready_flash_dur:
		# Crisp rhythmic flashing letters for 3.0 seconds!
		var wave: float = 0.5 + 0.5 * cos(_get_ready_elapsed * TAU * 2.5)
		alpha = 0.14 + 0.86 * pow(wave, 0.75)
		flare_boost = 0.45 + 0.55 * wave
	else:
		# Smooth fade away once the 3-second flash finishes
		var ft: float = clampf((_get_ready_elapsed - _get_ready_flash_dur) / maxf(0.05, _get_ready_fade_dur), 0.0, 1.0)
		alpha = pow(1.0 - ft, 1.45)
		flare_boost = alpha

	if alpha <= 0.008:
		return

	var text := "GET READY!"
	var fnt: Font = _title_font if _title_font != null else _font
	var fsize: int = 78
	var baseline_y: float = h * 0.355
	var center_y: float = baseline_y - float(fsize) * 0.34
	var flare_half_w: float = minf(w * 0.40, 410.0) * (0.75 + 0.25 * flare_boost)

	# Horizontal electric-cyan lightspeed lens-flare bar behind lettering (matches OPERATION WARPSPEED logo!)
	c.draw_line(
		Vector2(w * 0.5 - flare_half_w, center_y),
		Vector2(w * 0.5 + flare_half_w, center_y),
		Color(0.22, 0.84, 1.0, 0.24 * alpha),
		20.0
	)
	c.draw_line(
		Vector2(w * 0.5 - flare_half_w * 0.82, center_y),
		Vector2(w * 0.5 + flare_half_w * 0.82, center_y),
		Color(0.75, 0.97, 1.0, 0.55 * alpha),
		4.0
	)
	# Sleek top/bottom horizontal sci-fi framing rails
	var rail_w: float = 290.0
	var rail_col := Color(0.36, 0.86, 1.0, 0.65 * alpha)
	c.draw_line(Vector2(w * 0.5 - rail_w, center_y - 54.0), Vector2(w * 0.5 + rail_w, center_y - 54.0), rail_col, 2.0)
	c.draw_line(Vector2(w * 0.5 - rail_w, center_y + 54.0), Vector2(w * 0.5 + rail_w, center_y + 54.0), rail_col, 2.0)

	# Multi-pass metallic beveled chrome + electric-cyan glow typography matching OPERATION WARPSPEED!
	var pos := Vector2(0.0, baseline_y)
	c.draw_string_outline(fnt, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, 24, Color(0.14, 0.78, 1.0, 0.34 * alpha))
	c.draw_string_outline(fnt, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, 12, Color(0.02, 0.11, 0.24, 0.96 * alpha))
	# Lower metallic steel bevel depth
	c.draw_string(fnt, pos + Vector2(0.0, 3.0), text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, Color(0.38, 0.54, 0.68, 0.95 * alpha))
	# Primary brushed silver-ice metallic body
	c.draw_string(fnt, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, Color(0.84, 0.93, 1.0, 0.98 * alpha))
	# Crisp upper chrome specular gleam
	c.draw_string(fnt, pos + Vector2(0.0, -2.0), text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, Color(1.0, 1.0, 1.0, 0.82 * alpha))

func _on_hud_draw() -> void:
	var c := _draw_ctrl
	var sz := c.size
	var w := sz.x
	var h := sz.y
	var cyan := Color(0.32, 0.80, 0.98, 0.92)
	var cyan_soft := Color(0.24, 0.72, 0.94, 0.55)
	var panel_bg := Color(0.025, 0.085, 0.145, 0.78)
	var text_white := Color(0.92, 0.97, 1.0, 0.98)

	# =====================================================================
	# 1. SLEEK SOFT DAMAGE / SHIELD EDGE VIGNETTE
	# =====================================================================
	if _hit_flash > 0.01:
		for ring in range(5):
			var inset := float(ring) * 10.0
			var a := _hit_flash * 0.24 * (1.0 - float(ring) / 5.0)
			c.draw_rect(Rect2(inset, inset, w - inset * 2.0, h - inset * 2.0), Color(1.0, 0.14, 0.06, a), false, 10.0)
	if _shield_flash > 0.01:
		c.draw_rect(Rect2(4.0, 4.0, w - 8.0, h - 8.0), Color(0.18, 0.78, 1.0, _shield_flash * 0.28), false, 6.0)
	if _heal_flash > 0.01:
		for ring in range(4):
			var inset := float(ring) * 9.0
			var a := _heal_flash * 0.22 * (1.0 - float(ring) / 4.0)
			c.draw_rect(Rect2(inset, inset, w - inset * 2.0, h - inset * 2.0), Color(0.16, 1.0, 0.46, a), false, 9.0)
	if _one_up_flash > 0.01:
		for ring in range(4):
			var inset := float(ring) * 10.0
			var a := _one_up_flash * 0.26 * (1.0 - float(ring) / 4.0)
			c.draw_rect(Rect2(inset, inset, w - inset * 2.0, h - inset * 2.0), Color(1.0, 0.84, 0.24, a), false, 10.0)
	if _powerup_flash > 0.01:
		for ring in range(3):
			var inset := float(ring) * 9.0
			var a := _powerup_flash * 0.22 * (1.0 - float(ring) / 3.0)
			c.draw_rect(Rect2(inset, inset, w - inset * 2.0, h - inset * 2.0), Color(_powerup_flash_col.r, _powerup_flash_col.g, _powerup_flash_col.b, a), false, 9.0)
	if _cannon_flash > 0.01:
		for ring in range(4):
			var inset := float(ring) * 9.0
			var a := _cannon_flash * 0.26 * (1.0 - float(ring) / 4.0)
			c.draw_rect(Rect2(inset, inset, w - inset * 2.0, h - inset * 2.0), Color(_cannon_flash_col.r, _cannon_flash_col.g, _cannon_flash_col.b, a), false, 10.0)

	# =====================================================================
	# 2. TOP-LEFT PANEL: PILOT COMMANDER VANCE (Matches Screenshot!)
	# =====================================================================
	var p_rect := Rect2(24.0, 22.0, 232.0, 200.0)
	_draw_chamfer_panel(c, p_rect, 10.0, 18.0, 14.0, 8.0, panel_bg, cyan, 2.0)

	if _pilot_tex != null:
		var img_rect := Rect2(p_rect.position.x + 10.0, p_rect.position.y + 10.0, p_rect.size.x - 20.0, 148.0)
		c.draw_texture_rect(_pilot_tex, img_rect, false)
		c.draw_rect(img_rect, Color(0.32, 0.80, 0.98, 0.45), false, 1.5)

	# Dark nameplate footer band
	var foot_rect := Rect2(p_rect.position.x + 10.0, p_rect.position.y + 160.0, p_rect.size.x - 20.0, 30.0)
	c.draw_rect(foot_rect, Color(0.02, 0.06, 0.11, 0.88))
	c.draw_string(_font, Vector2(foot_rect.position.x + 8.0, foot_rect.position.y + 20.0), "PILOT: COMMANDER VANCE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, text_white)

	# =====================================================================
	# 2B. EMPRESS MONA CLEAN CYAN PORTRAIT (Right next to Player Avatar!)
	# =====================================================================
	if is_empress_visible():
		_draw_empress_transmission(c, p_rect)

	# =====================================================================
	# 3. TOP-RIGHT PANEL: HEALTH & XP BARS (Matches Screenshot!)
	# =====================================================================
	var s_rect := Rect2(w - 278.0, 22.0, 254.0, 126.0)
	_draw_chamfer_panel(c, s_rect, 18.0, 10.0, 14.0, 10.0, panel_bg, cyan, 2.0)

	var sx := s_rect.position.x + 16.0
	var sy := s_rect.position.y + 22.0
	var bar_w := s_rect.size.x - 32.0

	var hp_ratio := clampf(float(hp) / float(max(1, max_hp)), 0.0, 1.0)
	var hp_pct := int(round(hp_ratio * 100.0))
	c.draw_string(_font, Vector2(sx, sy), "HEALTH", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.55, 0.96, 0.45, 0.98))
	var hbar := Rect2(sx, sy + 6.0, bar_w, 16.0)
	c.draw_rect(hbar, Color(0.05, 0.12, 0.18, 0.92))
	var fill_w := bar_w * hp_ratio
	if fill_w > 1.0:
		var segs := 24
		var seg_w := bar_w / float(segs)
		for i in range(segs):
			if i * seg_w >= fill_w:
				break
			var t := float(i) / float(segs - 1)
			var col_seg := Color(0.28, 0.88, 0.26).lerp(Color(0.95, 0.85, 0.18), clampf(t * 1.4, 0.0, 1.0))
			if t > 0.78:
				col_seg = col_seg.lerp(Color(0.95, 0.24, 0.16), (t - 0.78) / 0.22)
			if hp_ratio < 0.30:
				col_seg = Color(1.0, 0.22, 0.14)
			var dw := minf(seg_w - 1.0, fill_w - i * seg_w)
			c.draw_rect(Rect2(sx + i * seg_w, hbar.position.y + 2.0, maxf(1.0, dw), hbar.size.y - 4.0), col_seg)
	c.draw_rect(hbar, Color(0.45, 0.86, 0.98, 0.65), false, 1.2)
	c.draw_string(_font, Vector2(sx, sy + 37.0), "HP: %s / %s (%d%%)" % [_fmt_int(hp), _fmt_int(max_hp), hp_pct], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, text_white)

	var xy := sy + 56.0
	var od_ratio := clampf(overdrive_charge / 100.0, 0.0, 1.0)
	var od_ready: bool = overdrive_charge >= 100.0
	var od_pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
	var od_label := "OVERDRIVE READY [RMB / E]" if od_ready else "MISSILE OVERDRIVE"
	var od_label_col := Color(1.0, 0.88, 0.28, 0.98) if od_ready else Color(0.45, 0.92, 1.0, 0.98)
	c.draw_string(_font, Vector2(sx, xy), od_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, od_label_col)
	var xbar := Rect2(sx, xy + 6.0, bar_w, 13.0)
	c.draw_rect(xbar, Color(0.05, 0.12, 0.18, 0.92))
	if od_ratio > 0.005:
		var bar_col := Color(0.24, 0.86, 1.0, 0.96)
		if od_ready:
			bar_col = Color(1.0, 0.78, 0.18, 0.96).lerp(Color(0.55, 0.98, 1.0, 1.0), od_pulse * 0.55)
		c.draw_rect(Rect2(xbar.position.x + 1.5, xbar.position.y + 2.0, (bar_w - 3.0) * od_ratio, xbar.size.y - 4.0), bar_col)
		c.draw_rect(Rect2(xbar.position.x + 1.5, xbar.position.y + 2.0, (bar_w - 3.0) * od_ratio, 3.0), Color(0.90, 0.98, 1.0, 0.85))
	c.draw_rect(xbar, Color(1.0, 0.86, 0.30, 0.92) if od_ready else Color(0.45, 0.86, 0.98, 0.65), false, 1.4 if od_ready else 1.2)
	c.draw_string(_font, Vector2(sx, xy + 33.0), "SCORE: %s" % _fmt_int(score), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, text_white)
	if combo > 1:
		c.draw_string(_font, Vector2(s_rect.end.x - 116.0, xy + 33.0), "COMBO x%d" % combo, HORIZONTAL_ALIGNMENT_RIGHT, 100.0, 12, Color(1.0, 0.84, 0.26, 1.0))
	elif last_score_gain > 0:
		c.draw_string(_font, Vector2(s_rect.end.x - 116.0, xy + 33.0), "+%s" % _fmt_int(last_score_gain), HORIZONTAL_ALIGNMENT_RIGHT, 100.0, 11, Color(0.68, 0.92, 1.0, 0.90))

	# Compact Mission Kill Counter below Top-Right Status Panel
	var prog_rect := Rect2(s_rect.position.x, s_rect.end.y + 8.0, s_rect.size.x, 28.0)
	var prog_border := Color(1.0, 0.36, 0.24, 0.90) if _boss_active else Color(0.32, 0.80, 0.98, 0.72)
	_draw_chamfer_panel(c, prog_rect, 8.0, 8.0, 8.0, 8.0, panel_bg, prog_border, 1.5)
	var prog_txt: String
	var prog_col: Color
	if _level_complete:
		prog_txt = "LEVEL %02d SECTOR SECURED" % current_level
		prog_col = Color(0.45, 0.98, 0.62, 0.98)
	elif _boss_active:
		prog_txt = "BOSS ENGAGED  //  %d / %d HITS" % [maxi(0, _boss_max_hits - _boss_hits_taken), _boss_max_hits]
		prog_col = Color(1.0, 0.56, 0.42, 0.98)
	elif current_level == 2:
		prog_txt = "LVL 02 MANTIS: %d / %d" % [mini(level_kills, _kills_for_boss), _kills_for_boss]
		prog_col = Color(0.88, 0.66, 1.0, 0.98)
	else:
		prog_txt = "HOSTILES DESTROYED: %d / %d" % [mini(level_kills, _kills_for_boss), _kills_for_boss]
		prog_col = Color(0.76, 0.94, 1.0, 0.95)
	c.draw_string(_font, Vector2(prog_rect.position.x + 14.0, prog_rect.position.y + 18.0), prog_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, prog_col)

	# =====================================================================
	# 3B. TOP-CENTER END BOSS HEALTH BAR (500 Hits Lvl 01 | 625 Hits Lvl 02!)
	# =====================================================================
	if _boss_active and not _game_over and not _level_complete:
		var bw: float = 446.0
		var b_rect := Rect2(w * 0.5 - bw * 0.5, 20.0, bw, 56.0)
		var is_l2_boss: bool = (_boss_variant == "astraea")
		var boss_border := Color(0.96, 0.28, 0.72, 0.94) if is_l2_boss else Color(0.95, 0.30, 0.26, 0.92)
		var boss_bg := Color(0.03, 0.06, 0.10, 0.88) if is_l2_boss else Color(0.04, 0.04, 0.09, 0.86)
		_draw_chamfer_panel(c, b_rect, 12.0, 12.0, 10.0, 10.0, boss_bg, boss_border, 2.0)
		var hits_left: int = maxi(0, _boss_max_hits - _boss_hits_taken)
		var phase_tag: String = "PHASE I" if _boss_phase == 1 else ("PHASE II" if _boss_phase == 2 else "PHASE III")
		var title_col := Color(0.62, 0.98, 0.94, 0.98) if is_l2_boss else Color(1.0, 0.68, 0.58, 0.98)
		c.draw_string(_font, Vector2(b_rect.position.x + 14.0, b_rect.position.y + 19.0), "BOSS // %s  [%s]" % [_boss_name, phase_tag], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, title_col)
		c.draw_string(_font, Vector2(b_rect.end.x - 116.0, b_rect.position.y + 19.0), "%d / %d HITS" % [hits_left, _boss_max_hits], HORIZONTAL_ALIGNMENT_RIGHT, 102.0, 12, text_white)
		var bbar := Rect2(b_rect.position.x + 14.0, b_rect.position.y + 28.0, bw - 28.0, 16.0)
		c.draw_rect(bbar, Color(0.06, 0.04, 0.10, 0.92))
		var bratio: float = clampf(float(hits_left) / float(maxi(1, _boss_max_hits)), 0.0, 1.0)
		if bratio > 0.001:
			var bfill_w: float = (bbar.size.x - 2.0) * bratio
			var bcol: Color
			var bspec: Color
			if is_l2_boss:
				bcol = Color(0.98, 0.18, 0.64).lerp(Color(0.22, 0.88, 0.84), bratio * 0.55)
				bspec = Color(1.0, 0.76, 0.92, 0.70)
			else:
				bcol = Color(0.96, 0.18, 0.14).lerp(Color(0.56, 0.32, 1.0), bratio * 0.45)
				bspec = Color(1.0, 0.72, 0.62, 0.65)
			c.draw_rect(Rect2(bbar.position.x + 1.0, bbar.position.y + 2.0, bfill_w, bbar.size.y - 4.0), bcol)
			c.draw_rect(Rect2(bbar.position.x + 1.0, bbar.position.y + 2.0, bfill_w, 3.0), bspec)
		# Draw hull explosion milestone notch ticks (every 100 hits Lvl 01 | every 125 hits Lvl 02!)
		for m in range(1, 5):
			var tx: float = bbar.position.x + bbar.size.x * (float(m) / 5.0)
			c.draw_line(Vector2(tx, bbar.position.y), Vector2(tx, bbar.end.y), Color(1.0, 0.85, 0.45, 0.85), 1.5)
		c.draw_rect(bbar, Color(0.98, 0.48, 0.82, 0.78) if is_l2_boss else Color(1.0, 0.48, 0.38, 0.75), false, 1.2)

	# Level Intro Sector Arrival Banner (e.g., LEVEL 02 // MANTIS VEIL SECTOR)
	if _level_intro_timer > 0.01 and not _game_over and not _level_complete:
		var la_i: float = clampf(minf(_level_intro_timer, 3.2 - _level_intro_timer + 0.35) * 1.6, 0.0, 1.0)
		var lr := Rect2(w * 0.5 - 265.0, 86.0, 530.0, 62.0)
		var l_col := Color(0.78, 0.38, 1.0, 0.95 * la_i) if current_level >= 2 else Color(0.32, 0.86, 1.0, 0.95 * la_i)
		_draw_chamfer_panel(c, lr, 12.0, 12.0, 12.0, 12.0, Color(0.06, 0.02, 0.12, 0.86 * la_i), l_col, 2.0)
		c.draw_string(_font, Vector2(lr.position.x + 16.0, lr.position.y + 27.0), _level_intro_title, HORIZONTAL_ALIGNMENT_CENTER, lr.size.x - 32.0, 18, Color(0.95, 0.88, 1.0, la_i))
		c.draw_string(_font, Vector2(lr.position.x + 16.0, lr.position.y + 49.0), _level_intro_sub, HORIZONTAL_ALIGNMENT_CENTER, lr.size.x - 32.0, 12, Color(1.0, 0.78, 0.40, la_i))

	# Boss Arrival / Phase Transition Flash Banner
	if _boss_warning_timer > 0.01 and not _game_over and not _level_complete:
		var wp: float = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.018)
		var wa: float = clampf(_boss_warning_timer, 0.0, 1.0) * wp
		var w_rect := Rect2(w * 0.5 - 235.0, 92.0, 470.0, 38.0)
		_draw_chamfer_panel(c, w_rect, 10.0, 10.0, 10.0, 10.0, Color(0.14, 0.02, 0.03, 0.82 * wa), Color(1.0, 0.24, 0.16, 0.95 * wa), 2.0)
		c.draw_string(_font, Vector2(w_rect.position.x + 28.0, w_rect.position.y + 24.0), _boss_banner_text, HORIZONTAL_ALIGNMENT_CENTER, w_rect.size.x - 56.0, 14, Color(1.0, 0.82, 0.76, wa))

	# =====================================================================
	# 4. BOTTOM-LEFT PANEL: EQUIPPED CANNON (MK-V Pulse | MK-VII Pink Beam | MK-IX Minigun!)
	# =====================================================================
	var is_pink_cannon: bool = (equipped_cannon == "pink_beam")
	var is_minigun_cannon: bool = (equipped_cannon == "minigun")
	var c_rect := Rect2(24.0, h - 186.0, 268.0, 162.0)
	var tab_pts := PackedVector2Array([
		Vector2(c_rect.position.x + 8.0, c_rect.position.y - 20.0),
		Vector2(c_rect.position.x + 148.0, c_rect.position.y - 20.0),
		Vector2(c_rect.position.x + 164.0, c_rect.position.y),
		Vector2(c_rect.position.x + 8.0, c_rect.position.y),
	])
	var tab_col := Color(1.0, 0.56, 0.86, 0.96) if is_pink_cannon else (Color(1.0, 0.72, 0.24, 0.96) if is_minigun_cannon else Color(0.48, 0.78, 0.88, 0.92))
	var c_border := Color(1.0, 0.44, 0.82, 0.96) if is_pink_cannon else (Color(1.0, 0.60, 0.16, 0.96) if is_minigun_cannon else cyan)
	var c_bg := Color(0.08, 0.03, 0.11, 0.82) if is_pink_cannon else (Color(0.10, 0.055, 0.02, 0.84) if is_minigun_cannon else panel_bg)
	var tab_txt_col := Color(0.10, 0.02, 0.08, 1.0) if is_pink_cannon else (Color(0.14, 0.06, 0.01, 1.0) if is_minigun_cannon else Color(0.03, 0.08, 0.14, 1.0))
	c.draw_colored_polygon(tab_pts, tab_col)
	c.draw_string(_font, Vector2(c_rect.position.x + 16.0, c_rect.position.y - 5.0), "EQUIPPED CANNON", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tab_txt_col)

	_draw_chamfer_panel(c, c_rect, 4.0, 18.0, 10.0, 12.0, c_bg, c_border, 2.2 if (is_pink_cannon or is_minigun_cannon) else 2.0)
	var cannon_title: String
	var title_col_c: Color
	if is_pink_cannon:
		cannon_title = "PRISM PINK BEAM CANNON [MK-VII]"
		title_col_c = Color(1.0, 0.86, 0.96, 1.0)
	elif is_minigun_cannon:
		cannon_title = "VULCAN ROTARY MINIGUN [MK-IX]"
		title_col_c = Color(1.0, 0.90, 0.68, 1.0)
	else:
		cannon_title = "HEAVY PHOTON PULSE CANNON [MK-V]"
		title_col_c = text_white
	c.draw_string(_font, Vector2(c_rect.position.x + 14.0, c_rect.position.y + 22.0), cannon_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, title_col_c)

	var cimg := Rect2(c_rect.position.x + 18.0, c_rect.position.y + 32.0, c_rect.size.x - 36.0, 74.0)
	if is_pink_cannon and _cannon_pink_tex != null:
		c.draw_texture_rect(_cannon_pink_tex, cimg, false)
		c.draw_rect(cimg, Color(1.0, 0.50, 0.84, 0.45), false, 1.2)
	elif is_minigun_cannon and _cannon_minigun_tex != null:
		c.draw_texture_rect(_cannon_minigun_tex, cimg, false)
		c.draw_rect(cimg, Color(1.0, 0.66, 0.22, 0.48), false, 1.2)
	elif _cannon_tex != null:
		var fallback_tint := Color(1.0, 0.62, 0.88, 1.0) if is_pink_cannon else (Color(1.0, 0.78, 0.42, 1.0) if is_minigun_cannon else Color.WHITE)
		c.draw_texture_rect(_cannon_tex, cimg, false, fallback_tint)

	var cy := c_rect.position.y + 126.0
	var ammo_txt: String
	var ammo_col: Color
	if is_pink_cannon and pink_beam_merged:
		ammo_txt = "DNA HELIX SUPER-BEAM! (2.2x PWR)"
		ammo_col = Color(1.0, 0.92, 0.56, 1.0)
	elif is_pink_cannon:
		ammo_txt = "SOLID PINK BEAM / CHARGE: %d%%" % int(round(weapon_charge))
		ammo_col = Color(1.0, 0.80, 0.94, 0.96)
	elif is_minigun_cannon:
		ammo_txt = "RAPID ROTARY FIRE / CHARGE: %d%%" % int(round(weapon_charge))
		ammo_col = Color(1.0, 0.86, 0.58, 0.98)
	else:
		ammo_txt = "AMMO: UNLIMITED / CHARGE: %d%%" % int(round(weapon_charge))
		ammo_col = Color(0.84, 0.94, 1.0, 0.95)
	c.draw_string(_font, Vector2(c_rect.position.x + 14.0, cy), ammo_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ammo_col)

	var hy := cy + 20.0
	var heat_label := "OVERHEAT!" if overheated else "HEAT:"
	var heat_col := Color(1.0, 0.25, 0.14) if overheated else (Color(1.0, 0.62, 0.88) if is_pink_cannon else Color(1.0, 0.78, 0.38))
	c.draw_string(_font, Vector2(c_rect.position.x + 14.0, hy), heat_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, heat_col)
	var pip_x := c_rect.position.x + (86.0 if overheated else 58.0)
	var total_pips := 16
	var lit_pips := int(round((weapon_heat / 100.0) * float(total_pips)))
	for i in range(total_pips):
		var px := pip_x + i * 7.0
		var is_lit := i < lit_pips
		var pcol := Color(0.28, 0.36, 0.44, 0.55)
		if is_lit:
			if is_pink_cannon:
				pcol = Color(1.0, 0.54, 0.88).lerp(Color(1.0, 0.14, 0.46), float(i) / float(total_pips))
			elif is_minigun_cannon:
				pcol = Color(1.0, 0.82, 0.22).lerp(Color(1.0, 0.24, 0.06), float(i) / float(total_pips))
			else:
				pcol = Color(1.0, 0.58, 0.14).lerp(Color(1.0, 0.18, 0.08), float(i) / float(total_pips))
		c.draw_rect(Rect2(px, hy - 10.0, 4.0, 11.0), pcol)
	c.draw_string(_font, Vector2(pip_x + total_pips * 7.0 + 8.0, hy), "%d%%" % int(round(weapon_heat)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, heat_col)

	# Active Combat Power-Up Buff Countdown Bars above Bottom-Left Cannon Panel
	var buff_y: float = c_rect.position.y - 54.0
	if rapid_fire_timer > 0.05:
		var bf_rect := Rect2(c_rect.position.x, buff_y, 240.0, 26.0)
		_draw_chamfer_panel(c, bf_rect, 6.0, 10.0, 6.0, 6.0, Color(0.02, 0.10, 0.18, 0.84), Color(0.24, 0.94, 1.0, 0.95), 1.6)
		c.draw_string(_font, Vector2(bf_rect.position.x + 10.0, bf_rect.position.y + 17.0), "OVERCLOCK  //  %.1fs" % rapid_fire_timer, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.98, 1.0))
		buff_y -= 32.0
	if shield_boost_timer > 0.05:
		var sb_rect := Rect2(c_rect.position.x, buff_y, 240.0, 26.0)
		_draw_chamfer_panel(c, sb_rect, 6.0, 10.0, 6.0, 6.0, Color(0.07, 0.04, 0.18, 0.84), Color(0.65, 0.45, 1.0, 0.95), 1.6)
		c.draw_string(_font, Vector2(sb_rect.position.x + 10.0, sb_rect.position.y + 17.0), "SHIELD+  //  %.1fs" % shield_boost_timer, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.82, 0.70, 1.0))

	# =====================================================================
	# 4B. BOTTOM-RIGHT PANEL: PLAYER LIVES (Top-Down Starfighter Icons!)
	# =====================================================================
	var max_vis_icons: int = 5
	var shown_icons: int = mini(lives, max_vis_icons) if lives <= max_vis_icons else (max_vis_icons - 1)
	var extra_overflow: int = maxi(0, lives - shown_icons) if lives > max_vis_icons else 0
	var icon_sz: float = 48.0
	var icon_gap: float = 6.0
	var icons_row_w: float = float(maxi(2, shown_icons)) * icon_sz + float(maxi(1, shown_icons - 1)) * icon_gap
	if extra_overflow > 0:
		icons_row_w += 42.0
	var lv_w: float = maxf(184.0, icons_row_w + 28.0)
	var lv_h: float = 92.0
	var lv_rect := Rect2(w - 24.0 - lv_w, h - 24.0 - lv_h, lv_w, lv_h)
	var lv_border: Color = cyan.lerp(Color(1.0, 0.86, 0.28, 1.0), clampf(_one_up_flash, 0.0, 1.0))
	_draw_chamfer_panel(c, lv_rect, 16.0, 8.0, 10.0, 12.0, panel_bg, lv_border, 2.0)

	c.draw_string(_font, Vector2(lv_rect.position.x + 14.0, lv_rect.position.y + 21.0), "LIVES", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.92, 1.0, 0.98))
	var lv_cnt_col := Color(1.0, 0.88, 0.34, 1.0) if _one_up_flash > 0.05 else text_white
	c.draw_string(_font, Vector2(lv_rect.end.x - 62.0, lv_rect.position.y + 21.0), "x%d" % lives, HORIZONTAL_ALIGNMENT_RIGHT, 48.0, 13, lv_cnt_col)

	var divider_y: float = lv_rect.position.y + 28.0
	c.draw_line(Vector2(lv_rect.position.x + 12.0, divider_y), Vector2(lv_rect.end.x - 12.0, divider_y), Color(0.32, 0.80, 0.98, 0.35), 1.0)

	if lives <= 0:
		c.draw_string(_font, Vector2(lv_rect.position.x + 14.0, lv_rect.position.y + 64.0), "NO SHIPS LEFT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.38, 0.28, 0.92))
	else:
		var total_w: float = float(shown_icons) * icon_sz + float(maxi(0, shown_icons - 1)) * icon_gap + (42.0 if extra_overflow > 0 else 0.0)
		var start_x: float = lv_rect.position.x + (lv_rect.size.x - total_w) * 0.5
		var icon_y: float = lv_rect.position.y + 34.0
		for i in range(shown_icons):
			var ix: float = start_x + float(i) * (icon_sz + icon_gap)
			var dst := Rect2(ix, icon_y, icon_sz, icon_sz)
			if _life_icon_tex != null:
				c.draw_texture_rect(_life_icon_tex, dst, false)
			else:
				# Crisp vector fallback top-down fighter silhouette
				var cx: float = ix + icon_sz * 0.5
				var pts := PackedVector2Array([
					Vector2(cx, icon_y + 4.0),
					Vector2(cx + 16.0, icon_y + 36.0),
					Vector2(cx + 5.0, icon_y + 32.0),
					Vector2(cx, icon_y + 40.0),
					Vector2(cx - 5.0, icon_y + 32.0),
					Vector2(cx - 16.0, icon_y + 36.0),
				])
				c.draw_colored_polygon(pts, Color(0.55, 0.88, 1.0, 0.95))
			# Subtle cyan holographic bay tick beneath each reserve starfighter icon
			c.draw_line(Vector2(ix + 10.0, icon_y + icon_sz + 3.0), Vector2(ix + icon_sz - 10.0, icon_y + icon_sz + 3.0), Color(0.32, 0.84, 1.0, 0.48), 1.5)
		if extra_overflow > 0:
			var ox: float = start_x + float(shown_icons) * (icon_sz + icon_gap) + 4.0
			c.draw_string(_font, Vector2(ox, icon_y + 30.0), "+%d" % extra_overflow, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.86, 0.34, 0.98))

	# =====================================================================
	# 5. CENTER CURVED TACTICAL BRACKETS, WARP VELOCITY, SHIELD & CROSSHAIR!
	# =====================================================================
	var center := Vector2(w * 0.5, h * 0.47)
	var arc_r := minf(w, h) * 0.235

	c.draw_arc(center, arc_r, deg_to_rad(132.0), deg_to_rad(228.0), 40, cyan_soft, 3.5, true)
	c.draw_arc(center, arc_r + 7.0, deg_to_rad(145.0), deg_to_rad(215.0), 32, Color(0.32, 0.80, 0.98, 0.28), 1.5, true)
	var l_tick := center + Vector2(-arc_r, 0.0)
	c.draw_line(l_tick, l_tick + Vector2(-18.0, 0.0), cyan, 2.0)
	c.draw_string(_font, l_tick + Vector2(-162.0, -4.0), "WARP VELOCITY: %.2fc" % warp_velocity, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, text_white)
	var warp_sub: String = "(LIGHT SPEED)"
	if warp_velocity < 0.05:
		warp_sub = "(SUB-LIGHT)"
	elif warp_velocity < 0.95:
		warp_sub = "(DECELERATING)"
	c.draw_string(_font, l_tick + Vector2(-132.0, 14.0), warp_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.68, 0.88, 1.0, 0.92))

	c.draw_arc(center, arc_r, deg_to_rad(-48.0), deg_to_rad(48.0), 40, cyan_soft, 3.5, true)
	c.draw_arc(center, arc_r + 7.0, deg_to_rad(-35.0), deg_to_rad(35.0), 32, Color(0.32, 0.80, 0.98, 0.28), 1.5, true)
	var r_tick := center + Vector2(arc_r, 0.0)
	c.draw_line(r_tick, r_tick + Vector2(22.0, 0.0), cyan, 2.0)
	var sh_col := Color(0.75, 0.62, 1.0) if shield_boost_timer > 0.05 else (text_white if shield > 35.0 else Color(1.0, 0.42, 0.24))
	c.draw_string(_font, center + Vector2(arc_r * 0.78, arc_r * 0.78), "SHIELD: %d%%" % int(round(shield)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, sh_col)

	# Barrel Roll readiness indicator directly beneath SHIELD readout
	var roll_pos := center + Vector2(arc_r * 0.78, arc_r * 0.78 + 18.0)
	if roll_cd_ratio <= 0.01:
		c.draw_string(_font, roll_pos, "ROLL [SHIFT]: READY", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.45, 0.96, 1.0, 0.92))
	else:
		var rbw: float = 96.0
		c.draw_rect(Rect2(roll_pos.x, roll_pos.y - 8.0, rbw, 7.0), Color(0.05, 0.12, 0.18, 0.85))
		c.draw_rect(Rect2(roll_pos.x + 1.0, roll_pos.y - 7.0, (rbw - 2.0) * (1.0 - roll_cd_ratio), 5.0), Color(0.32, 0.80, 1.0, 0.85))
		c.draw_rect(Rect2(roll_pos.x, roll_pos.y - 8.0, rbw, 7.0), Color(0.32, 0.80, 0.98, 0.55), false, 1.0)

	# Off-center incoming enemy projectile red directional warning chevrons along tactical arc
	for ang: float in _incoming_angles:
		var warn_r: float = arc_r + 16.0
		var tip := center + Vector2(cos(ang), sin(ang)) * (warn_r + 10.0)
		var base_c := center + Vector2(cos(ang), sin(ang)) * warn_r
		var perp := Vector2(-sin(ang), cos(ang)) * 6.5
		var wpts := PackedVector2Array([tip, base_c + perp, base_c - perp])
		c.draw_colored_polygon(wpts, Color(1.0, 0.24, 0.14, 0.78))

	# Compact world-projected health bars over damaged enemies
	for eb: Dictionary in _enemy_hp_bars:
		var ep: Vector2 = eb["pos"] as Vector2
		var ratio: float = clampf(float(eb["ratio"]), 0.0, 1.0)
		var bw_e: float = 42.0 if bool(eb.get("heavy", false)) else 30.0
		var br := Rect2(ep.x - bw_e * 0.5, ep.y - 24.0, bw_e, 5.0)
		c.draw_rect(br, Color(0.04, 0.08, 0.12, 0.85))
		var e_col := Color(0.96, 0.28, 0.16).lerp(Color(1.0, 0.82, 0.22), ratio)
		c.draw_rect(Rect2(br.position.x + 1.0, br.position.y + 1.0, (bw_e - 2.0) * ratio, 3.0), e_col)

	var rcol := Color(1.0, 0.62, 0.22, 0.96) if has_lock else Color(0.55, 0.92, 1.0, 0.92)
	if overheated:
		rcol = Color(1.0, 0.26, 0.16, 0.95)
	c.draw_arc(reticle_pos, 18.0, 0.0, TAU, 32, rcol, 2.0, true)
	c.draw_arc(reticle_pos, 6.0, 0.0, TAU, 20, Color(1.0, 1.0, 1.0, 0.95), 1.5, true)
	c.draw_line(reticle_pos + Vector2(-28, 0), reticle_pos + Vector2(-12, 0), rcol, 2.0)
	c.draw_line(reticle_pos + Vector2(12, 0),  reticle_pos + Vector2(28, 0),  rcol, 2.0)
	c.draw_line(reticle_pos + Vector2(0, -28), reticle_pos + Vector2(0, -12), rcol, 2.0)
	c.draw_line(reticle_pos + Vector2(0, 12),  reticle_pos + Vector2(0, 28),  rcol, 2.0)

	# Crisp animated diagonal X-hitmarker on enemy / boss hit!
	if _hitmarker_timer > 0.005:
		var ha_m: float = clampf(_hitmarker_timer / (0.24 if _hitmarker_is_kill else 0.16), 0.0, 1.0)
		var hm_col := Color(1.0, 0.68, 0.18, ha_m) if _hitmarker_is_kill else Color(1.0, 1.0, 1.0, ha_m * 0.95)
		var inner_d: float = 8.0 + (1.0 - ha_m) * 4.0
		var outer_d: float = 17.0 + (1.0 - ha_m) * 7.0
		var hw: float = 2.6 if _hitmarker_is_kill else 2.0
		c.draw_line(reticle_pos + Vector2(-outer_d, -outer_d), reticle_pos + Vector2(-inner_d, -inner_d), hm_col, hw)
		c.draw_line(reticle_pos + Vector2( outer_d, -outer_d), reticle_pos + Vector2( inner_d, -inner_d), hm_col, hw)
		c.draw_line(reticle_pos + Vector2(-outer_d,  outer_d), reticle_pos + Vector2(-inner_d,  inner_d), hm_col, hw)
		c.draw_line(reticle_pos + Vector2( outer_d,  outer_d), reticle_pos + Vector2( inner_d,  inner_d), hm_col, hw)

	# Blinking micro OVERHEAT warning right below reticle so player never wonders why cannons paused
	if overheated and not _game_over:
		var oh_blink: float = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.022)
		c.draw_string(_font, reticle_pos + Vector2(-34.0, 42.0), "OVERHEAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.28, 0.16, oh_blink))

	if has_lock:
		var lp := locked_enemy_screen
		var d := 28.0
		var lock_col := Color(1.0, 0.55, 0.16, 0.92)
		c.draw_line(lp + Vector2(-d, -d), lp + Vector2(-d + 10, -d), lock_col, 2.2)
		c.draw_line(lp + Vector2(-d, -d), lp + Vector2(-d, -d + 10), lock_col, 2.2)
		c.draw_line(lp + Vector2(d, -d),  lp + Vector2(d - 10, -d),  lock_col, 2.2)
		c.draw_line(lp + Vector2(d, -d),  lp + Vector2(d, -d + 10),  lock_col, 2.2)
		c.draw_line(lp + Vector2(-d, d),  lp + Vector2(-d + 10, d),  lock_col, 2.2)
		c.draw_line(lp + Vector2(-d, d),  lp + Vector2(-d, d - 10),  lock_col, 2.2)
		c.draw_line(lp + Vector2(d, d),   lp + Vector2(d - 10, d),   lock_col, 2.2)
		c.draw_line(lp + Vector2(d, d),   lp + Vector2(d, d - 10),   lock_col, 2.2)

	# Floating kill score popups anchored near each destroyed enemy (never obscuring center/boss!)
	for kp: Dictionary in _kill_popups:
		var age: float = float(kp["age"])
		var dur: float = float(kp["dur"])
		var t: float = clampf(age / maxf(0.1, dur), 0.0, 1.0)
		var alpha: float = clampf((1.0 - t) * 1.45, 0.0, 1.0)
		var raw_p: Vector2 = kp["pos"] as Vector2
		var pop_p := Vector2(
			clampf(raw_p.x + 22.0, 290.0, w - 340.0),
			clampf(raw_p.y - 18.0, 110.0, h - 180.0) - t * 34.0
		)
		c.draw_string(_font, pop_p, "DESTROYED", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.98, 0.95, alpha))
		c.draw_string(_font, pop_p + Vector2(0.0, 16.0), String(kp["pts"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.82, 0.26, alpha))

	if _heal_popup_timer > 0.01 and not _game_over:
		var ha_p := clampf(_heal_popup_timer * 1.2, 0.0, 1.0)
		var lift := (2.2 - _heal_popup_timer) * 18.0
		var hp_pos := Vector2(w * 0.5 - 115.0, h * 0.34 - lift)
		c.draw_string(_font, hp_pos, _heal_popup_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.32, 1.0, 0.54, ha_p))

	if _powerup_popup_timer > 0.01 and not _game_over:
		var pa_p := clampf(_powerup_popup_timer * 1.2, 0.0, 1.0)
		var plift := (2.4 - _powerup_popup_timer) * 18.0
		var pp_pos := Vector2(w * 0.5 - 155.0, h * 0.30 - plift)
		c.draw_string(_font, pp_pos, _powerup_popup_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(_powerup_flash_col.r, _powerup_flash_col.g, _powerup_flash_col.b, pa_p))

	if _cannon_popup_timer > 0.01 and not _game_over:
		var ca_p := clampf(_cannon_popup_timer * 1.1, 0.0, 1.0)
		var clift := (3.0 - _cannon_popup_timer) * 14.0
		var cp_pos := Vector2(0.0, h * 0.25 - clift)
		var pop_out: Color
		var pop_fg: Color
		if equipped_cannon == "minigun":
			pop_out = Color(0.22, 0.10, 0.02, 0.92 * ca_p)
			pop_fg = Color(1.0, 0.84, 0.38, ca_p)
		elif equipped_cannon == "pink_beam":
			pop_out = Color(0.18, 0.02, 0.14, 0.92 * ca_p)
			pop_fg = Color(1.0, 0.68, 0.92, ca_p)
		else:
			pop_out = Color(0.02, 0.12, 0.22, 0.92 * ca_p)
			pop_fg = Color(0.54, 0.94, 1.0, ca_p)
		c.draw_string_outline(_font, cp_pos, _cannon_popup_text, HORIZONTAL_ALIGNMENT_CENTER, w, 22, 6, pop_out)
		c.draw_string(_font, cp_pos, _cannon_popup_text, HORIZONTAL_ALIGNMENT_CENTER, w, 22, pop_fg)

	if _one_up_popup_timer > 0.01 and not _game_over:
		var oa_p := clampf(_one_up_popup_timer * 1.2, 0.0, 1.0)
		var olift := (2.6 - _one_up_popup_timer) * 20.0
		var op_pos := Vector2(w * 0.5 - 125.0, h * 0.26 - olift)
		c.draw_string(_font, op_pos, "+1 UP!  EXTRA LIFE (x%d)" % lives, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.88, 0.30, oa_p))

	if _life_lost_popup_timer > 0.01 and not _game_over:
		var la_p := clampf(_life_lost_popup_timer * 1.2, 0.0, 1.0)
		var lp_pos := Vector2(w * 0.5 - 148.0, h * 0.38)
		c.draw_string(_font, lp_pos, _life_lost_popup_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.45, 0.24, la_p))

	if _rating_active and not _game_over and not _level_complete:
		_draw_rating_message(c, w, h)

	if _get_ready_active and not _game_over and not _level_complete:
		_draw_get_ready(c, w, h)

	if intro_skippable and not _game_over and not _level_complete:
		c.draw_string(_font, Vector2(w * 0.5 - 102.0, 28.0), "[ENTER] SKIP INTRO", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.68, 0.88, 1.0, 0.78))
	elif _hint_timer > 0.01 and not _game_over and not _level_complete and not is_empress_visible() and not _boss_active:
		var ha := clampf(_hint_timer * 0.4, 0.0, 0.72)
		c.draw_string(_font, Vector2(w * 0.5 - 295.0, 28.0), "WASD: FLY  •  SHIFT: ROLL  •  LMB/SPACE: FIRE  •  RMB/E: MISSILES  •  ESC: PAUSE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.92, 1.0, ha))

	# =====================================================================
	# 6. LEVEL COMPLETED OVERLAY (Level 01 -> Level 02 Progression & Stats!)
	# =====================================================================
	if _level_complete and not _game_over:
		c.draw_rect(Rect2(0, 0, w, h), Color(0.015, 0.04, 0.09, 0.72))
		var vc_rect := Rect2(w * 0.5 - 280.0, h * 0.5 - 154.0, 560.0, 308.0)
		var vc_border := Color(0.78, 0.44, 1.0, 0.96) if current_level >= 2 else Color(0.32, 0.92, 1.0, 0.96)
		_draw_chamfer_panel(c, vc_rect, 20.0, 20.0, 20.0, 20.0, Color(0.03, 0.08, 0.16, 0.95), vc_border, 2.8)
		c.draw_string(_font, Vector2(vc_rect.position.x + 20.0, vc_rect.position.y + 48.0), "LEVEL %02d COMPLETED!" % current_level, HORIZONTAL_ALIGNMENT_CENTER, vc_rect.size.x - 40.0, 26, Color(0.86, 0.65, 1.0) if current_level >= 2 else Color(0.45, 0.98, 1.0))
		var sub_vic: String = "ASTRAEA-CLASS RECON CRUISER DESTROYED" if current_level >= 2 else "ONYX-CLASS COVERT FRIGATE DESTROYED"
		c.draw_string(_font, Vector2(vc_rect.position.x + 20.0, vc_rect.position.y + 80.0), sub_vic, HORIZONTAL_ALIGNMENT_CENTER, vc_rect.size.x - 40.0, 14, Color(1.0, 0.84, 0.34))
		var rec_tag: String = "  ★ NEW RECORD!" if _run_new_record else ""
		c.draw_string(_font, Vector2(vc_rect.position.x + 20.0, vc_rect.position.y + 120.0), "SCORE: %s%s" % [_fmt_int(score), rec_tag], HORIZONTAL_ALIGNMENT_CENTER, vc_rect.size.x - 40.0, 17, Color(1.0, 0.92, 0.42) if _run_new_record else text_white)
		c.draw_string(_font, Vector2(vc_rect.position.x + 20.0, vc_rect.position.y + 150.0), "BEST SCORE: %s   |   CLEAR TIME: %s" % [_fmt_int(maxi(score, _run_best_score)), SaveManager.format_time(_run_clear_time)], HORIZONTAL_ALIGNMENT_CENTER, vc_rect.size.x - 40.0, 13, Color(0.74, 0.92, 1.0))
		c.draw_string(_font, Vector2(vc_rect.position.x + 20.0, vc_rect.position.y + 178.0), "ENEMIES DESTROYED: %d   |   ACCURACY: %.0f%%" % [kills, _run_accuracy], HORIZONTAL_ALIGNMENT_CENTER, vc_rect.size.x - 40.0, 13, text_white)
		if current_level == 1:
			c.draw_string(_font, Vector2(vc_rect.position.x + 20.0, vc_rect.position.y + 230.0), "PRESS [ENTER / SPACE] TO LAUNCH LEVEL 02!", HORIZONTAL_ALIGNMENT_CENTER, vc_rect.size.x - 40.0, 17, Color(1.0, 0.88, 0.32))
			c.draw_string(_font, Vector2(vc_rect.position.x + 20.0, vc_rect.position.y + 266.0), "[R] REPLAY LEVEL 01    •    [M] START SCREEN", HORIZONTAL_ALIGNMENT_CENTER, vc_rect.size.x - 40.0, 13, Color(0.62, 0.92, 0.84))
		else:
			c.draw_string(_font, Vector2(vc_rect.position.x + 20.0, vc_rect.position.y + 244.0), "PRESS [R] TO REPLAY LEVEL 02    •    [M] START SCREEN", HORIZONTAL_ALIGNMENT_CENTER, vc_rect.size.x - 40.0, 15, Color(0.55, 0.96, 0.68))

	# =====================================================================
	# 7. GAME OVER OVERLAY (Full Post-Run Stats & Retry / Menu!)
	# =====================================================================
	if _game_over:
		c.draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.04, 0.08, 0.74))
		var go_rect := Rect2(w * 0.5 - 255.0, h * 0.5 - 130.0, 510.0, 260.0)
		_draw_chamfer_panel(c, go_rect, 18.0, 18.0, 18.0, 18.0, Color(0.04, 0.08, 0.14, 0.95), Color(1.0, 0.30, 0.18, 0.95), 2.5)
		c.draw_string(_font, Vector2(go_rect.position.x + 20.0, go_rect.position.y + 48.0), "STARFIGHTER DESTROYED", HORIZONTAL_ALIGNMENT_CENTER, go_rect.size.x - 40.0, 23, Color(1.0, 0.38, 0.26))
		var rec_tag_g: String = "  ★ NEW RECORD!" if _run_new_record else ""
		c.draw_string(_font, Vector2(go_rect.position.x + 20.0, go_rect.position.y + 94.0), "SCORE: %s%s" % [_fmt_int(score), rec_tag_g], HORIZONTAL_ALIGNMENT_CENTER, go_rect.size.x - 40.0, 16, Color(1.0, 0.90, 0.40) if _run_new_record else text_white)
		c.draw_string(_font, Vector2(go_rect.position.x + 20.0, go_rect.position.y + 126.0), "BEST SCORE: %s   |   ACCURACY: %.0f%%" % [_fmt_int(maxi(score, _run_best_score)), _run_accuracy], HORIZONTAL_ALIGNMENT_CENTER, go_rect.size.x - 40.0, 13, Color(0.75, 0.90, 1.0))
		c.draw_string(_font, Vector2(go_rect.position.x + 20.0, go_rect.position.y + 154.0), "ENEMIES DESTROYED: %d" % kills, HORIZONTAL_ALIGNMENT_CENTER, go_rect.size.x - 40.0, 13, text_white)
		c.draw_string(_font, Vector2(go_rect.position.x + 20.0, go_rect.position.y + 210.0), "PRESS [R] FOR INSTANT RETRY    •    [M] START SCREEN", HORIZONTAL_ALIGNMENT_CENTER, go_rect.size.x - 40.0, 14, Color(0.45, 0.92, 1.0))
