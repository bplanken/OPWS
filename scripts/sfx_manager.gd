class_name SfxManager
extends Node

const SAMPLE_RATE := 22050
const BGM_LVL01_PATH := "res://audio/music_lvl01.mp3"
const BGM_LVL02_PATH := "res://audio/music_lvl02.mp3"
const PLAYER_LASER_SFX_PATH := "res://audio/laser3.wav"
const ENEMY_LASER_SFX_PATH := "res://audio/Arrow Swoosh 2.mp3"
const EMPRESS_SPEECH_PATH := "res://audio/empress_mona_speech.wav"
const EMPRESS_LVL02_SPEECH_PATH := "res://audio/empress_mona_lvl02_speech.wav"
const BOSS_RED_ORB_SFX_PATH := "res://audio/boss_red_orb.mp3"
const BOSS_GREEN_BOLT_SFX_PATH := "res://audio/boss_green_projectile.mp3"
const MISSILE_SFX_A_PATH := "res://audio/Missile 2.mp3"
const MISSILE_SFX_B_PATH := "res://audio/Missile 3.mp3"
const BONUS_COLLECT_SFX_PATH := "res://audio/bonus collect.mp3"
const MINIGUN_SFX_PATH := "res://audio/minigun.mp3"
const PINK_BEAM_SFX_PATH := "res://audio/pink laser beam.mp3"
const BGM_BASE_VOL_DB := -5.0
const BGM_COMM_DUCKED_VOL_DB := -11.5
const BGM_VIDEO_DUCKED_VOL_DB := -34.0
const BGM_GAMEOVER_DUCKED_VOL_DB := -14.0

var _stream_player_laser: AudioStream
var _stream_enemy_laser: AudioStream
var _stream_explosion: AudioStreamWAV
var _stream_hit: AudioStreamWAV
var _stream_chime: AudioStreamWAV
var _stream_flyby: AudioStreamWAV
var _stream_comm_close: AudioStreamWAV
var _stream_boss_red_orb: AudioStream
var _stream_boss_green_laser: AudioStream
var _stream_boss_white_beam: AudioStreamWAV
var _stream_boss_pink_circle: AudioStreamWAV
var _stream_pink_beam_pulse: AudioStreamWAV
var _stream_pink_beam_hyper: AudioStreamWAV
var _stream_pink_beam_loop: AudioStream
var _stream_minigun_shot: AudioStreamWAV
var _stream_minigun_loop: AudioStream
var _stream_boss_warning: AudioStreamWAV
var _stream_boss_hull_explo: AudioStreamWAV
var _stream_boss_destroyed: AudioStreamWAV
var _stream_level_complete: AudioStreamWAV
var _stream_bonus_collect: AudioStream
var _stream_heal_pickup: AudioStreamWAV
var _stream_one_up: AudioStreamWAV
var _stream_life_lost: AudioStreamWAV
var _stream_missile_a: AudioStream
var _stream_missile_b: AudioStream
var _stream_barrel_roll: AudioStreamWAV
var _stream_hit_thud: AudioStreamWAV
var _stream_heat_warn: AudioStreamWAV
var _stream_overheat: AudioStreamWAV
var _stream_powerup: AudioStreamWAV
var _stream_boss_charge: AudioStreamWAV
var _stream_empress_speech: AudioStream
var _stream_empress_lvl02_speech: AudioStream
var _players: Array[AudioStreamPlayer] = []
var _next_idx: int = 0
var _missile_toggle: bool = false

var _music_vol_linear: float = 1.0
var _sfx_vol_linear: float = 1.0
var _bgm_paused_ducked: bool = false

var _bgm_player: AudioStreamPlayer
var _voice_player: AudioStreamPlayer
var _minigun_player: AudioStreamPlayer
var _minigun_firing: bool = false
var _pink_beam_player: AudioStreamPlayer
var _pink_beam_firing: bool = false
var _pink_beam_merged_sfx: bool = false
var initial_bgm_level: int = 1
var _current_bgm_level: int = 1
var _current_bgm_path: String = ""
var _bgm_gameover_ducked: bool = false
var _bgm_comm_ducked: bool = false
var _bgm_video_ducked: bool = false
var _bgm_fading_out: bool = false
var _bgm_fade_elapsed: float = 0.0
var _bgm_fade_duration: float = 2.8
var _bgm_fade_start_db: float = BGM_BASE_VOL_DB
var _bgm_loop_enabled: bool = false

func _ready() -> void:
	SaveManager.load_data()
	_music_vol_linear = SaveManager.music_volume
	_sfx_vol_linear = SaveManager.sfx_volume
	process_mode = Node.PROCESS_MODE_ALWAYS
	var laser_res: Resource = load(PLAYER_LASER_SFX_PATH)
	if laser_res is AudioStream:
		_stream_player_laser = laser_res as AudioStream
		print("[SfxManager] Loaded player laser SFX: %s (length=%.3fs)" % [
			PLAYER_LASER_SFX_PATH, _stream_player_laser.get_length()
		])
	else:
		push_warning("[SfxManager] Could not load %s, using procedural laser fallback." % PLAYER_LASER_SFX_PATH)
		_stream_player_laser = _gen_sweep(0.16, 1250.0, 210.0, 0.24, 0.25)

	var voice_res: Resource = load(EMPRESS_SPEECH_PATH)
	if voice_res is AudioStream:
		_stream_empress_speech = voice_res as AudioStream
		print("[SfxManager] Loaded Empress Mona Level 01 speech audio: %s (length=%.2fs)" % [
			EMPRESS_SPEECH_PATH, _stream_empress_speech.get_length()
		])
	else:
		push_warning("[SfxManager] Could not load Empress Mona speech at: %s" % EMPRESS_SPEECH_PATH)

	var voice_l2_res: Resource = load(EMPRESS_LVL02_SPEECH_PATH)
	if voice_l2_res is AudioStream:
		_stream_empress_lvl02_speech = voice_l2_res as AudioStream
		print("[SfxManager] Loaded Empress Mona Level 02 speech audio: %s (length=%.2fs)" % [
			EMPRESS_LVL02_SPEECH_PATH, _stream_empress_lvl02_speech.get_length()
		])
	else:
		push_warning("[SfxManager] Could not load Empress Mona Level 02 speech at: %s" % EMPRESS_LVL02_SPEECH_PATH)

	var enemy_laser_res: Resource = load(ENEMY_LASER_SFX_PATH)
	if enemy_laser_res is AudioStream:
		if enemy_laser_res is AudioStreamMP3:
			(enemy_laser_res as AudioStreamMP3).loop = false
		_stream_enemy_laser = enemy_laser_res as AudioStream
		print("[SfxManager] Loaded enemy laser SFX: %s (length=%.3fs)" % [
			ENEMY_LASER_SFX_PATH, _stream_enemy_laser.get_length()
		])
	else:
		push_warning("[SfxManager] Could not load %s, using procedural fallback." % ENEMY_LASER_SFX_PATH)
		_stream_enemy_laser = _gen_sweep(0.22, 620.0, 150.0, 0.22, 0.35)
	_stream_hit = _gen_noise_burst(0.24, 140.0, 0.35)
	_stream_explosion = _gen_explosion(0.95, 0.44)
	_stream_chime = _gen_chime(0.32, 0.22)
	_stream_flyby = _gen_flyby_whoosh(0.58, 0.36)
	_stream_comm_close = _gen_comm_close(0.24, 0.22)

	var boss_red_res: Resource = load(BOSS_RED_ORB_SFX_PATH)
	if boss_red_res is AudioStream:
		if boss_red_res is AudioStreamMP3:
			(boss_red_res as AudioStreamMP3).loop = false
		_stream_boss_red_orb = boss_red_res as AudioStream
		print("[SfxManager] Loaded Boss Red Orb SFX: %s (length=%.3fs)" % [
			BOSS_RED_ORB_SFX_PATH, _stream_boss_red_orb.get_length()
		])
	else:
		push_warning("[SfxManager] Could not load %s, using fallback." % BOSS_RED_ORB_SFX_PATH)
		_stream_boss_red_orb = _gen_sweep(0.36, 360.0, 68.0, 0.38, 0.45)

	var boss_grn_res: Resource = load(BOSS_GREEN_BOLT_SFX_PATH)
	if boss_grn_res is AudioStream:
		if boss_grn_res is AudioStreamMP3:
			(boss_grn_res as AudioStreamMP3).loop = false
		_stream_boss_green_laser = boss_grn_res as AudioStream
		print("[SfxManager] Loaded Boss Green Projectile SFX: %s (length=%.3fs)" % [
			BOSS_GREEN_BOLT_SFX_PATH, _stream_boss_green_laser.get_length()
		])
	else:
		push_warning("[SfxManager] Could not load %s, using fallback." % BOSS_GREEN_BOLT_SFX_PATH)
		_stream_boss_green_laser = _gen_sweep(0.14, 1520.0, 420.0, 0.24, 0.28)

	_stream_boss_warning = _gen_boss_warning(1.15, 0.34)
	_stream_boss_white_beam = _gen_boss_white_beam(0.46, 0.36)
	_stream_boss_pink_circle = _gen_boss_pink_circle(0.26, 0.32)
	_stream_pink_beam_pulse = _gen_pink_beam_pulse(0.20, 0.22)
	_stream_pink_beam_hyper = _gen_pink_beam_hyper(0.24, 0.30)
	_stream_minigun_shot = _gen_minigun_shot(0.068, 0.30)

	var pb_res: Resource = load(PINK_BEAM_SFX_PATH)
	if pb_res is AudioStream:
		if pb_res is AudioStreamMP3:
			(pb_res as AudioStreamMP3).loop = false
		_stream_pink_beam_loop = pb_res as AudioStream
		print("[SfxManager] Loaded Pink Laser Beam SFX: %s (length=%.2fs)" % [
			PINK_BEAM_SFX_PATH, _stream_pink_beam_loop.get_length()
		])
	else:
		push_warning("[SfxManager] Could not load %s, using procedural fallback." % PINK_BEAM_SFX_PATH)

	var mg_res: Resource = load(MINIGUN_SFX_PATH)
	if mg_res is AudioStream:
		if mg_res is AudioStreamMP3:
			(mg_res as AudioStreamMP3).loop = false
		_stream_minigun_loop = mg_res as AudioStream
		print("[SfxManager] Loaded Minigun Firing SFX: %s (length=%.2fs)" % [
			MINIGUN_SFX_PATH, _stream_minigun_loop.get_length()
		])
	else:
		push_warning("[SfxManager] Could not load %s, using procedural fallback." % MINIGUN_SFX_PATH)
	_stream_boss_hull_explo = _gen_explosion(0.75, 0.46)
	_stream_boss_destroyed = _gen_explosion(2.40, 0.58)
	_stream_level_complete = _gen_victory_fanfare(1.45, 0.32)
	_stream_heal_pickup = _gen_heal_pickup(0.48, 0.30)
	_stream_one_up = _gen_one_up_fanfare(0.72, 0.34)
	_stream_life_lost = _gen_life_lost(0.65, 0.36)

	var bonus_res: Resource = load(BONUS_COLLECT_SFX_PATH)
	if bonus_res is AudioStream:
		if bonus_res is AudioStreamMP3:
			(bonus_res as AudioStreamMP3).loop = false
		_stream_bonus_collect = bonus_res as AudioStream
		print("[SfxManager] Loaded Bonus Collect SFX: %s (length=%.3fs)" % [
			BONUS_COLLECT_SFX_PATH, _stream_bonus_collect.get_length()
		])
	else:
		push_warning("[SfxManager] Could not load %s, using procedural fallback." % BONUS_COLLECT_SFX_PATH)
		_stream_bonus_collect = _gen_powerup_chime(0.52, 0.30)

	var mis_a: Resource = load(MISSILE_SFX_A_PATH)
	if mis_a is AudioStream:
		if mis_a is AudioStreamMP3:
			(mis_a as AudioStreamMP3).loop = false
		_stream_missile_a = mis_a as AudioStream
		print("[SfxManager] Loaded Homing Missile SFX A: %s" % MISSILE_SFX_A_PATH)
	else:
		_stream_missile_a = _gen_flyby_whoosh(0.42, 0.38)

	var mis_b: Resource = load(MISSILE_SFX_B_PATH)
	if mis_b is AudioStream:
		if mis_b is AudioStreamMP3:
			(mis_b as AudioStreamMP3).loop = false
		_stream_missile_b = mis_b as AudioStream
		print("[SfxManager] Loaded Homing Missile SFX B: %s" % MISSILE_SFX_B_PATH)
	else:
		_stream_missile_b = _stream_missile_a

	_stream_barrel_roll = _gen_barrel_roll(0.38, 0.34)
	_stream_hit_thud = _gen_hit_thud(0.085, 0.24)
	_stream_heat_warn = _gen_heat_warn(0.11, 0.20)
	_stream_overheat = _gen_overheat_vent(0.55, 0.34)
	_stream_powerup = _gen_powerup_chime(0.52, 0.30)
	_stream_boss_charge = _gen_boss_charge(0.50, 0.32)

	for i in range(20):
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_players.append(p)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "EmpressVoicePlayer"
	_voice_player.volume_db = 1.5
	add_child(_voice_player)

	_minigun_player = AudioStreamPlayer.new()
	_minigun_player.name = "MinigunLoopPlayer"
	_minigun_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	if _stream_minigun_loop != null:
		_minigun_player.stream = _stream_minigun_loop
	add_child(_minigun_player)

	_pink_beam_player = AudioStreamPlayer.new()
	_pink_beam_player.name = "PinkBeamLoopPlayer"
	_pink_beam_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	if _stream_pink_beam_loop != null:
		_pink_beam_player.stream = _stream_pink_beam_loop
	add_child(_pink_beam_player)

	_setup_bgm()

func _setup_bgm() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BgmPlayer"
	_bgm_player.volume_db = _get_target_bgm_db()
	_bgm_player.finished.connect(_on_bgm_finished)
	add_child(_bgm_player)
	set_level_bgm(initial_bgm_level, true)

func get_bgm_path_for_level(level: int) -> String:
	return BGM_LVL02_PATH if level >= 2 else BGM_LVL01_PATH

func set_level_bgm(level: int, force_restart: bool = false) -> void:
	if _bgm_player == null:
		initial_bgm_level = level
		return
	var target_level: int = 2 if level >= 2 else 1
	var target_path: String = get_bgm_path_for_level(target_level)
	_bgm_fading_out = false
	_bgm_fade_elapsed = 0.0
	_bgm_gameover_ducked = false
	_bgm_comm_ducked = false
	_bgm_video_ducked = false
	_bgm_paused_ducked = false

	var track_changed: bool = (_current_bgm_path != target_path) or (_bgm_player.stream == null)
	_current_bgm_level = target_level

	if track_changed:
		_bgm_player.stop()
		var bgm_res: Resource = load(target_path)
		if bgm_res is AudioStreamMP3:
			var mp3_stream: AudioStreamMP3 = bgm_res as AudioStreamMP3
			mp3_stream.loop = true
			_bgm_loop_enabled = mp3_stream.loop
			_bgm_player.stream = mp3_stream
		elif bgm_res is AudioStreamOggVorbis:
			var ogg_stream: AudioStreamOggVorbis = bgm_res as AudioStreamOggVorbis
			ogg_stream.loop = true
			_bgm_loop_enabled = ogg_stream.loop
			_bgm_player.stream = ogg_stream
		elif bgm_res is AudioStream:
			_bgm_loop_enabled = true
			_bgm_player.stream = bgm_res as AudioStream
		else:
			push_warning("[SfxManager] Could not load Level %02d background music at: %s" % [target_level, target_path])
			return
		_current_bgm_path = target_path

	_bgm_player.volume_db = _get_target_bgm_db()
	if track_changed or force_restart or not _bgm_player.playing:
		_bgm_player.play()
		print("[SfxManager] Level %02d background music playing: %s (length=%.1fs, loop=%s)" % [
			target_level, _current_bgm_path, get_bgm_length(), str(_bgm_loop_enabled)
		])

func _on_bgm_finished() -> void:
	if _bgm_fading_out:
		return
	if _bgm_player != null and _bgm_player.stream != null:
		_bgm_player.play()

func _music_gain_db() -> float:
	if _music_vol_linear <= 0.005:
		return -80.0
	return linear_to_db(_music_vol_linear)

func _sfx_gain_db() -> float:
	if _sfx_vol_linear <= 0.005:
		return -80.0
	return linear_to_db(_sfx_vol_linear)

func set_music_volume(vol_linear: float) -> void:
	_music_vol_linear = clampf(vol_linear, 0.0, 1.0)
	if _bgm_player != null and not _bgm_fading_out:
		_bgm_player.volume_db = _get_target_bgm_db()

func set_sfx_volume(vol_linear: float) -> void:
	_sfx_vol_linear = clampf(vol_linear, 0.0, 1.0)
	if _minigun_player != null and _minigun_player.playing:
		_minigun_player.volume_db = maxf(-80.0, -5.5 + _sfx_gain_db())
	if _pink_beam_player != null and _pink_beam_player.playing:
		var pb_base: float = -3.5 if _pink_beam_merged_sfx else -5.5
		_pink_beam_player.volume_db = maxf(-80.0, pb_base + _sfx_gain_db())

func set_bgm_paused_ducked(ducked: bool) -> void:
	_bgm_paused_ducked = ducked

func _get_target_bgm_db() -> float:
	var base_db: float = BGM_BASE_VOL_DB
	if _bgm_video_ducked:
		base_db = BGM_VIDEO_DUCKED_VOL_DB
	elif _bgm_gameover_ducked:
		base_db = BGM_GAMEOVER_DUCKED_VOL_DB
	elif _bgm_paused_ducked:
		base_db = BGM_COMM_DUCKED_VOL_DB - 2.0
	elif _bgm_comm_ducked:
		base_db = BGM_COMM_DUCKED_VOL_DB
	return maxf(-80.0, base_db + _music_gain_db())

func _process(delta: float) -> void:
	# Keep continuous Vulcan Minigun roar locked seamlessly inside active 0.5s..12.5s firing zone!
	if _minigun_firing and _minigun_player != null and _stream_minigun_loop != null:
		if _sfx_vol_linear <= 0.005:
			if _minigun_player.playing:
				_minigun_player.stop()
		else:
			if not _minigun_player.playing:
				_minigun_player.volume_db = maxf(-80.0, -5.5 + _sfx_gain_db())
				_minigun_player.play(0.0)
			elif _minigun_player.get_playback_position() >= 12.5:
				_minigun_player.seek(0.5)

	# Keep continuous Pink Laser Beam roar locked seamlessly inside active 1.2s..6.2s energy zone!
	if _pink_beam_firing and _pink_beam_player != null and _stream_pink_beam_loop != null:
		if _sfx_vol_linear <= 0.005:
			if _pink_beam_player.playing:
				_pink_beam_player.stop()
		else:
			var pb_base: float = -3.5 if _pink_beam_merged_sfx else -5.5
			var target_db: float = maxf(-80.0, pb_base + _sfx_gain_db())
			var target_pitch: float = 1.07 if _pink_beam_merged_sfx else 1.0
			_pink_beam_player.volume_db = lerpf(_pink_beam_player.volume_db, target_db, clampf(delta * 10.0, 0.0, 1.0))
			_pink_beam_player.pitch_scale = lerpf(_pink_beam_player.pitch_scale, target_pitch, clampf(delta * 6.0, 0.0, 1.0))
			if not _pink_beam_player.playing:
				_pink_beam_player.volume_db = target_db
				_pink_beam_player.pitch_scale = target_pitch
				_pink_beam_player.play(0.0)
			elif _pink_beam_player.get_playback_position() >= 6.2:
				_pink_beam_player.seek(1.2)

	if _bgm_player == null:
		return
	if _bgm_fading_out:
		_bgm_fade_elapsed += delta
		var t: float = clampf(_bgm_fade_elapsed / maxf(0.1, _bgm_fade_duration), 0.0, 1.0)
		# Smooth perceptual volume fade-out to silence (-60 dB)
		_bgm_player.volume_db = lerpf(_bgm_fade_start_db, -60.0, t * t)
		if t >= 1.0 and _bgm_player.playing:
			_bgm_player.stop()
			print("[SfxManager] Background music faded out completely.")
		return

	var target_vol: float = _get_target_bgm_db()
	_bgm_player.volume_db = lerpf(_bgm_player.volume_db, target_vol, clampf(delta * 5.0, 0.0, 1.0))

func fade_out_bgm(duration_sec: float = 2.8) -> void:
	if _bgm_player == null:
		return
	_bgm_fading_out = true
	_bgm_fade_elapsed = 0.0
	_bgm_fade_duration = maxf(0.2, duration_sec)
	_bgm_fade_start_db = _bgm_player.volume_db
	print("[SfxManager] Fading out background music over %.1fs (from %.1f dB)..." % [_bgm_fade_duration, _bgm_fade_start_db])

func restart_bgm(level: int = -1) -> void:
	var target_level: int = level if level >= 1 else _current_bgm_level
	set_level_bgm(target_level, false)

func get_bgm_path() -> String:
	return _current_bgm_path

func get_bgm_volume_db() -> float:
	return _bgm_player.volume_db if _bgm_player != null else -80.0

func set_bgm_ducked(ducked: bool) -> void:
	_bgm_gameover_ducked = ducked

func set_bgm_comm_ducked(ducked: bool) -> void:
	_bgm_comm_ducked = ducked

func set_bgm_video_ducked(ducked: bool) -> void:
	_bgm_video_ducked = ducked

func play_empress_speech(level: int = 1) -> float:
	set_bgm_comm_ducked(true)
	var chosen: AudioStream = _stream_empress_lvl02_speech if (level >= 2 and _stream_empress_lvl02_speech != null) else _stream_empress_speech
	if _voice_player != null and chosen != null:
		_voice_player.stop()
		_voice_player.stream = chosen
		_voice_player.volume_db = 1.5
		_voice_player.play()
		var dur: float = chosen.get_length()
		print("[SfxManager] Playing Empress Mona Level %02d voice (length=%.2fs)" % [level, dur])
		return dur
	return 5.03 if level >= 2 else 4.56

func stop_empress_speech() -> void:
	set_bgm_comm_ducked(false)
	if _voice_player != null and _voice_player.playing:
		_voice_player.stop()

func is_empress_voice_playing() -> bool:
	return _voice_player != null and _voice_player.playing

func play_comm_close() -> void:
	_play_stream(_stream_comm_close, -6.0, 0.02)

func is_bgm_playing() -> bool:
	return _bgm_player != null and _bgm_player.playing

func get_bgm_length() -> float:
	if _bgm_player != null and _bgm_player.stream != null:
		return _bgm_player.stream.get_length()
	return 0.0

func is_bgm_looping() -> bool:
	return _bgm_loop_enabled

func _play_stream(st: AudioStream, vol_db: float = -6.0, pitch_jitter: float = 0.06) -> void:
	if st == null or _players.is_empty() or _sfx_vol_linear <= 0.005:
		return
	var p := _players[_next_idx]
	_next_idx = (_next_idx + 1) % _players.size()
	p.stream = st
	p.volume_db = maxf(-80.0, vol_db + _sfx_gain_db())
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play()

func play_player_laser() -> void:
	_play_stream(_stream_player_laser, -5.5, 0.04)

func play_enemy_laser() -> void:
	_play_stream(_stream_enemy_laser, -5.5, 0.06)

func play_hit() -> void:
	_play_stream(_stream_hit, -2.5, 0.10)

func play_explosion() -> void:
	_play_stream(_stream_explosion, -1.0, 0.12)

func play_chime() -> void:
	_play_stream(_stream_chime, -6.0, 0.02)

func play_flyby() -> void:
	_play_stream(_stream_flyby, -4.5, 0.14)

func play_boss_red_orb() -> void:
	_play_stream(_stream_boss_red_orb, -2.5, 0.05)

func play_boss_green_laser() -> void:
	_play_stream(_stream_boss_green_laser, -4.0, 0.06)

func play_boss_white_beam() -> void:
	_play_stream(_stream_boss_white_beam, -2.0, 0.04)

func play_boss_pink_circle() -> void:
	_play_stream(_stream_boss_pink_circle, -3.5, 0.06)

func set_pink_beam_firing(active: bool, is_merged: bool = false, play_tail: bool = true) -> void:
	if _pink_beam_player == null or _stream_pink_beam_loop == null:
		_pink_beam_firing = false
		return
	if active:
		_pink_beam_merged_sfx = is_merged
		if not _pink_beam_firing:
			_pink_beam_firing = true
			if _sfx_vol_linear > 0.005:
				_pink_beam_player.volume_db = maxf(-80.0, (-3.5 if is_merged else -5.5) + _sfx_gain_db())
				_pink_beam_player.pitch_scale = 1.07 if is_merged else 1.0
				_pink_beam_player.play(0.0)
		elif not _pink_beam_player.playing and _sfx_vol_linear > 0.005:
			_pink_beam_player.volume_db = maxf(-80.0, (-3.5 if is_merged else -5.5) + _sfx_gain_db())
			_pink_beam_player.pitch_scale = 1.07 if is_merged else 1.0
			_pink_beam_player.play(0.0)
	else:
		_pink_beam_merged_sfx = false
		if _pink_beam_firing:
			_pink_beam_firing = false
			if _pink_beam_player.playing:
				if play_tail and _stream_pink_beam_loop.get_length() > 7.2:
					# Jump cleanly into the authentic plasma beam power-down & sizzle tail at 6.7s!
					_pink_beam_player.pitch_scale = 1.0
					_pink_beam_player.seek(6.7)
				else:
					_pink_beam_player.stop()
		elif not play_tail and _pink_beam_player.playing:
			_pink_beam_player.stop()

func play_pink_beam_pulse() -> void:
	if _stream_pink_beam_loop != null:
		set_pink_beam_firing(true, false)
	else:
		_play_stream(_stream_pink_beam_pulse, -6.5, 0.03)

func play_pink_beam_hyper() -> void:
	if _stream_pink_beam_loop != null:
		set_pink_beam_firing(true, true)
	else:
		_play_stream(_stream_pink_beam_hyper, -3.5, 0.03)

func set_minigun_firing(active: bool, play_spindown: bool = true) -> void:
	if _minigun_player == null or _stream_minigun_loop == null:
		_minigun_firing = false
		return
	if active:
		if not _minigun_firing:
			_minigun_firing = true
			if _sfx_vol_linear > 0.005:
				_minigun_player.volume_db = maxf(-80.0, -5.5 + _sfx_gain_db())
				_minigun_player.play(0.0)
		elif not _minigun_player.playing and _sfx_vol_linear > 0.005:
			_minigun_player.volume_db = maxf(-80.0, -5.5 + _sfx_gain_db())
			_minigun_player.play(0.0)
	else:
		if _minigun_firing:
			_minigun_firing = false
			if _minigun_player.playing:
				if play_spindown and _stream_minigun_loop.get_length() > 13.5:
					# Jump cleanly into the authentic barrel spin-down tail at 13.0s!
					_minigun_player.seek(13.0)
				else:
					_minigun_player.stop()
		elif not play_spindown and _minigun_player.playing:
			_minigun_player.stop()

func is_minigun_audio_playing() -> bool:
	return _minigun_player != null and _minigun_player.playing

func play_minigun_shot() -> void:
	if _stream_minigun_loop != null:
		set_minigun_firing(true)
	else:
		_play_stream(_stream_minigun_shot, -5.0, 0.09)

func play_boss_warning() -> void:
	_play_stream(_stream_boss_warning, -3.5, 0.01)

func play_boss_hull_explosion() -> void:
	_play_stream(_stream_boss_hull_explo, -1.0, 0.10)

func play_boss_destroyed() -> void:
	_play_stream(_stream_boss_destroyed, 0.5, 0.06)

func play_level_complete() -> void:
	_play_stream(_stream_level_complete, -3.0, 0.0)

func play_bonus_collect() -> void:
	_play_stream(_stream_bonus_collect, -2.0, 0.03)

func play_heal_pickup() -> void:
	_play_stream(_stream_bonus_collect if _stream_bonus_collect != null else _stream_heal_pickup, -2.0, 0.03)

func play_one_up() -> void:
	_play_stream(_stream_bonus_collect if _stream_bonus_collect != null else _stream_one_up, -1.5, 0.0)

func play_life_lost() -> void:
	_play_stream(_stream_life_lost, -1.5, 0.04)

func play_missile_launch() -> void:
	_missile_toggle = not _missile_toggle
	var st: AudioStream = _stream_missile_a if _missile_toggle else _stream_missile_b
	_play_stream(st, -2.5, 0.07)

func play_barrel_roll() -> void:
	_play_stream(_stream_barrel_roll, -4.0, 0.06)

func play_laser_hit_thud() -> void:
	_play_stream(_stream_hit_thud, -7.5, 0.14)

func play_heat_warn() -> void:
	_play_stream(_stream_heat_warn, -8.5, 0.02)

func play_overheat() -> void:
	_play_stream(_stream_overheat, -3.5, 0.03)

func play_powerup() -> void:
	_play_stream(_stream_bonus_collect if _stream_bonus_collect != null else _stream_powerup, -2.0, 0.03)

func play_boss_charge() -> void:
	_play_stream(_stream_boss_charge, -4.5, 0.04)

func _pack_pcm16(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav

func _gen_sweep(dur: float, f0: float, f1: float, amp: float, harmonic: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var freq := lerpf(f0, f1, pow(t, 0.65))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := sin(minf(t * 18.0, 1.0) * PI * 0.5) * pow(1.0 - t, 1.4)
		var sig := sin(phase) * (1.0 - harmonic) + sin(phase * 2.02) * harmonic
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_noise_burst(dur: float, tone_hz: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var rnd := randf_range(-1.0, 1.0)
		lp = lerpf(lp, rnd, 0.22)
		var thud := sin(TAU * tone_hz * (1.0 - 0.6 * t) * float(i) / float(SAMPLE_RATE))
		var env := pow(1.0 - t, 1.8)
		s[i] = (lp * 0.65 + thud * 0.45) * env * amp
	return _pack_pcm16(s)

func _gen_explosion(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var rnd := randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, rnd, 0.14)
		lp2 = lerpf(lp2, lp1, 0.08)
		var sub_f := lerpf(115.0, 26.0, pow(t, 0.55))
		phase += TAU * sub_f / float(SAMPLE_RATE)
		var env := minf(t * 45.0, 1.0) * pow(1.0 - t, 1.6)
		var crackle := rnd * pow(1.0 - t, 4.0) * 0.35
		s[i] = (lp2 * 1.4 + sin(phase) * 0.55 + crackle) * env * amp
	return _pack_pcm16(s)

func _gen_chime(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(n)
		var f := 880.0 if t < 0.38 else 1318.5
		var local_t := (t / 0.38) if t < 0.38 else ((t - 0.38) / 0.62)
		var env := minf(local_t * 30.0, 1.0) * pow(1.0 - local_t, 1.6)
		s[i] = sin(TAU * f * float(i) / float(SAMPLE_RATE)) * env * amp
	return _pack_pcm16(s)

func _gen_comm_close(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(n)
		var f := 920.0 if t < 0.45 else 540.0
		var local_t := (t / 0.45) if t < 0.45 else ((t - 0.45) / 0.55)
		var env := minf(local_t * 24.0, 1.0) * pow(1.0 - local_t, 1.8)
		s[i] = sin(TAU * f * float(i) / float(SAMPLE_RATE)) * env * amp
	return _pack_pcm16(s)

func _gen_flyby_whoosh(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var bell := sin(PI * pow(t, 0.85))
		var env := pow(bell, 1.35)
		var doppler_f := lerpf(520.0, 105.0, pow(t, 0.72))
		phase += TAU * doppler_f / float(SAMPLE_RATE)
		var rnd := randf_range(-1.0, 1.0)
		var cutoff := lerpf(0.28, 0.07, t)
		lp = lerpf(lp, rnd, cutoff)
		var turbine := sin(phase) * 0.38 + sin(phase * 1.98) * 0.14
		s[i] = (lp * 1.15 + turbine) * env * amp
	return _pack_pcm16(s)

func _gen_boss_warning(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var pulse := 0.5 + 0.5 * sin(TAU * 3.0 * t)
		var freq := lerpf(185.0, 310.0, pulse)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := minf(t * 14.0, 1.0) * pow(1.0 - t, 0.7)
		var sig := sin(phase) * 0.65 + sin(phase * 2.0) * 0.25 + sin(phase * 0.5) * 0.35
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_victory_fanfare(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	for i in range(n):
		var t := float(i) / float(n)
		var idx := mini(3, int(t * 4.0))
		var lt := fmod(t * 4.0, 1.0)
		var f: float = notes[idx]
		var env := minf(lt * 20.0, 1.0) * pow(1.0 - lt * 0.82, 1.2)
		if idx == 3:
			env = minf(lt * 16.0, 1.0) * pow(1.0 - lt, 1.1)
		var tt := float(i) / float(SAMPLE_RATE)
		var sig := sin(TAU * f * tt) * 0.65 + sin(TAU * f * 1.5 * tt) * 0.20 + sin(TAU * f * 2.0 * tt) * 0.15
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_heal_pickup(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var notes: Array[float] = [587.33, 880.0, 1174.66]
	for i in range(n):
		var t := float(i) / float(n)
		var idx := mini(2, int(t * 3.0))
		var lt := fmod(t * 3.0, 1.0)
		var f: float = notes[idx]
		var env := minf(lt * 22.0, 1.0) * pow(1.0 - lt * 0.85, 1.3)
		var tt := float(i) / float(SAMPLE_RATE)
		var sig := sin(TAU * f * tt) * 0.72 + sin(TAU * f * 2.0 * tt) * 0.28
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_one_up_fanfare(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	# Classic celebratory rising arcade 1-UP arpeggio!
	var notes: Array[float] = [659.25, 783.99, 1318.51, 1046.50, 1174.66, 1567.98]
	for i in range(n):
		var t := float(i) / float(n)
		var idx := mini(notes.size() - 1, int(t * float(notes.size())))
		var lt := fmod(t * float(notes.size()), 1.0)
		var f: float = notes[idx]
		var env := minf(lt * 26.0, 1.0) * pow(1.0 - lt * 0.80, 1.15)
		if idx == notes.size() - 1:
			env = minf(lt * 20.0, 1.0) * pow(1.0 - lt, 1.1)
		var tt := float(i) / float(SAMPLE_RATE)
		var sig := sin(TAU * f * tt) * 0.68 + sin(TAU * f * 2.0 * tt) * 0.22 + sin(TAU * f * 3.0 * tt) * 0.10
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_life_lost(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var freq := lerpf(420.0, 72.0, pow(t, 0.75))
		phase += TAU * freq / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.16)
		var env := minf(t * 24.0, 1.0) * pow(1.0 - t, 1.25)
		s[i] = (sin(phase) * 0.55 + sin(phase * 1.5) * 0.20 + lp * 0.50) * env * amp
	return _pack_pcm16(s)

func _gen_barrel_roll(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var arch := sin(PI * t)
		var freq := lerpf(160.0, 460.0, arch)
		phase += TAU * freq / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), lerpf(0.08, 0.34, arch))
		var env := pow(arch, 1.1)
		s[i] = (lp * 0.95 + sin(phase) * 0.35 + sin(phase * 1.5) * 0.15) * env * amp
	return _pack_pcm16(s)

func _gen_hit_thud(dur: float, amp: float) -> AudioStreamWAV:
	# Crisp low percussive armor impact thud (zero high-pitched pling!)
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var freq := lerpf(210.0, 62.0, pow(t, 0.55))
		phase += TAU * freq / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.28)
		var env := minf(t * 60.0, 1.0) * pow(1.0 - t, 2.2)
		s[i] = (sin(phase) * 0.65 + lp * 0.45) * env * amp
	return _pack_pcm16(s)

func _gen_heat_warn(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(n)
		var env := minf(t * 25.0, 1.0) * pow(1.0 - t, 1.4)
		var tt := float(i) / float(SAMPLE_RATE)
		var f := 440.0 if t < 0.5 else 520.0
		s[i] = (sin(TAU * f * tt) * 0.7 + sin(TAU * f * 1.5 * tt) * 0.25) * env * amp
	return _pack_pcm16(s)

func _gen_overheat_vent(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var hp := 0.0
	var prev_r := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var rnd := randf_range(-1.0, 1.0)
		hp = rnd - prev_r * 0.85
		prev_r = rnd
		lp = lerpf(lp, hp, lerpf(0.45, 0.14, t))
		var freq := lerpf(320.0, 110.0, pow(t, 0.7))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := minf(t * 28.0, 1.0) * pow(1.0 - t, 1.35)
		s[i] = (lp * 0.85 + sin(phase) * 0.35) * env * amp
	return _pack_pcm16(s)

func _gen_powerup_chime(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var notes: Array[float] = [440.0, 554.37, 659.25, 880.0]
	for i in range(n):
		var t := float(i) / float(n)
		var idx := mini(3, int(t * 4.0))
		var lt := fmod(t * 4.0, 1.0)
		var f: float = notes[idx]
		var env := minf(lt * 22.0, 1.0) * pow(1.0 - lt * 0.78, 1.2)
		var tt := float(i) / float(SAMPLE_RATE)
		s[i] = (sin(TAU * f * tt) * 0.65 + sin(TAU * f * 2.0 * tt) * 0.25 + sin(TAU * f * 0.5 * tt) * 0.15) * env * amp
	return _pack_pcm16(s)

func _gen_boss_charge(dur: float, amp: float) -> AudioStreamWAV:
	# Deep ominous rising sci-fi plasma capacitor charge hum before boss volleys!
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var freq := lerpf(92.0, 360.0, pow(t, 1.5))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(t, 0.65) * (1.0 - smoothstep(0.88, 1.0, t))
		var sig := sin(phase) * 0.55 + sin(phase * 2.01) * 0.25 + sin(phase * 0.5) * 0.30
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_boss_white_beam(dur: float, amp: float) -> AudioStreamWAV:
	# Blazing coherent white-light energy beam discharge (resonant sub-punch + pure crystalline beam shimmer!)
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var p_low := 0.0
	var p_hi := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var f_low := lerpf(240.0, 78.0, pow(t, 0.55))
		var f_hi := lerpf(1680.0, 920.0, pow(t, 0.72)) + sin(t * 55.0) * 65.0
		p_low += TAU * f_low / float(SAMPLE_RATE)
		p_hi += TAU * f_hi / float(SAMPLE_RATE)
		var env := minf(t * 48.0, 1.0) * pow(1.0 - t, 1.15)
		var sig := sin(p_low) * 0.50 + sin(p_hi) * 0.32 + sin(p_hi * 1.5) * 0.18
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_boss_pink_circle(dur: float, amp: float) -> AudioStreamWAV:
	# Whirling neon-pink laser ring launch pulse (energetic harmonic plasma chakram sweep!)
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var mod := 1.0 + 0.18 * sin(TAU * 14.0 * t)
		var freq := lerpf(1180.0, 340.0, pow(t, 0.62)) * mod
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := minf(t * 36.0, 1.0) * pow(1.0 - t, 1.35)
		var sig := sin(phase) * 0.62 + sin(phase * 2.02) * 0.26 + sin(phase * 0.5) * 0.20
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_pink_beam_pulse(dur: float, amp: float) -> AudioStreamWAV:
	# Smooth shimmering crystalline solid pink energy beam hum for the Prism Pink Beam Cannon!
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var vib := 1.0 + 0.04 * sin(TAU * 22.0 * t)
		p1 += TAU * (640.0 * vib) / float(SAMPLE_RATE)
		p2 += TAU * (1285.0 * vib) / float(SAMPLE_RATE)
		var env := sin(PI * t)
		var sig := sin(p1) * 0.45 + sin(p2) * 0.30 + sin(p1 * 0.5) * 0.25
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_pink_beam_hyper(dur: float, amp: float) -> AudioStreamWAV:
	# Powerful resonant DNA-helix merged super-beam harmonic roar (deep sub + bright crystalline overtone!)
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var p_sub := 0.0
	var p_mid := 0.0
	var p_hi := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var swirl := 1.0 + 0.07 * sin(TAU * 16.0 * t)
		p_sub += TAU * (215.0 * swirl) / float(SAMPLE_RATE)
		p_mid += TAU * (760.0 * swirl) / float(SAMPLE_RATE)
		p_hi += TAU * (1525.0 * swirl) / float(SAMPLE_RATE)
		var env := sin(PI * t)
		var sig := sin(p_sub) * 0.42 + sin(p_mid) * 0.34 + sin(p_hi) * 0.24
		s[i] = sig * env * amp
	return _pack_pcm16(s)

func _gen_minigun_shot(dur: float, amp: float) -> AudioStreamWAV:
	# Snappy ballistic Vulcan rotary cannon punch + metallic breech transient (rapid BRRRRT when fired ~20/s!)
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var freq := lerpf(340.0, 92.0, pow(t, 0.48))
		phase += TAU * freq / float(SAMPLE_RATE)
		var rnd := randf_range(-1.0, 1.0)
		lp = lerpf(lp, rnd, 0.38)
		var crack := rnd * pow(1.0 - t, 6.0) * 0.72
		var env := minf(t * 75.0, 1.0) * pow(1.0 - t, 2.0)
		s[i] = (sin(phase) * 0.56 + lp * 0.48 + crack) * env * amp
	return _pack_pcm16(s)
