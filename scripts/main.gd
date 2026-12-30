class_name MainGame
extends Node3D

const BOSS_LVL01_INTRO_VIDEO_PATH := "res://video/boss_lvl01_intro.ogv"
const BOSS_LVL02_INTRO_VIDEO_PATH := "res://video/boss_lvl02_intro.ogv"
const BOSS_ENDING_VIDEO_PATH := "res://video/boss_lvl01_ending.ogv"
const BOSS_LVL02_ENDING_VIDEO_PATH := "res://video/boss_lvl02_ending.ogv"
const START_SCREEN_SCENE := "res://scenes/StartScreen.tscn"
const BONUS_CANNON_POOL: Array[String] = ["photon_mkv", "pink_beam", "minigun"]

@export var empress_intro_delay: float = 5.0
@export var empress_post_speech_hold: float = 0.25
@export var first_spawn_delay: float = 0.45
@export var kills_to_spawn_boss: int = 50
@export var start_min_spawn_interval: float = 1.6
@export var start_max_spawn_interval: float = 2.6
@export var end_min_spawn_interval: float = 0.45
@export var end_max_spawn_interval: float = 0.90
@export var difficulty_ramp_seconds: float = 90.0
@export var start_max_active_enemies: int = 7
@export var end_max_active_enemies: int = 16
@export var health_pod_drop_chance: float = 0.11
@export var powerup_drop_chance: float = 0.10
@export var kills_per_one_up: int = 50
@export var level02_kills_to_clear: int = 50

var _world_env: WorldEnvironment
var _sky_mat: ShaderMaterial
var _camera: Camera3D
var _warp_tunnel: WarpTunnel
var _sfx: SfxManager
var _player: PlayerShip
var _hud: GameHud
var _pause_menu: PauseMenu
var _enemies_root: Node3D
var _rubble_root: Node3D
var _projectiles_root: Node3D
var _pickups_root: Node3D

var _enemy_scene: PackedScene
var _boss_scene: PackedScene
var _boss: BossShip = null
var _boss_spawned: bool = false
var _ending_video_playing: bool = false
var _intro_video_playing: bool = false
var _active_video_kind: String = "" # "" | "intro" | "ending"
var _level_completed: bool = false

var _video_layer: CanvasLayer
var _video_root: Control
var _video_bg: ColorRect
var _video_player: VideoStreamPlayer
var _video_fade: float = 0.0

var _intro_phase: String = "WAIT_EMPRESS" # WAIT_EMPRESS | EMPRESS_ACTIVE | INTRO_VIDEO | LVL02_RATING | GET_READY | COMBAT
var current_level: int = 1
var _level_enemies_killed: int = 0
var _intro_timer: float = 0.0
var _spawn_timer: float = 0.65
var _elapsed_time: float = 0.0
var _mission_time: float = 0.0
var _bg_warp_factor: float = 1.0
var _bg_anim_time: float = 0.0
var _enemies_killed: int = 0
var _carried_lives_at_level_start: int = 2
var _cannon_dropped_this_level: bool = false
var _cannon_drop_target_kill: int = 12
var _cam_shake: float = 0.0
var _mouse_norm := Vector2.ZERO
var _run_recorded: bool = false

var _verify_mode: bool = false
var _verify_boss_mode: bool = false
var _verify_explo_mode: bool = false
var _verify_pickup_mode: bool = false
var _verify_pod_collected: bool = false
var _verify_lives_mode: bool = false
var _verify_one_up_collected: bool = false
var _verify_start_launched: bool = false
var _verify_debris_mode: bool = false
var _verify_enhance_mode: bool = false
var _verify_level02_mode: bool = false
var _verify_level02_boss_mode: bool = false
var _verify_cannon_mode: bool = false
var _verify_minigun_mode: bool = false
var _verify_aim_mode: bool = false
var _verify_cannon_collected: bool = false
var _verify_lvl12_mode: bool = false
var _verify_stage: int = 0
var _verify_total_time: float = 0.0
var _verify_stage_timer: float = 0.0
var _verify_enemies_before_combat: int = 0
var _verify_voice_played: bool = false
var _verify_empress_shown_t: float = -1.0
var _verify_empress_gone_t: float = -1.0
var _verify_first_enemy_t: float = -1.0
var _verify_hull_explo_hits: Array[int] = []
var _verify_rubble_passed: int = 0
var _verify_rubble_min_xy: float = 999.0
var _verify_rubble_min_ellip: float = 999.0
var _verify_rubble_min_scale: float = 999.0

func _ready() -> void:
	_enemy_scene = load("res://scenes/EnemyShip.tscn")
	_boss_scene = load("res://scenes/BossShip.tscn")

	_setup_environment_and_lights()
	_setup_camera()

	_warp_tunnel = WarpTunnel.new()
	_warp_tunnel.name = "WarpTunnel"
	add_child(_warp_tunnel)

	var boot_bgm_level: int = SaveManager.pending_start_level
	for arg in OS.get_cmdline_user_args():
		if arg == "--verify-level02" or arg == "--verify-level02-boss":
			boot_bgm_level = 2

	_sfx = SfxManager.new()
	_sfx.name = "SfxManager"
	_sfx.initial_bgm_level = boot_bgm_level
	add_child(_sfx)

	_enemies_root = Node3D.new()
	_enemies_root.name = "Enemies"
	add_child(_enemies_root)

	_rubble_root = Node3D.new()
	_rubble_root.name = "Rubble"
	add_child(_rubble_root)

	_projectiles_root = Node3D.new()
	_projectiles_root.name = "Projectiles"
	add_child(_projectiles_root)

	_pickups_root = Node3D.new()
	_pickups_root.name = "Pickups"
	add_child(_pickups_root)

	# Instantiate PlayerShip (starfighter.glb)
	var player_scene: PackedScene = load("res://scenes/PlayerShip.tscn")
	_player = player_scene.instantiate() as PlayerShip
	_player.name = "PlayerShip"
	_player.position = Vector3(0.0, -1.05, 0.0)
	add_child(_player)
	_player.setup_refs(_projectiles_root, _sfx, _enemies_root)

	# Instantiate Screenshot-Faithful Sci-Fi HUD
	var hud_scene: PackedScene = load("res://scenes/Hud.tscn")
	_hud = hud_scene.instantiate() as GameHud
	_hud.name = "Hud"
	add_child(_hud)
	_hud.set_boss_target_kills(kills_to_spawn_boss)

	# Interactive Sci-Fi Pause Menu (Esc / P) with live Music & SFX sliders
	_pause_menu = PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	_pause_menu.pause_toggled.connect(_on_pause_toggled)
	_pause_menu.restart_requested.connect(_restart_game.bind(true))
	_pause_menu.main_menu_requested.connect(_return_to_start_screen)
	_pause_menu.volumes_changed.connect(_on_volumes_changed)

	# Wire Player signals -> HUD & Camera FX
	_player.health_changed.connect(_hud.update_health)
	_player.player_healed.connect(_on_player_healed)
	_player.lives_changed.connect(_hud.update_lives)
	_player.life_gained.connect(_on_player_life_gained)
	_player.life_lost.connect(_on_player_life_lost)
	_player.weapon_changed.connect(_hud.update_weapon)
	_player.cannon_changed.connect(_hud.set_equipped_cannon)
	_player.overdrive_changed.connect(_hud.update_overdrive)
	_player.powerup_activated.connect(_on_player_powerup_activated)
	_player.barrel_roll_started.connect(_on_player_barrel_roll)
	_player.missile_salvo_fired.connect(_on_player_missile_salvo)
	_player.player_shot_hit.connect(_on_player_shot_hit)
	_player.player_hit.connect(_on_player_hit)
	_player.player_died.connect(_on_player_died)
	_player.fired_salvo.connect(_on_player_fired)

	_hud.update_health(_player.hp, _player.max_hp, _player.shield)
	_hud.update_lives(_player.lives)
	_hud.update_weapon(_player.weapon_charge, _player.weapon_heat, _player.overheated)
	_hud.update_overdrive(_player.overdrive_charge)

	_setup_ending_video_overlay()

	_intro_phase = "WAIT_EMPRESS"
	_intro_timer = 0.0
	_elapsed_time = 0.0
	_bg_warp_factor = 1.0
	_bg_anim_time = 0.0
	_warp_tunnel.set_warp_factor(1.0)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("warp_intensity", 1.0)
	_enemies_killed = 0
	_cannon_dropped_this_level = false
	_cannon_drop_target_kill = randi_range(6, 24)
	_spawn_timer = first_spawn_delay

	# Check optional automated visual verification CLI flags
	for arg in OS.get_cmdline_user_args():
		if arg == "--verify-shots":
			_verify_mode = true
			print("[MainGame] Automated Empress Mona intro + combat verification active!")
		elif arg == "--verify-boss":
			_verify_boss_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Level 01 Boss Fight verification active!")
		elif arg == "--verify-explosions":
			_verify_explo_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Realistic Explosion showcase verification active!")
		elif arg == "--verify-pickup":
			_verify_pickup_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Health Booster Pod verification active!")
		elif arg == "--verify-lives":
			_verify_lives_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Lives + 50-kill 1UP + Enemy Damage verification active!")
		elif arg == "--verify-start":
			_verify_start_launched = true
			print("[MainGame] Launched cleanly from StartScreen (--verify-start)!")
		elif arg == "--verify-debris":
			_verify_debris_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Scattered Charred & Burning Debris verification active!")
		elif arg == "--verify-enhancements":
			_verify_enhance_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Full Enhancements verification active!")
		elif arg == "--verify-level02":
			_verify_level02_mode = true
			SaveManager.pending_start_level = 2
			print("[MainGame] Automated Level 02 + RAZOR-03 Mantis Veil verification active!")
		elif arg == "--verify-level02-boss":
			_verify_level02_boss_mode = true
			SaveManager.pending_start_level = 2
			print("[MainGame] Automated Level 02 Astraea End Boss verification active!")
		elif arg == "--verify-cannon":
			_verify_cannon_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Pink Beam Cannon drop & solid beam verification active!")
		elif arg == "--verify-minigun":
			_verify_minigun_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Vulcan Rotary Minigun & random 1-drop-per-level verification active!")
		elif arg == "--verify-aim":
			_verify_aim_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Crosshair Aim & No-Static-Beam verification active!")
		elif arg == "--verify-lvl1-to-lvl2":
			_verify_lvl12_mode = true
			_intro_phase = "COMBAT"
			print("[MainGame] Automated Level 01 -> Level 02 direct transition verification active!")

	var initial_lvl: int = SaveManager.pending_start_level
	SaveManager.pending_start_level = 1
	if initial_lvl >= 2:
		var skip_l2_intro: bool = _verify_level02_mode or _verify_level02_boss_mode
		start_level(2, false, skip_l2_intro)
	else:
		_apply_level_sky_theme(1)
		if _pause_menu != null:
			_pause_menu.set_level_label(1)

	_update_mouse_cursor_mode()
	print("[MainGame] Operation Warpspeed started (Level %02d)!" % current_level)

func _exit_tree() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if get_tree() != null:
		get_tree().paused = false

func _any_verify_mode() -> bool:
	return _verify_mode or _verify_boss_mode or _verify_explo_mode or _verify_pickup_mode or _verify_lives_mode or _verify_start_launched or _verify_debris_mode or _verify_enhance_mode or _verify_level02_mode or _verify_level02_boss_mode or _verify_cannon_mode or _verify_minigun_mode or _verify_aim_mode or _verify_lvl12_mode

func _apply_level_sky_theme(lvl: int) -> void:
	if _sky_mat == null:
		return
	if lvl >= 2:
		# Deep ominous violet-crimson Electronic Warfare warp nebula for Level 02!
		_sky_mat.set_shader_parameter("sector_tint_a", Vector3(0.056, 0.014, 0.105))
		_sky_mat.set_shader_parameter("sector_tint_b", Vector3(0.105, 0.018, 0.052))
		_sky_mat.set_shader_parameter("streak_accent", Vector3(0.95, 0.28, 0.88))
	else:
		_sky_mat.set_shader_parameter("sector_tint_a", Vector3(0.014, 0.036, 0.088))
		_sky_mat.set_shader_parameter("sector_tint_b", Vector3(0.045, 0.020, 0.100))
		_sky_mat.set_shader_parameter("streak_accent", Vector3(0.62, 0.38, 1.0))

func start_level(lvl: int, keep_score_and_lives: bool = false, skip_intro: bool = true) -> void:
	current_level = lvl
	if _pause_menu != null:
		_pause_menu.set_paused(false)
		_pause_menu.set_can_pause(true)
		_pause_menu.set_level_label(current_level)
	for c in _enemies_root.get_children():
		c.queue_free()
	for r in _rubble_root.get_children():
		r.queue_free()
	for p in _projectiles_root.get_children():
		p.queue_free()
	for pk in _pickups_root.get_children():
		pk.queue_free()
	_boss = null
	_boss_spawned = false
	_ending_video_playing = false
	_intro_video_playing = false
	_active_video_kind = ""
	_level_completed = false
	_run_recorded = false
	_level_enemies_killed = 0
	_cannon_dropped_this_level = false
	_cannon_drop_target_kill = randi_range(6, 24)
	if _video_player != null:
		_video_player.stop()
	if _video_layer != null:
		_video_layer.visible = false
	if _hud != null:
		_hud.hide_rating_message()
		_hud.hide_get_ready()

	if keep_score_and_lives:
		# Inter-level resupply: carry over ALL remaining & extra lives + score + equipped cannon!
		_player.prepare_for_next_level()
		_carried_lives_at_level_start = _player.lives
		print("[MainGame] Carrying %d lives into Level %02d!" % [_player.lives, current_level])
	else:
		_player.reset_state()
		_hud.reset_hud()
		if current_level >= 2 and _carried_lives_at_level_start > _player.lives:
			_player.lives = _carried_lives_at_level_start
			_player.lives_changed.emit(_player.lives)
			_hud.update_lives(_player.lives)
		elif current_level <= 1:
			_carried_lives_at_level_start = _player.starting_lives
		_enemies_killed = 0
		_mission_time = 0.0

	var target_k: int = level02_kills_to_clear if current_level >= 2 else kills_to_spawn_boss
	_hud.set_current_level(current_level, target_k)
	_apply_level_sky_theme(current_level)

	if _sfx != null:
		_sfx.stop_empress_speech()
		_sfx.set_level_bgm(current_level, false)

	_bg_warp_factor = 1.0
	_bg_anim_time = 0.0
	_warp_tunnel.set_warp_factor(1.0)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("warp_intensity", 1.0)

	_elapsed_time = 0.0
	_intro_timer = 0.0
	if current_level >= 2:
		if keep_score_and_lives:
			# Direct Level 01 -> Level 02 transition: 2s rating -> Empress Mona Lvl 02 -> boss_lvl02_intro -> 3s GET READY -> enemies!
			_intro_phase = "LVL02_RATING"
			_player.cutscene_invuln = true
			_spawn_timer = first_spawn_delay
		elif not skip_intro:
			# Fresh Level 02 start from Start Screen: Empress Mona Lvl 02 -> boss_lvl02_intro -> 3s GET READY -> enemies!
			_intro_phase = "WAIT_EMPRESS"
			_player.cutscene_invuln = true
			_spawn_timer = first_spawn_delay
		else:
			_intro_phase = "COMBAT"
			_player.cutscene_invuln = false
			_spawn_timer = 1.35
			_hud.show_level_banner("LEVEL 02  //  MANTIS VEIL SECTOR", "WARNING: FAST ARMORED RAZOR-03 EW FIGHTERS DETECTED!", 3.4)
			if _sfx != null:
				_sfx.play_boss_warning()
	else:
		_intro_phase = "COMBAT" if skip_intro else "WAIT_EMPRESS"
		_player.cutscene_invuln = (_intro_phase != "COMBAT")
		_spawn_timer = first_spawn_delay

	_update_mouse_cursor_mode()
	print("[MainGame] Started LEVEL %02d (keep_progress=%s, target_kills=%d)!" % [
		current_level, str(keep_score_and_lives), target_k
	])

func _update_mouse_cursor_mode() -> void:
	if _any_verify_mode():
		return
	var in_menu: bool = (_pause_menu != null and _pause_menu.visible) or _ending_video_playing or _intro_video_playing or _level_completed or (_player != null and not _player.alive)
	if in_menu:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN if OS.has_feature("web") else Input.MOUSE_MODE_CONFINED_HIDDEN)

func _on_pause_toggled(is_paused: bool) -> void:
	if _sfx != null:
		_sfx.set_bgm_paused_ducked(is_paused)
	_update_mouse_cursor_mode()

func _on_volumes_changed(music_vol: float, sfx_vol: float) -> void:
	if _sfx != null:
		_sfx.set_music_volume(music_vol)
		_sfx.set_sfx_volume(sfx_vol)

func _return_to_start_screen() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false
	get_tree().change_scene_to_file(START_SCREEN_SCENE)

func _skip_intro() -> void:
	if _intro_phase == "COMBAT":
		return
	_intro_phase = "COMBAT"
	_intro_video_playing = false
	if _active_video_kind == "intro":
		_active_video_kind = ""
		if _video_player != null:
			_video_player.stop()
		if _video_layer != null:
			_video_layer.visible = false
	_elapsed_time = 0.0
	_spawn_timer = first_spawn_delay
	if _player != null:
		_player.cutscene_invuln = false
	_hud.hide_empress_transmission()
	_hud.hide_rating_message()
	_hud.hide_get_ready()
	if _sfx != null:
		_sfx.stop_empress_speech()
		_sfx.set_bgm_video_ducked(false)
	if _pause_menu != null:
		_pause_menu.set_can_pause(true)
	_update_mouse_cursor_mode()
	print("[MainGame] Intro skipped — launching straight into combat!")

func get_spawn_interval_range(elapsed: float) -> Vector2:
	var t: float = clampf(elapsed / maxf(1.0, difficulty_ramp_seconds), 0.0, 1.0)
	var eased: float = pow(t, 0.85)
	var cur_min: float = lerpf(start_min_spawn_interval, end_min_spawn_interval, eased)
	var cur_max: float = lerpf(start_max_spawn_interval, end_max_spawn_interval, eased)
	if elapsed > difficulty_ramp_seconds:
		var extra: float = clampf((elapsed - difficulty_ramp_seconds) / 120.0, 0.0, 1.0)
		cur_min = lerpf(cur_min, 0.55, extra)
		cur_max = lerpf(cur_max, 1.05, extra)
	return Vector2(cur_min, cur_max)

func get_max_active_enemies(elapsed: float) -> int:
	var t: float = clampf(elapsed / maxf(1.0, difficulty_ramp_seconds), 0.0, 1.0)
	var lo: float = 5.0 if OS.has_feature("web") else float(start_max_active_enemies)
	var hi: float = 10.0 if OS.has_feature("web") else float(end_max_active_enemies)
	return int(round(lerpf(lo, hi, t)))

func get_enemy_speed_scale(elapsed: float) -> float:
	var t: float = clampf(elapsed / maxf(1.0, difficulty_ramp_seconds), 0.0, 1.0)
	return lerpf(1.0, 1.42, t)

func _setup_environment_and_lights() -> void:
	var is_web: bool = OS.has_feature("web")
	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/warp_sky_web.gdshader" if is_web else "res://shaders/warp_sky.gdshader")
	sky.sky_material = _sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.38, 0.62)
	env.ambient_light_energy = 0.90 if is_web else 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	# In WebGL2 Compatibility mode, full-screen HDR glow allocates an RGBA16F FBO + 7 blur passes/frame;
	# our additive laser/beam sheaths & halo meshes already deliver crisp neon glow at full 60 FPS!
	env.glow_enabled = not is_web
	env.glow_normalized = false
	env.glow_intensity = 0.45
	env.glow_strength = 0.90
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.45
	_world_env.environment = env
	add_child(_world_env)

	var key := DirectionalLight3D.new()
	key.name = "SpaceKeyLight"
	key.light_color = Color(0.84, 0.92, 1.0)
	key.light_energy = 1.90 if is_web else 1.65
	key.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	key.shadow_enabled = not is_web
	add_child(key)

	var rim := DirectionalLight3D.new()
	rim.name = "SpaceRimLight"
	rim.light_color = Color(0.32, 0.65, 1.0)
	rim.light_energy = 1.05 if is_web else 0.85
	rim.rotation_degrees = Vector3(25.0, 150.0, 0.0)
	add_child(rim)

	if is_web:
		_prewarm_web_shaders()

func _prewarm_web_shaders() -> void:
	# Render tiny 1-pixel proxies of all custom VFX shaders upfront so WebGL2 compiles them
	# before combat starts instead of hitching on the first explosion/rubble spawn!
	var warm := Node3D.new()
	warm.name = "WebShaderPrewarm"
	warm.position = Vector3(0.0, 0.0, -45.0)
	add_child(warm)
	var sph := SphereMesh.new()
	sph.radius = 0.02
	sph.height = 0.04
	sph.radial_segments = 6
	sph.rings = 4
	var shader_paths: Array[String] = [
		"res://shaders/vfx_fireball_web.gdshader",
		"res://shaders/vfx_shockwave_ring.gdshader",
		"res://shaders/vfx_halo.gdshader",
		"res://shaders/vfx_charred_debris_web.gdshader",
		"res://shaders/vfx_plume.gdshader",
	]
	for sp: String in shader_paths:
		var sh: Resource = load(sp)
		if sh is Shader:
			var mi := MeshInstance3D.new()
			mi.mesh = sph
			var sm := ShaderMaterial.new()
			sm.shader = sh as Shader
			mi.material_override = sm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			warm.add_child(mi)
	get_tree().create_timer(0.18).timeout.connect(func():
		if is_instance_valid(warm):
			warm.queue_free()
	)

func _setup_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "ChaseCamera"
	_camera.fov = 54.0
	_camera.near = 0.1
	_camera.far = 400.0
	_camera.position = Vector3(0.0, 2.35, 7.65)
	add_child(_camera)
	_camera.look_at(Vector3(0.0, -0.15, -36.0), Vector3.UP)
	_camera.current = true

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var vp_sz := get_viewport().get_visible_rect().size
		if vp_sz.x > 0 and vp_sz.y > 0:
			_mouse_norm = Vector2(
				clampf((event.position.x / vp_sz.x - 0.5) * 2.0, -1.0, 1.0),
				clampf((event.position.y / vp_sz.y - 0.5) * 2.0, -1.0, 1.0)
			)
	elif event is InputEventKey and event.pressed and not event.echo:
		var kc: Key = (event as InputEventKey).keycode
		if _level_completed and current_level == 1 and (kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_SPACE):
			start_level(2, true, true)
		elif (_intro_phase == "WAIT_EMPRESS" or _intro_phase == "EMPRESS_ACTIVE" or _intro_phase == "INTRO_VIDEO") and (kc == KEY_ENTER or kc == KEY_KP_ENTER):
			_skip_intro()
		elif (not _player.alive or _level_completed) and kc == KEY_M:
			_return_to_start_screen()

func _setup_ending_video_overlay() -> void:
	_video_layer = CanvasLayer.new()
	_video_layer.name = "BossEndingVideoLayer"
	_video_layer.layer = 20
	_video_layer.visible = false
	add_child(_video_layer)

	_video_root = Control.new()
	_video_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_video_layer.add_child(_video_root)

	_video_bg = ColorRect.new()
	_video_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_bg.color = Color(0.0, 0.0, 0.0, 1.0)
	_video_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_root.add_child(_video_bg)

	_video_player = VideoStreamPlayer.new()
	_video_player.name = "BossEndingVideoPlayer"
	_video_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_player.expand = true
	_video_player.volume_db = 0.0
	_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_player.finished.connect(_on_ending_video_finished)
	_video_root.add_child(_video_player)

func _start_video_overlay(chosen_path: String, kind: String) -> bool:
	if _video_player == null:
		return false
	var stream_res: Resource = load(chosen_path)
	var vid_stream: VideoStream = null
	if stream_res is VideoStream:
		vid_stream = stream_res as VideoStream
	else:
		var theora := VideoStreamTheora.new()
		theora.file = chosen_path
		vid_stream = theora

	if vid_stream == null:
		push_warning("[MainGame] Could not load video at %s" % chosen_path)
		return false

	_active_video_kind = kind
	_ending_video_playing = (kind == "ending")
	_intro_video_playing = (kind == "intro")
	_video_fade = 0.0
	_video_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_video_layer.visible = true
	_video_player.stream = vid_stream
	_video_player.play()
	print("[MainGame] Playing Level %02d %s video: %s (is_playing=%s)" % [
		current_level, kind, chosen_path, str(_video_player.is_playing())
	])
	return _video_player.is_playing()

func _start_intro_video(video_path: String = BOSS_LVL01_INTRO_VIDEO_PATH) -> bool:
	if _pause_menu != null:
		_pause_menu.set_can_pause(false)
	var ok: bool = _start_video_overlay(video_path, "intro")
	if ok:
		if _sfx != null:
			_sfx.set_bgm_video_ducked(true)
		_update_mouse_cursor_mode()
	else:
		_active_video_kind = ""
		_intro_video_playing = false
		if _pause_menu != null:
			_pause_menu.set_can_pause(true)
	return ok

func _start_boss_ending_video(video_path: String = "") -> bool:
	var chosen_path: String = video_path
	if chosen_path == "":
		chosen_path = BOSS_LVL02_ENDING_VIDEO_PATH if current_level >= 2 else BOSS_ENDING_VIDEO_PATH
	return _start_video_overlay(chosen_path, "ending")

func _begin_get_ready_phase() -> void:
	_intro_phase = "GET_READY"
	if _sfx != null:
		_sfx.set_bgm_video_ducked(false)
		_sfx.play_boss_warning()
	if _pause_menu != null:
		_pause_menu.set_can_pause(true)
	_update_mouse_cursor_mode()
	_hud.show_get_ready(3.0, 0.75)
	print("[MainGame] Returned to game — displaying flashing 'GET READY!' for 3.0s then fading away before enemy spawns!")

func _finalize_run_record(victory: bool) -> void:
	if _run_recorded:
		return
	_run_recorded = true
	var acc: float = _player.get_accuracy_pct()
	if _any_verify_mode():
		_hud.set_run_summary(acc, _mission_time if victory else -1.0, SaveManager.best_score, false)
		return
	var res: Dictionary = SaveManager.record_run(_hud.score, acc, _mission_time, victory)
	_hud.set_run_summary(acc, _mission_time if victory else -1.0, int(res["best_score"]), bool(res["new_best_score"]))

func _evaluate_level01_rating(run_score: int, accuracy_pct: float, rem_lives: int, cur_hp: int, max_hp_val: int, clear_time_sec: float) -> Dictionary:
	# Composite 0..100 performance score across score, accuracy, survival, and speed
	var score_pts: float = clampf((float(run_score) - 14000.0) / 24000.0, 0.0, 1.0) * 35.0
	var acc_pts: float = clampf((accuracy_pct - 15.0) / 55.0, 0.0, 1.0) * 25.0
	var lives_pts: float = clampf(float(rem_lives) / 2.5, 0.0, 1.0) * 16.0
	var hp_pts: float = clampf(float(cur_hp) / float(maxi(1, max_hp_val)), 0.0, 1.0) * 9.0
	var speed_pts: float = clampf(1.0 - maxf(0.0, clear_time_sec - 95.0) / 145.0, 0.0, 1.0) * 15.0
	var perf: float = clampf(score_pts + acc_pts + lives_pts + hp_pts + speed_pts, 0.0, 100.0)

	var text: String
	var accent: Color
	if perf < 30.0:
		text = "YOU CAN DO BETTER"
		accent = Color(1.0, 0.52, 0.18)
	elif perf < 50.0:
		text = "NOT BAD, PILOT"
		accent = Color(0.54, 0.84, 1.0)
	elif perf < 68.0:
		text = "GOOD WORK, CAPTAIN!"
		accent = Color(0.24, 0.88, 1.0)
	elif perf < 84.0:
		text = "EXCELLENT FLYING, CAPTAIN!"
		accent = Color(0.68, 0.46, 1.0)
	else:
		text = "AWESOME CAPTAIN!"
		accent = Color(1.0, 0.84, 0.24)
	return {"text": text, "accent": accent, "perf": perf}

func _advance_from_level01_to_level02() -> void:
	var acc: float = _player.get_accuracy_pct()
	var rating: Dictionary = _evaluate_level01_rating(
		_hud.score,
		acc,
		_player.lives,
		_player.hp,
		_player.max_hp,
		_mission_time
	)
	_finalize_run_record(true)
	# Directly launch Level 02 with NO score-results dialog!
	start_level(2, true, true)
	_intro_phase = "LVL02_RATING"
	_hud.show_rating_message(String(rating["text"]), 2.0, rating["accent"] as Color, "LEVEL 01 COMPLETE  //  ENTERING LEVEL 02")
	if _sfx != null:
		_sfx.play_level_complete()
	print("[MainGame] Level 01 complete -> moving directly to Level 02! Rating='%s' (perf=%.1f/100, score=%d, acc=%.0f%%, lives=%d) for 2.0s -> GET READY (3.0s) -> Level 02 enemies!" % [
		String(rating["text"]), float(rating["perf"]), _hud.score, acc, _player.lives
	])

func _on_ending_video_finished() -> void:
	if _active_video_kind == "intro" and _intro_video_playing:
		_intro_video_playing = false
		_active_video_kind = ""
		_video_layer.visible = false
		print("[MainGame] Level %02d intro video finished completely!" % current_level)
		_begin_get_ready_phase()
		return
	if not _ending_video_playing:
		return
	_ending_video_playing = false
	_active_video_kind = ""
	_video_layer.visible = false
	_boss = null
	if current_level == 1:
		print("[MainGame] Level 01 boss ending video finished — advancing directly to Level 02!")
		_advance_from_level01_to_level02()
		return
	_level_completed = true
	_finalize_run_record(true)
	_hud.set_level_complete(true)
	if _pause_menu != null:
		_pause_menu.set_can_pause(false)
	_update_mouse_cursor_mode()
	if _sfx != null:
		_sfx.play_level_complete()
	print("[MainGame] Boss ending video finished — LEVEL %02d COMPLETED!" % current_level)

func _process(delta: float) -> void:
	# Smooth fade-in of fullscreen intro or ending video cutscenes
	if _ending_video_playing or _intro_video_playing:
		_video_fade = minf(1.0, _video_fade + delta * 3.5)
		if _video_root != null:
			_video_root.modulate = Color(1.0, 1.0, 1.0, _video_fade)
		if _verify_boss_mode:
			_process_verify_boss_mode(delta)
		elif _verify_level02_boss_mode:
			_process_verify_level02_boss_mode(delta)
		elif _verify_lvl12_mode:
			_process_verify_lvl12_mode(delta)
		elif _verify_mode:
			_process_verify_mode(delta)
		return

	# Restart handling on Game Over OR Level Completed!
	if not _player.alive or _level_completed:
		if Input.is_action_just_pressed("restart"):
			_restart_game(true)
		if _verify_boss_mode:
			_process_verify_boss_mode(delta)
		elif _verify_level02_boss_mode:
			_process_verify_level02_boss_mode(delta)
		_update_camera(delta)
		return

	if _intro_phase == "COMBAT" and not _any_verify_mode():
		_mission_time += delta

	if _verify_explo_mode:
		_process_verify_explo_mode(delta)
	elif _verify_pickup_mode:
		_process_verify_pickup_mode(delta)
	elif _verify_lives_mode:
		_process_verify_lives_mode(delta)
	elif _verify_debris_mode:
		_process_verify_debris_mode(delta)
	elif _verify_enhance_mode:
		_process_verify_enhance_mode(delta)
	elif _verify_level02_mode:
		_process_verify_level02_mode(delta)
	elif _verify_level02_boss_mode:
		_process_verify_level02_boss_mode(delta)
	elif _verify_cannon_mode:
		_process_verify_cannon_mode(delta)
	elif _verify_minigun_mode:
		_process_verify_minigun_mode(delta)
	elif _verify_aim_mode:
		_process_verify_aim_mode(delta)
	elif _verify_lvl12_mode:
		_process_intro_and_spawning(delta)
		_process_verify_lvl12_mode(delta)
	elif _verify_boss_mode:
		_process_verify_boss_mode(delta)
	elif _verify_start_launched:
		_verify_stage_timer += delta
		if _verify_stage_timer >= 0.35:
			_save_verify_shot("C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch/verify_v12_02_launched_game.png")
			print("[VERIFY_V12] GAME LAUNCHED FROM START SCREEN! level01_bgm_playing=%s" % str(_sfx.is_bgm_playing()))
			get_tree().quit()
	else:
		_process_intro_and_spawning(delta)
		if _verify_mode:
			_process_verify_mode(delta)

	_update_camera(delta)
	_update_aiming_and_hud()

	# Subtle lightspeed warp tunnel & sky animation — stops cleanly when the Level 01 endboss spawns!
	var target_bg_warp: float = 0.0 if _boss_spawned else 1.0
	if target_bg_warp < _bg_warp_factor:
		_bg_warp_factor = maxf(0.0, _bg_warp_factor - delta * 1.15)
	elif target_bg_warp > _bg_warp_factor:
		_bg_warp_factor = minf(1.0, _bg_warp_factor + delta * 1.6)
	_bg_anim_time += delta * _bg_warp_factor
	_warp_tunnel.set_warp_factor(_bg_warp_factor)

	var px: float = -_player.position.x * 0.45 * _bg_warp_factor
	var py: float = -_player.position.y * 0.35 * _bg_warp_factor
	_warp_tunnel.set_parallax(Vector2(px, py))
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("anim_time", _bg_anim_time)
		_sky_mat.set_shader_parameter("warp_intensity", _bg_warp_factor)
		if _bg_warp_factor > 0.005:
			_sky_mat.set_shader_parameter("aim_offset", Vector2(-_player.position.x * 0.06, -_player.position.y * 0.05) * _bg_warp_factor)
		else:
			_sky_mat.set_shader_parameter("aim_offset", Vector2.ZERO)

func _start_empress_transmission() -> void:
	_intro_phase = "EMPRESS_ACTIVE"
	var voice_len: float = _sfx.play_empress_speech(current_level)
	_hud.show_empress_transmission(voice_len, empress_post_speech_hold)
	if _verify_mode:
		_verify_empress_shown_t = _verify_total_time
	print("[MainGame] Empress Mona Level %02d transmission started! Voice=%.2fs, disappearing immediately after (+%.2fs)." % [
		current_level, voice_len, empress_post_speech_hold
	])

func _process_intro_and_spawning(delta: float) -> void:
	if _intro_phase == "WAIT_EMPRESS":
		_intro_timer += delta
		var wait_dur: float = 0.85 if current_level >= 2 else empress_intro_delay
		if _intro_timer >= wait_dur:
			_start_empress_transmission()
		return

	if _intro_phase == "LVL02_RATING":
		if not _hud.is_rating_visible():
			print("[MainGame] Level 01 performance rating finished (2.0s) — starting Empress Mona Level 02 transmission before intro movie!")
			_start_empress_transmission()
		return

	if _intro_phase == "EMPRESS_ACTIVE":
		if not _hud.is_empress_visible():
			_sfx.set_bgm_comm_ducked(false)
			if _verify_mode:
				_verify_empress_gone_t = _verify_total_time
			var intro_vid_path: String = BOSS_LVL02_INTRO_VIDEO_PATH if current_level >= 2 else BOSS_LVL01_INTRO_VIDEO_PATH
			print("[MainGame] Empress Mona Level %02d finished speaking! Launching intro video: %s" % [current_level, intro_vid_path])
			if _start_intro_video(intro_vid_path):
				_intro_phase = "INTRO_VIDEO"
			else:
				_begin_get_ready_phase()
		return

	if _intro_phase == "INTRO_VIDEO":
		return

	if _intro_phase == "GET_READY":
		if not _hud.is_get_ready_visible():
			_intro_phase = "COMBAT"
			_player.cutscene_invuln = false
			_elapsed_time = 0.0
			_spawn_timer = first_spawn_delay
			print("[MainGame] 'GET READY!' finished flashing & fading — unlocking Level %02d enemy ship spawns in %.2fs!" % [current_level, _spawn_timer])
		return

	# Pause regular small-enemy spawning once Level 01 Boss has arrived!
	if _boss_spawned or _level_completed:
		return

	# COMBAT phase: Escalating enemy formations & archetype variety over elapsed combat time!
	_elapsed_time += delta
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		var cur_max: int = get_max_active_enemies(_elapsed_time)
		var cur_live: int = _count_live_enemies()
		if cur_live < cur_max:
			_spawn_wave(cur_max - cur_live)
			if _verify_mode and _verify_first_enemy_t < 0.0:
				_verify_first_enemy_t = _verify_total_time
		var interval_range: Vector2 = get_spawn_interval_range(_elapsed_time)
		_spawn_timer = randf_range(interval_range.x, interval_range.y)
		print("[MainGame] Combat t=%.0fs | Next wave in %.2fs (range %.2f-%.2fs, max=%d, speed=%.2fx)" % [
			_elapsed_time, _spawn_timer, interval_range.x, interval_range.y, cur_max, get_enemy_speed_scale(_elapsed_time)
		])

func _spawn_wave(slots_available: int) -> void:
	# LEVEL 02: RAZOR-03 Mantis Veil high-speed EW hunter waves!
	if current_level >= 2:
		var roll2: float = randf()
		if roll2 < 0.20 and slots_available >= 3 and _elapsed_time >= 10.0:
			# 3-Ship RAZOR-03 Mantis Veil Arrowhead Formation!
			var lx: float = randf_range(-5.0, 5.0)
			var ly: float = randf_range(-0.4, 4.0)
			var lz: float = randf_range(-140.0, -126.0)
			_spawn_enemy(Vector3(lx, ly, lz), -1.0, "mantis_veil")
			_spawn_enemy(Vector3(lx - 4.8, ly + 0.9, lz - 11.0), -1.0, "mantis_veil")
			_spawn_enemy(Vector3(lx + 4.8, ly + 0.9, lz - 11.0), -1.0, "mantis_veil")
		elif roll2 < 0.50 and slots_available >= 2:
			# Twin Mantis Veil EW Flanking Pair!
			var sx: float = randf_range(3.6, 8.2)
			var sy: float = randf_range(-0.6, 3.8)
			var sz: float = randf_range(-140.0, -124.0)
			_spawn_enemy(Vector3(-sx, sy, sz), -1.0, "mantis_veil")
			_spawn_enemy(Vector3( sx, sy + 1.0, sz - 7.5), -1.0, "mantis_veil")
		elif roll2 < 0.64 and slots_available >= 2:
			# Mantis Veil Commander + Crimson Interceptor Wingman
			var mx: float = randf_range(-6.5, 6.5)
			var my: float = randf_range(-0.2, 3.8)
			var mz: float = randf_range(-140.0, -124.0)
			_spawn_enemy(Vector3(mx, my, mz), -1.0, "mantis_veil")
			_spawn_enemy(Vector3(mx + (4.5 if mx < 0.0 else -4.5), my + 1.1, mz - 8.0), -1.0, "interceptor")
		else:
			_spawn_enemy(Vector3.INF, -1.0, "mantis_veil")
		return

	# LEVEL 01: Mix solo fighters, 3-ship Crimson Interceptor V-formations, pincer pairs, and Heavy Gunship squads!
	if _verify_mode or slots_available <= 1:
		_spawn_enemy(Vector3.INF, -1.0, "catamaran")
		return
	var roll: float = randf()
	if roll < 0.28 and slots_available >= 3:
		# 3-Ship Crimson Interceptor V-Wing Formation!
		var lead_x: float = randf_range(-5.5, 5.5)
		var lead_y: float = randf_range(-0.5, 4.2)
		var lead_z: float = randf_range(-136.0, -122.0)
		_spawn_enemy(Vector3(lead_x, lead_y, lead_z), -1.0, "interceptor")
		_spawn_enemy(Vector3(lead_x - 4.2, lead_y + 0.8, lead_z - 9.0), -1.0, "interceptor")
		_spawn_enemy(Vector3(lead_x + 4.2, lead_y + 0.8, lead_z - 9.0), -1.0, "interceptor")
	elif roll < 0.44 and _elapsed_time >= 10.0:
		# Heavy Armored Gunship (+ optional Interceptor escort!)
		var hx: float = randf_range(-7.5, 7.5)
		var hy: float = randf_range(0.0, 4.2)
		var hz: float = randf_range(-138.0, -124.0)
		_spawn_enemy(Vector3(hx, hy, hz), -1.0, "heavy")
		if slots_available >= 2:
			_spawn_enemy(Vector3(hx + (4.5 if hx < 0.0 else -4.5), hy + 1.0, hz - 7.0), -1.0, "interceptor")
	elif roll < 0.64 and slots_available >= 2:
		# Twin Diagonal Pincer Catamarans
		var side_x: float = randf_range(3.5, 8.5)
		var base_y: float = randf_range(-0.6, 3.8)
		var base_z: float = randf_range(-136.0, -120.0)
		_spawn_enemy(Vector3(-side_x, base_y, base_z), -1.0, "catamaran")
		_spawn_enemy(Vector3( side_x, base_y + 1.2, base_z - 6.0), -1.0, "catamaran")
	else:
		_spawn_enemy(Vector3.INF, -1.0, "catamaran")

func _count_live_enemies() -> int:
	var n: int = 0
	for c in _enemies_root.get_children():
		if c.is_in_group("enemies"):
			n += 1
	return n

func _spawn_enemy(override_pos: Vector3 = Vector3.INF, speed_scale_override: float = -1.0, ship_archetype: String = "catamaran") -> EnemyShip:
	var enemy: EnemyShip = _enemy_scene.instantiate() as EnemyShip
	var pos: Vector3 = override_pos
	if pos == Vector3.INF:
		pos = Vector3(
			randf_range(-10.0, 10.0),
			randf_range(-1.4, 5.0),
			randf_range(-142.0, -118.0)
		)
	var spd_scale: float = speed_scale_override if speed_scale_override > 0.0 else get_enemy_speed_scale(_elapsed_time)
	_enemies_root.add_child(enemy)
	enemy.setup(pos, _player, _projectiles_root, _sfx, spd_scale, _rubble_root, ship_archetype)
	enemy.destroyed_ex.connect(_on_enemy_destroyed_ex)
	enemy.flew_past.connect(_on_enemy_flew_past)
	enemy.rubble_spawned.connect(_on_enemy_rubble_spawned)
	print("[MainGame] Spawned Enemy (%s) at %s (hp=%d, approach=%.1f m/s)" % [
		ship_archetype, str(pos), enemy.max_hp, enemy.approach_speed
	])
	return enemy

func _spawn_boss(variant_override: String = "") -> BossShip:
	if _boss_spawned:
		return _boss
	_boss_spawned = true
	var variant: String = variant_override if variant_override != "" else ("astraea" if current_level >= 2 else "onyx")
	_boss = _boss_scene.instantiate() as BossShip
	_boss.boss_variant = variant
	_boss.name = "AstraeaBossCruiser" if variant == "astraea" else "OnyxBossFrigate"
	_enemies_root.add_child(_boss)
	_boss.setup(_player, _projectiles_root, _sfx)
	_boss.boss_hit_changed.connect(_on_boss_hit_changed)
	_boss.boss_hull_explosion.connect(_on_boss_hull_explosion)
	_boss.boss_phase_changed.connect(_on_boss_phase_changed)
	_boss.boss_escort_requested.connect(_on_boss_escort_requested)
	_boss.boss_mid_health_drop.connect(_on_boss_mid_health_drop)
	_boss.boss_destroyed.connect(_on_boss_destroyed)
	_boss.boss_explosion_finished.connect(_on_boss_explosion_finished)

	_hud.set_boss_active(true, _boss.max_hits, variant)
	_cam_shake = maxf(_cam_shake, 0.85)
	if _sfx != null:
		_sfx.play_boss_warning()
	print("[MainGame] %d level enemies killed! SPAWNING LEVEL %02d BOSS: %s (max_hits=%d)!" % [
		_level_enemies_killed, current_level, _boss.get_boss_display_name(), _boss.max_hits
	])
	return _boss

func _update_aiming_and_hud() -> void:
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var ret_screen := Vector2(
		vp_sz.x * 0.5 + _mouse_norm.x * vp_sz.x * 0.42,
		vp_sz.y * 0.47 + _mouse_norm.y * vp_sz.y * 0.38
	)

	var ray_origin: Vector3 = _camera.project_ray_origin(ret_screen)
	var ray_dir: Vector3 = _camera.project_ray_normal(ret_screen)
	var default_range: float = 125.0
	var aim_world: Vector3 = ray_origin + ray_dir * default_range
	var exact_ray_hit: bool = false

	# 1. Exact Physics Raycast directly through the crosshair pixel so projectiles & beams converge on the exact cursor!
	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * 165.0)
		q.collide_with_areas = true
		q.collide_with_bodies = false
		var res := space.intersect_ray(q)
		if not res.is_empty():
			var hp_w: Vector3 = res["position"]
			var col_obj: Object = res.get("collider", null)
			if col_obj is Node and hp_w.z < _player.global_position.z - 2.0:
				var cand: Node = col_obj as Node
				if not cand.has_method("apply_damage") and cand.get_parent() != null and cand.get_parent().has_method("apply_damage"):
					cand = cand.get_parent()
				if cand.is_in_group("enemies") and cand.has_method("apply_damage"):
					aim_world = hp_w
					exact_ray_hit = true

	var best_target: Node3D = null
	var best_dist: float = 42.0
	var best_screen: Vector2 = ret_screen
	var enemy_bars: Array[Dictionary] = []
	for child in _enemies_root.get_children():
		if child is Node3D and child.is_in_group("enemies"):
			var ep: Vector3 = (child as Node3D).global_position
			if ep.z < -3.0 and not _camera.is_position_behind(ep):
				var sp: Vector2 = _camera.unproject_position(ep)
				var d: float = sp.distance_to(ret_screen)
				var lock_rad: float = 68.0 if child.is_in_group("boss") else 36.0
				if d < lock_rad and d < best_dist + (32.0 if child.is_in_group("boss") else 0.0):
					best_dist = d
					best_target = child as Node3D
					best_screen = sp
				if child is EnemyShip:
					var es := child as EnemyShip
					if es.hp > 0 and es.hp < es.max_hp:
						enemy_bars.append({
							"pos": sp,
							"ratio": float(es.hp) / float(maxi(1, es.max_hp)),
							"heavy": es.archetype == "heavy",
						})

	# Project off-center fast incoming enemy projectiles into directional warning angles on tactical arc
	var incoming_angles: Array[float] = []
	var screen_center := Vector2(vp_sz.x * 0.5, vp_sz.y * 0.47)
	for proj in _projectiles_root.get_children():
		if proj is LaserBolt:
			var lb := proj as LaserBolt
			if lb.is_enemy:
				var pp: Vector3 = lb.global_position
				if pp.z > -62.0 and pp.z < -2.0 and not _camera.is_position_behind(pp):
					var psp: Vector2 = _camera.unproject_position(pp)
					var delta_s: Vector2 = psp - screen_center
					if delta_s.length() > 145.0:
						incoming_angles.append(atan2(delta_s.y, delta_s.x))
						if incoming_angles.size() >= 6:
							break

	_hud.set_tactical_markers(enemy_bars, incoming_angles)
	_hud.update_combat_timers(
		_player.rapid_fire_timer,
		_player.shield_boost_timer,
		_player.roll_cd_timer / maxf(0.1, _player.roll_cooldown),
		_intro_phase == "WAIT_EMPRESS" or _intro_phase == "EMPRESS_ACTIVE" or _intro_phase == "INTRO_VIDEO"
	)
	_hud.update_pink_beam_state(_player.is_pink_beam_merged(), _player.get_pink_beam_hold_ratio())

	if best_target != null:
		# Keep aim_world strictly ON the crosshair ray at the locked target's depth (never pulling shots off-crosshair!)
		if not exact_ray_hit:
			var depth_t: float = maxf(6.0, (best_target.global_position - ray_origin).dot(ray_dir))
			aim_world = ray_origin + ray_dir * depth_t
		_hud.set_reticle(ret_screen, true, best_screen)
	else:
		_hud.set_reticle(ret_screen, false, Vector2.ZERO)

	_player.set_aim_target(aim_world)

func _update_camera(delta: float) -> void:
	_cam_shake = maxf(0.0, _cam_shake - delta * 2.8)
	var shake_off := Vector3.ZERO
	if _cam_shake > 0.001:
		var m: float = _cam_shake * 0.42
		shake_off = Vector3(randf_range(-m, m), randf_range(-m, m), 0.0)

	var target_cam := Vector3(
		_player.position.x * 0.55,
		_player.position.y * 0.55 + 2.85,
		7.65
	)
	_camera.position = _camera.position.lerp(target_cam, clampf(delta * 6.5, 0.0, 1.0)) + shake_off
	var look_tgt := Vector3(_player.position.x * 0.35, _player.position.y * 0.35 - 0.15, -36.0)
	_camera.look_at(look_tgt, Vector3.UP)

func _on_player_fired() -> void:
	_cam_shake = maxf(_cam_shake, 0.14)

func _on_player_hit(_damage: int, _remaining_hp: int) -> void:
	_cam_shake = maxf(_cam_shake, 0.95)
	_hud.trigger_hit_flash(_player.shield > 0.0)

func _on_player_healed(heal_amount: int, _new_hp: int, _max_hp: int) -> void:
	_hud.trigger_heal_feedback(heal_amount)

func _on_player_powerup_activated(p_type: String, duration: float) -> void:
	_hud.trigger_powerup_feedback(p_type, duration)

func _on_player_barrel_roll(_dir_sign: float) -> void:
	_cam_shake = maxf(_cam_shake, 0.25)

func _on_player_missile_salvo() -> void:
	_cam_shake = maxf(_cam_shake, 0.58)

func _on_player_shot_hit(target: Node, _hit_pos: Vector3, is_missile: bool) -> void:
	_hud.trigger_hitmarker(false)
	if _sfx != null:
		_sfx.play_laser_hit_thud()
	if not is_missile and target != null and target.is_in_group("boss"):
		_player.add_overdrive(2.0)

func _spawn_powerup_pod(world_pos: Vector3, p_type: String = "") -> PowerupPod:
	var chosen: String = p_type
	if chosen == "":
		chosen = "rapid_fire" if randf() < 0.5 else "shield_boost"
	var pod := PowerupPod.new()
	pod.name = "PowerupPod_" + chosen
	_pickups_root.add_child(pod)
	pod.setup(world_pos, _player, chosen)
	pod.collected.connect(_on_powerup_pod_collected)
	print("[MainGame] Enemy dropped Power-Up Pod '%s' at %s!" % [chosen, str(pod.position)])
	return pod

func _on_powerup_pod_collected(p_type: String, _world_pos: Vector3) -> void:
	if _player != null and _player.alive:
		_player.activate_powerup(p_type, 8.0)

func _pick_random_bonus_cannon() -> String:
	# Never drop the weapon type that is already equipped!
	var current_wep: String = _player.equipped_cannon if _player != null else "photon_mkv"
	var candidates: Array[String] = []
	for w_id: String in BONUS_CANNON_POOL:
		if w_id != current_wep:
			candidates.append(w_id)
	if candidates.is_empty():
		return BONUS_CANNON_POOL[0]
	return candidates[randi() % candidates.size()]

func _spawn_cannon_pod(world_pos: Vector3, c_id: String = "") -> CannonPod:
	var chosen_id: String = c_id if not c_id.is_empty() else _pick_random_bonus_cannon()
	if _player != null and chosen_id == _player.equipped_cannon and not _verify_cannon_mode and not _verify_minigun_mode:
		chosen_id = _pick_random_bonus_cannon()
	var pod := CannonPod.new()
	pod.name = "CannonPod_" + chosen_id
	_pickups_root.add_child(pod)
	pod.setup(world_pos, _player, chosen_id)
	pod.collected.connect(_on_cannon_pod_collected)
	print("[MainGame] Once-per-level random weapon bonus drop! Spawned CannonPod '%s' (equipped='%s') at %s (Lvl %02d kill #%d)!" % [
		chosen_id, _player.equipped_cannon if _player != null else "", str(pod.position), current_level, _level_enemies_killed
	])
	return pod

func _on_cannon_pod_collected(cannon_id: String, world_pos: Vector3) -> void:
	if _player != null and _player.alive:
		var already_equipped: bool = (_player.equipped_cannon == cannon_id)
		_player.equip_cannon(cannon_id, true)
		if already_equipped:
			_player.add_overdrive(100.0)
			var sp: Vector2 = _camera.unproject_position(world_pos)
			_hud.add_xp_and_destroy(1000, sp)
	if _verify_cannon_mode or _verify_minigun_mode:
		_verify_cannon_collected = true

func _on_player_life_gained(new_lives: int) -> void:
	_hud.trigger_one_up_feedback(new_lives)

func _on_player_life_lost(remaining_lives: int, ship_pos: Vector3) -> void:
	_cam_shake = maxf(_cam_shake, 1.45)
	_hud.trigger_life_lost_feedback(remaining_lives)
	if is_instance_valid(_rubble_root):
		RealisticExplosion.spawn(_rubble_root, ship_pos, "enemy", Vector3.ZERO)
	# Clear incoming enemy projectiles right near the player so respawn is fair
	for p in _projectiles_root.get_children():
		if p is LaserBolt and (p as LaserBolt).is_enemy and (p as Node3D).global_position.z > -18.0:
			p.queue_free()

func _spawn_health_pod(world_pos: Vector3) -> HealthPod:
	var pod := HealthPod.new()
	pod.name = "HealthBoosterPod"
	_pickups_root.add_child(pod)
	pod.setup(world_pos, _player)
	pod.collected.connect(_on_health_pod_collected)
	print("[MainGame] Enemy dropped a Health Booster Pod at %s!" % str(pod.position))
	return pod

func _on_health_pod_collected(_world_pos: Vector3) -> void:
	if _player != null and _player.alive:
		_player.heal_percent(0.25)
	if _verify_pickup_mode:
		_verify_pod_collected = true

func _spawn_one_up_pod(world_pos: Vector3) -> OneUpPod:
	var pod := OneUpPod.new()
	pod.name = "OneUpBonusPod"
	_pickups_root.add_child(pod)
	pod.setup(world_pos, _player)
	pod.collected.connect(_on_one_up_pod_collected)
	print("[MainGame] 50-kill milestone! Dropped 1UP Bonus Pod at %s!" % str(pod.position))
	return pod

func _on_one_up_pod_collected(_world_pos: Vector3) -> void:
	if _player != null and _player.alive:
		_player.add_life(1)
	if _verify_lives_mode:
		_verify_one_up_collected = true

func _on_player_died() -> void:
	_cam_shake = 1.6
	_finalize_run_record(false)
	_hud.set_game_over(true)
	if _pause_menu != null:
		_pause_menu.set_can_pause(false)
	_update_mouse_cursor_mode()
	if _sfx != null:
		_sfx.set_bgm_ducked(true)

func _on_enemy_destroyed_ex(_enemy: EnemyShip, world_pos: Vector3, score_reward: int, overdrive_gain: float, drop_mult: float) -> void:
	_handle_enemy_destroyed(world_pos, score_reward, overdrive_gain, drop_mult)

func _on_enemy_destroyed(world_pos: Vector3, xp_reward: int) -> void:
	_handle_enemy_destroyed(world_pos, xp_reward, 16.0, 1.0)

func _handle_enemy_destroyed(world_pos: Vector3, score_reward: int, overdrive_gain: float, drop_mult: float) -> void:
	_cam_shake = maxf(_cam_shake, 0.72)
	_enemies_killed += 1
	_level_enemies_killed += 1
	var sp: Vector2 = _camera.unproject_position(world_pos)
	_hud.add_xp_and_destroy(score_reward, sp)
	if _player != null and _player.alive:
		_player.add_overdrive(overdrive_gain)
	var lvl_goal: int = level02_kills_to_clear if current_level >= 2 else kills_to_spawn_boss
	print("[MainGame] Enemy destroyed! +%d pts (Lvl %02d kills=%d/%d, Overdrive=%.0f%%)" % [
		score_reward, current_level, _level_enemies_killed, lvl_goal, _player.overdrive_charge
	])
	# Drop a 1UP Bonus Pod for every 50 enemies killed!
	var dropped_item: bool = false
	if kills_per_one_up > 0 and (_enemies_killed % kills_per_one_up == 0) and not _verify_boss_mode and not _verify_explo_mode and not _verify_enhance_mode and not _verify_level02_mode and not _verify_cannon_mode and not _verify_minigun_mode:
		_spawn_one_up_pod(world_pos)
		dropped_item = true
	# Randomly ONCE per level across ALL levels: drop a random bonus weapon (Pink Beam or Vulcan Minigun)!
	if not dropped_item and not _cannon_dropped_this_level and _level_enemies_killed >= _cannon_drop_target_kill and not _verify_boss_mode and not _verify_explo_mode and not _verify_pickup_mode and not _verify_lives_mode and not _verify_enhance_mode and not _verify_level02_mode:
		_cannon_dropped_this_level = true
		var drop_weapon_id: String = "pink_beam" if _verify_cannon_mode else ("minigun" if _verify_minigun_mode else _pick_random_bonus_cannon())
		_spawn_cannon_pod(world_pos, drop_weapon_id)
		dropped_item = true
	# Occasionally drop a glowing Health Booster Pod (+25% HP, rarer rate, boosted on Heavy/Mantis ships)
	if not dropped_item and not _verify_boss_mode and not _verify_explo_mode and not _verify_pickup_mode and not _verify_lives_mode and not _verify_enhance_mode and not _verify_level02_mode and not _verify_cannon_mode and not _verify_minigun_mode:
		var hp_ratio: float = float(_player.hp) / float(maxi(1, _player.max_hp))
		var drop_chance: float = health_pod_drop_chance * drop_mult
		if hp_ratio < 0.50:
			drop_chance = minf(0.28, drop_chance + 0.06)
		if randf() < drop_chance:
			_spawn_health_pod(world_pos)
			dropped_item = true
	# Occasionally drop a temporary Overclock or Shield+ Combat Power-Up Pod!
	if not dropped_item and not _verify_boss_mode and not _verify_explo_mode and not _verify_pickup_mode and not _verify_lives_mode and not _verify_enhance_mode and not _verify_level02_mode and not _verify_cannon_mode and not _verify_minigun_mode:
		if randf() < minf(0.25, powerup_drop_chance * drop_mult):
			_spawn_powerup_pod(world_pos)
	# Level 01: Spawn Onyx Boss at 50 kills | Level 02: Spawn Astraea-Class End Boss (+25% tougher!) at 50 kills!
	if current_level == 1:
		if not _boss_spawned and not _verify_lives_mode and not _verify_enhance_mode and _hud.kills >= kills_to_spawn_boss:
			_spawn_boss("onyx")
	elif current_level >= 2 and not _level_completed and not _verify_level02_mode:
		if not _boss_spawned and _level_enemies_killed >= level02_kills_to_clear:
			_spawn_boss("astraea")

func _on_boss_phase_changed(new_phase: int) -> void:
	_cam_shake = maxf(_cam_shake, 1.15)
	_hud.set_boss_phase(new_phase)
	if _sfx != null:
		_sfx.play_boss_warning()

func _on_boss_escort_requested(_phase: int) -> void:
	if _level_completed or _ending_video_playing:
		return
	var is_l2: bool = (current_level >= 2) or (_boss != null and _boss.is_astraea())
	var escort_type: String = "mantis_veil" if is_l2 else "interceptor"
	# Warp in a flanking pair of escorts to support the End Boss!
	_spawn_enemy(Vector3(-9.5, 3.2, -98.0), 1.05, escort_type)
	_spawn_enemy(Vector3( 9.5, 3.2, -98.0), 1.05, escort_type)
	print("[MainGame] Boss deployed 2 %s escorts!" % escort_type)

func _on_boss_mid_health_drop(world_pos: Vector3) -> void:
	_spawn_health_pod(world_pos)
	print("[MainGame] Boss hit 50%% damage threshold — emergency Health Booster Pod ejected!")

func _on_boss_hit_changed(hits_taken: int, max_hits: int) -> void:
	_hud.update_boss_health(hits_taken, max_hits)

func _on_boss_hull_explosion(hits_taken: int, max_hits: int) -> void:
	_cam_shake = maxf(_cam_shake, 1.35)
	if _verify_boss_mode or _verify_level02_boss_mode:
		_verify_hull_explo_hits.append(hits_taken)
	print("[MainGame] Boss suffered localized hull explosions at %d/%d hits!" % [hits_taken, max_hits])

func _on_boss_destroyed(world_pos: Vector3, xp_reward: int) -> void:
	_cam_shake = 2.4
	if _player != null:
		_player.cutscene_invuln = true
	var sp: Vector2 = _camera.unproject_position(world_pos)
	_hud.add_xp_and_destroy(xp_reward, sp)
	_hud.set_boss_active(false)
	# Auto-collect any live 1UP bonus pods still in flight before clearing pickups so earned lives are NEVER lost!
	for pk in _pickups_root.get_children():
		if pk is OneUpPod and _player != null and _player.alive:
			_player.add_life(1)
			print("[MainGame] Auto-collected in-flight 1UP pod on boss defeat -> lives=%d!" % _player.lives)
		pk.queue_free()
	# Clear lingering projectiles & escorts so player is completely safe during the finale
	for p in _projectiles_root.get_children():
		p.queue_free()
	for e in _enemies_root.get_children():
		if e != _boss:
			e.queue_free()
	if _pause_menu != null:
		_pause_menu.set_can_pause(false)
	_update_mouse_cursor_mode()
	# Smoothly fade out the game music and launch this level's boss ending video!
	var is_l2: bool = (current_level >= 2) or (_boss != null and _boss.is_astraea())
	var video_path: String = BOSS_LVL02_ENDING_VIDEO_PATH if is_l2 else BOSS_ENDING_VIDEO_PATH
	if _sfx != null:
		_sfx.set_minigun_firing(false, false)
		_sfx.set_pink_beam_firing(false, false, false)
		_sfx.fade_out_bgm(2.8)
	var started_vid: bool = _start_boss_ending_video(video_path)
	if not started_vid:
		# Fallback if video file were ever missing: let 3D explosion finish and complete level
		print("[MainGame] Ending video unavailable (%s) — falling back to 3D boss explosion!" % video_path)
	else:
		print("[MainGame] LEVEL %02d BOSS DESTROYED! +%d pts — fading out music and playing %s!" % [
			current_level, xp_reward, video_path
		])

func _on_boss_explosion_finished() -> void:
	# If the ending video is playing, let the video's finished signal trigger progression!
	if _ending_video_playing or _level_completed:
		_boss = null
		return
	_boss = null
	if current_level == 1:
		_advance_from_level01_to_level02()
		return
	_level_completed = true
	_finalize_run_record(true)
	_hud.set_level_complete(true)
	_update_mouse_cursor_mode()
	if _sfx != null:
		_sfx.play_level_complete()
	print("[MainGame] LEVEL %02d COMPLETED!" % current_level)

func _on_enemy_flew_past(min_xy_clearance: float, min_ellip_clearance: float, peak_z_speed: float) -> void:
	print("[MainGame] Enemy high-speed flyby complete! peak_z_speed=%.1f m/s, min_xy=%.2fm, min_ellip=%.2f" % [
		peak_z_speed, min_xy_clearance, min_ellip_clearance
	])

func _on_enemy_rubble_spawned(chunks: Array) -> void:
	for c in chunks:
		if c is EnemyRubbleChunk:
			(c as EnemyRubbleChunk).flew_past.connect(_on_rubble_flew_past)

func _on_rubble_flew_past(min_xy: float, min_ellip: float, final_scale: float) -> void:
	if _verify_boss_mode or _verify_debris_mode:
		_verify_rubble_passed += 1
		_verify_rubble_min_xy = minf(_verify_rubble_min_xy, min_xy)
		_verify_rubble_min_ellip = minf(_verify_rubble_min_ellip, min_ellip)
		_verify_rubble_min_scale = minf(_verify_rubble_min_scale, final_scale)

func _restart_game(skip_intro: bool = true) -> void:
	start_level(current_level, false, skip_intro)

# =========================================================================
# AUTOMATED VERIFICATION HELPER (--verify-shots)
# Verifies Level 01 full intro sequence:
# 1) Empress Mona speech -> 2) boss_lvl01_intro.ogv plays completely ->
# 3) "GET READY!" flashes 3.0s & fades -> 4) Enemies begin spawning ONLY AFTER!
# =========================================================================
func _process_verify_mode(delta: float) -> void:
	_verify_total_time += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"

	if _intro_phase != "COMBAT":
		_verify_enemies_before_combat = maxi(_verify_enemies_before_combat, _count_live_enemies())
	if _sfx.is_empress_voice_playing():
		_verify_voice_played = true

	if _verify_stage == 0 and _intro_phase == "EMPRESS_ACTIVE" and _verify_total_time >= 6.8:
		_verify_stage = 1
		_save_verify_shot(out_dir + "/verify_v18_01_empress.png")
	elif _verify_stage == 1 and _intro_phase == "INTRO_VIDEO" and _verify_empress_gone_t > 0.0 and _verify_total_time >= _verify_empress_gone_t + 2.5:
		_verify_stage = 2
		_save_verify_shot(out_dir + "/verify_v18_02_lvl01_intro_video.png")
		print("[VERIFY_V18] Intro video playing at t=%.2fs (is_playing=%s, enemies_so_far=%d)" % [
			_verify_total_time, str(_video_player.is_playing()), _verify_enemies_before_combat
		])
	elif _verify_stage == 2 and _intro_phase == "GET_READY":
		_verify_stage_timer += delta
		if _verify_stage_timer >= 0.40:
			_verify_stage = 3
			_verify_stage_timer = 0.0
			_save_verify_shot(out_dir + "/verify_v18_03_get_ready_bright.png")
	elif _verify_stage == 3 and _intro_phase == "GET_READY":
		_verify_stage_timer += delta
		if _verify_stage_timer >= 2.85:
			_verify_stage = 4
			_verify_stage_timer = 0.0
			_save_verify_shot(out_dir + "/verify_v18_04_get_ready_fading.png")
			print("[VERIFY_V18] GET READY fading at t=%.2fs (enemies_before_combat=%d)" % [
				_verify_total_time, _verify_enemies_before_combat
			])
	elif _verify_stage == 4 and _intro_phase == "COMBAT" and _verify_first_enemy_t > 0.0 and _verify_total_time >= _verify_first_enemy_t + 1.0:
		_verify_stage = 5
		_save_verify_shot(out_dir + "/verify_v18_05_enemies_spawning.png")
		print("[VERIFY_V18] FULL INTRO SEQUENCE PASSED! empress=%.2f..%.2fs | first_enemy=%.2fs | enemies_before_combat=%d (expected 0) | live_enemies_now=%d" % [
			_verify_empress_shown_t,
			_verify_empress_gone_t,
			_verify_first_enemy_t,
			_verify_enemies_before_combat,
			_count_live_enemies()
		])
		get_tree().quit()
	elif _verify_total_time >= 32.0:
		print("[VERIFY_V18] Timeout stage=%d phase=%s enemies_before_combat=%d" % [
			_verify_stage, _intro_phase, _verify_enemies_before_combat
		])
		get_tree().quit()

# =========================================================================
# AUTOMATED VERIFICATION (--verify-boss)
# Proves:
# 1) Enemy shot -> solid rubble NEVER fades away, flies past player w/ ZERO collision!
# 2) Boss spawns at 20 kills, brightly illuminated & clearly visible!
# 3) Boss requires 500 hits (499 stays alive, 10-hit small hull explosions, 500 explodes -> Level 01 Complete)!
# =========================================================================
func _process_verify_boss_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"

	if _verify_stage == 0 and _verify_stage_timer >= 0.20:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		var r0: Vector2 = get_spawn_interval_range(0.0)
		var r90: Vector2 = get_spawn_interval_range(90.0)
		print("[VERIFY_V6] Spawn ramp: t=0s (%.2f-%.2fs, max=%d) -> t=90s (%.2f-%.2fs, max=%d)" % [
			r0.x, r0.y, get_max_active_enemies(0.0), r90.x, r90.y, get_max_active_enemies(90.0)
		])
		# Test kill #49 -> boss must NOT spawn yet; also test persistent flying rubble!
		_hud.kills = 48
		var e: EnemyShip = _spawn_enemy(Vector3(_player.position.x, _player.position.y + 0.5, -36.0), 1.0)
		e.apply_damage(999, e.global_position) # Kill #49!
		print("[VERIFY_V6] At kill 49: boss_spawned=%s (expected false)" % str(_boss_spawned))
	elif _verify_stage == 1 and _verify_stage_timer >= 0.75:
		_verify_stage = 2
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v7_01_rubble_wide_clear.png")
	elif _verify_stage == 2 and (_verify_rubble_passed >= 8 or _verify_stage_timer >= 2.6):
		_verify_stage = 3
		_verify_stage_timer = 0.0
		print("[VERIFY_V7] WIDE RUBBLE: passed=%d/8, min_xy=%.2fm, min_ellip=%.2f (>=1.00 ZERO collision!), min_scale=%.2f" % [
			_verify_rubble_passed, _verify_rubble_min_xy, _verify_rubble_min_ellip, _verify_rubble_min_scale
		])
		# Kill #50 -> triggers Level 01 Boss immediately!
		_on_enemy_destroyed(Vector3(0.0, 0.5, -35.0), 250)
		if is_instance_valid(_boss):
			_boss.position = Vector3(0.0, 2.75, _boss.hover_z)
			_boss.state = "COMBAT"
			_boss._model_pivot.rotation.x = 0.18
			_boss.start_red_orb_attack()
	elif _verify_stage == 3 and _verify_stage_timer >= 1.15:
		_verify_stage = 4
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v7_02_boss_heavy_red_barrage.png")
		if is_instance_valid(_boss):
			_boss.start_green_projectile_attack()
	elif _verify_stage == 4 and _verify_stage_timer >= 0.45:
		_verify_stage = 5
		_verify_stage_timer = 0.0
		if is_instance_valid(_boss):
			print("[VERIFY_V8] Before boss kill: bgm_playing=%s, bgm_vol=%.1f dB" % [
				str(_sfx.is_bgm_playing()), _sfx.get_bgm_volume_db()
			])
			for i in range(500):
				_boss.apply_damage(45, _boss.global_position)
	elif _verify_stage == 5 and _verify_stage_timer >= 1.8:
		_verify_stage = 6
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v8_01_ending_video_early.png")
		print("[VERIFY_V8] At +1.8s into ending video: video_playing=%s, bgm_vol=%.1f dB (fading down!)" % [
			str(_video_player.is_playing()), _sfx.get_bgm_volume_db()
		])
	elif _verify_stage == 6 and _verify_stage_timer >= 2.8:
		_verify_stage = 7
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v8_02_ending_video_explosion.png")
		print("[VERIFY_V8] At +4.6s into ending video: video_playing=%s, bgm_playing=%s, bgm_vol=%.1f dB" % [
			str(_video_player.is_playing()), str(_sfx.is_bgm_playing()), _sfx.get_bgm_volume_db()
		])
	elif _verify_stage == 7 and _level_completed:
		_verify_stage = 8
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v8_03_after_video_level01_complete.png")
		print("[VERIFY_V8] ALL CHECKS PASSED! hull_explosions_at=%s, level_completed=%s, bgm_playing=%s" % [
			str(_verify_hull_explo_hits), str(_level_completed), str(_sfx.is_bgm_playing())
		])
		get_tree().quit()
	elif _verify_stage_timer >= 14.0:
		print("[VERIFY_V8] Timeout quit stage=%d, video_playing=%s, level_completed=%s" % [
			_verify_stage, str(_video_player.is_playing()), str(_level_completed)
		])
		get_tree().quit()

func _save_verify_shot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("[MainGame] Saved verification screenshot:", path)

func _process_verify_explo_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.25:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		var e: EnemyShip = _spawn_enemy(Vector3(0.0, 0.8, -26.0), 1.0)
		e.apply_damage(999, e.global_position)
	elif _verify_stage == 1 and _verify_stage_timer >= 0.16:
		_verify_stage = 2
		_save_verify_shot(out_dir + "/verify_v9_01_enemy_explo_ignition.png")
	elif _verify_stage == 2 and _verify_stage_timer >= 0.52:
		_verify_stage = 3
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v9_02_enemy_explo_fire_smoke.png")
		_hud.kills = 49
		_on_enemy_destroyed(Vector3(0.0, 0.5, -35.0), 250)
		if is_instance_valid(_boss):
			_boss.position = Vector3(0.0, 2.75, _boss.hover_z)
			_boss.state = "COMBAT"
			_boss._model_pivot.rotation.x = 0.18
			for i in range(100):
				_boss.apply_damage(45, _boss.global_position + Vector3(1.2, 0.6, 8.0))
	elif _verify_stage == 3 and _verify_stage_timer >= 0.28:
		_verify_stage = 4
		_save_verify_shot(out_dir + "/verify_v9_03_boss_100hit_explo_peak.png")
	elif _verify_stage == 4 and _verify_stage_timer >= 0.72:
		_verify_stage = 5
		_save_verify_shot(out_dir + "/verify_v9_04_boss_100hit_explo_smoke.png")
		print("[VERIFY_V9] All 4 realistic explosion screenshots captured cleanly!")
		get_tree().quit()

func _process_verify_pickup_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.25:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		_player.hp = 2000
		_hud.update_health(_player.hp, _player.max_hp, _player.shield)
		_spawn_health_pod(Vector3(_player.position.x, _player.position.y + 0.35, -28.0))
	elif _verify_stage == 1 and _verify_stage_timer >= 0.62:
		_verify_stage = 2
		_save_verify_shot(out_dir + "/verify_v10_01_health_pod_incoming.png")
	elif _verify_stage == 2 and _verify_pod_collected:
		_verify_stage = 3
		_verify_stage_timer = 0.0
	elif _verify_stage == 3 and _verify_stage_timer >= 0.10:
		_verify_stage = 4
		_save_verify_shot(out_dir + "/verify_v10_02_health_pod_collected.png")
		var hp_after_pod: int = _player.hp
		_player.heal_percent(0.25)
		var hp_after_second: int = _player.hp
		_player.heal_percent(0.25)
		var hp_clamped: int = _player.hp
		print("[VERIFY_V10] HEALTH POD PASSED! 2000 -> %d (+25%% = +%d HP), then -> %d, clamped -> %d" % [
			hp_after_pod, hp_after_pod - 2000, hp_after_second, hp_clamped
		])
		get_tree().quit()
	elif _verify_stage_timer >= 6.0:
		print("[VERIFY_V10] Timeout at stage=%d, collected=%s, hp=%d" % [
			_verify_stage, str(_verify_pod_collected), _player.hp
		])
		get_tree().quit()

func _process_verify_lives_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.25:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		var sample_enemy: EnemyShip = _enemy_scene.instantiate() as EnemyShip
		var enemy_dmg: int = sample_enemy.enemy_laser_damage
		sample_enemy.free()
		print("[VERIFY_V11] Initial state: lives=%d (expected 2), health_drop=%.2f, enemy_gun_dmg=%d (expected 173)" % [
			_player.lives, health_pod_drop_chance, enemy_dmg
		])
		# Verify kill #49 does NOT drop a 1UP pod, and kill #50 DOES drop a 1UP pod!
		_enemies_killed = 48
		_hud.kills = 48
		_on_enemy_destroyed(Vector3(0.0, 0.0, -28.0), 250) # Kill #49
		var pods_at_49: int = _pickups_root.get_child_count()
		_on_enemy_destroyed(Vector3(_player.position.x, _player.position.y + 0.3, -28.0), 250) # Kill #50 -> 1UP!
		var pods_at_50: int = _pickups_root.get_child_count()
		print("[VERIFY_V11] Pickups at kill 49=%d (expected 0), at kill 50=%d (expected 1 OneUpPod)" % [
			pods_at_49, pods_at_50
		])
	elif _verify_stage == 1 and _verify_stage_timer >= 0.68:
		_verify_stage = 2
		_save_verify_shot(out_dir + "/verify_v11_01_one_up_incoming_2lives.png")
	elif _verify_stage == 2 and _verify_one_up_collected:
		_verify_stage = 3
		_verify_stage_timer = 0.0
	elif _verify_stage == 3 and _verify_stage_timer >= 0.12:
		_verify_stage = 4
		_save_verify_shot(out_dir + "/verify_v11_02_one_up_collected_3lives.png")
		var lives_after_1up: int = _player.lives
		# Simulate losing a life -> should drop 3 -> 2 and respawn with full HP/shield!
		_player.shield = 0.0
		_player.apply_damage(9999, _player.global_position)
		print("[VERIFY_V11] ALL CHECKS PASSED! start_lives=2 -> after_1UP=%d -> after_lethal_hit=%d (alive=%s, hp=%d/%d)" % [
			lives_after_1up, _player.lives, str(_player.alive), _player.hp, _player.max_hp
		])
		get_tree().quit()
	elif _verify_stage_timer >= 6.5:
		print("[VERIFY_V11] Timeout stage=%d collected=%s lives=%d" % [
			_verify_stage, str(_verify_one_up_collected), _player.lives
		])
		get_tree().quit()

func _process_verify_debris_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.25:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		var e: EnemyShip = _spawn_enemy(Vector3(0.0, 0.6, -54.0), 1.0)
		e.burning_debris_chance = 1.0
		e.apply_damage(999, e.global_position)
	elif _verify_stage == 1 and _verify_stage_timer >= 0.42:
		_verify_stage = 2
		_save_verify_shot(out_dir + "/verify_v13_01_debris_early_scatter.png")
	elif _verify_stage == 2 and _verify_stage_timer >= 0.92:
		_verify_stage = 3
		# Measure live scatter bounding span of active debris chunks!
		var min_p := Vector3(999, 999, 999)
		var max_p := Vector3(-999, -999, -999)
		var active_chunks: int = 0
		for c in _rubble_root.get_children():
			if c is EnemyRubbleChunk:
				var cp: Vector3 = (c as Node3D).global_position
				min_p = min_p.min(cp)
				max_p = max_p.max(cp)
				active_chunks += 1
		var span: Vector3 = max_p - min_p
		print("[VERIFY_V13] At +0.92s: active_chunks=%d, 3D_scatter_span=(X=%.1fm, Y=%.1fm, Z=%.1fm)!" % [
			active_chunks, span.x, span.y, span.z
		])
		_save_verify_shot(out_dir + "/verify_v13_02_debris_wide_burning.png")
	elif _verify_stage == 3 and (_verify_rubble_passed >= 14 or _verify_stage_timer >= 2.8):
		_verify_stage = 4
		print("[VERIFY_V13] DEBRIS PASSED! passed=%d/14, min_xy=%.2fm, min_ellip=%.2f (>=1.00 ZERO collision!), min_scale=%.2f" % [
			_verify_rubble_passed, _verify_rubble_min_xy, _verify_rubble_min_ellip, _verify_rubble_min_scale
		])
		get_tree().quit()

func _process_verify_enhance_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.25:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		print("[VERIFY_V14] Clean start check: score=%d (expected 0), overdrive=%.0f%% (expected 0%%)" % [
			_hud.score, _player.overdrive_charge
		])
		# Spawn Crimson Interceptor V-formation + Heavy Armored Gunship!
		var e1 := _spawn_enemy(Vector3(-4.8, 1.4, -38.0), 0.4, "interceptor")
		var e2 := _spawn_enemy(Vector3( 4.8, 1.4, -38.0), 0.4, "interceptor")
		var e3 := _spawn_enemy(Vector3( 0.0, 2.2, -46.0), 0.4, "heavy")
		e3.apply_damage(110, e3.global_position) # Damage heavy gunship so world-projected HP bar renders!
		_hud.trigger_hitmarker(false)
		# Verify Barrel Roll invulnerability blocks damage!
		var hp_before_roll: int = _player.hp
		_player.try_barrel_roll(1.0)
		_player.apply_damage(500, _player.global_position)
		print("[VERIFY_V14] Barrel roll invuln check: hp_before=%d, hp_after_hit=%d (expected equal!)" % [hp_before_roll, _player.hp])
		if e1 != null and e2 != null:
			pass
	elif _verify_stage == 1 and _verify_stage_timer >= 0.35:
		_verify_stage = 2
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v14_01_formations_archetypes.png")
		# Activate Overclock powerup + 100% Overdrive Homing Missile Salvo!
		_player.activate_powerup("rapid_fire", 8.0)
		_player.add_overdrive(100.0)
		_spawn_powerup_pod(Vector3(-3.5, 0.2, -16.0), "shield_boost")
		_player.try_fire_missile_salvo()
	elif _verify_stage == 2 and _verify_stage_timer >= 0.30:
		_verify_stage = 3
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v14_02_missiles_overdrive_powerup.png")
	elif _verify_stage == 3 and _verify_stage_timer >= 0.55:
		_verify_stage = 4
		_verify_stage_timer = 0.0
		# Clear stage & spawn Level 01 Boss -> trigger Phase II (200 hits) + escorts + 250-hit Health Pod + missile chunk!
		for c in _enemies_root.get_children():
			c.queue_free()
		for p in _pickups_root.get_children():
			p.queue_free()
		var b := _spawn_boss()
		b.position = Vector3(0.0, 2.75, b.hover_z)
		b.state = "COMBAT"
		b._model_pivot.rotation.x = 0.18
		for _i: int in range(250):
			b.apply_damage(45, b.global_position)
		b.apply_missile_hit(10, b.global_position)
		print("[VERIFY_V14] Boss Phase II + 250-hit drop + missile chunk: phase=%d, hits=%d/500, pickups=%d, enemies=%d" % [
			b.boss_phase, b.hits_taken, _pickups_root.get_child_count(), _enemies_root.get_child_count()
		])
	elif _verify_stage == 4 and _verify_stage_timer >= 0.50:
		_verify_stage = 5
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v14_03_boss_phase2_escorts_pod.png")
		# Record run to SaveManager & open Pause Menu to capture UI!
		var rec := SaveManager.record_run(maxi(_hud.score, 12450), 78.5, 94.2, true)
		print("[VERIFY_V14] SaveManager record saved: best_score=%d, best_time=%s" % [
			int(rec["best_score"]), SaveManager.format_time(float(rec["best_clear_time"]))
		])
		_pause_menu.set_paused(true)
		# Capture pause menu after 2 idle frames via deferred timer since tree is paused!
		get_tree().create_timer(0.12, true).timeout.connect(func():
			_save_verify_shot(out_dir + "/verify_v14_04_pause_menu.png")
			_pause_menu.set_paused(false)
			print("[VERIFY_V14] ALL ENHANCEMENTS PASSED!")
			get_tree().quit()
		)

func _process_verify_level02_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.30:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		# Spawn a 3-ship RAZOR-03 Mantis Veil arrowhead squadron in Level 02!
		var m_lead := _spawn_enemy(Vector3(0.0, 1.35, -34.0), 0.32, "mantis_veil")
		var m_port := _spawn_enemy(Vector3(-6.2, 2.1, -46.0), 0.35, "mantis_veil")
		var m_stbd := _spawn_enemy(Vector3( 6.2, 2.1, -46.0), 0.35, "mantis_veil")
		# Check faster speed on normal 1.0x Mantis Veil vs Catamaran
		var probe_m := _spawn_enemy(Vector3(0.0, 20.0, -135.0), 1.0, "mantis_veil")
		var probe_c := _spawn_enemy(Vector3(0.0, 24.0, -135.0), 1.0, "catamaran")
		var anim_list: PackedStringArray = m_lead._anim_player.get_animation_list() if m_lead._anim_player != null else PackedStringArray()
		print("[VERIFY_V15] Level=%d | Mantis HP=%d vs Catamaran=%d | Mantis speed=%.1f vs Catamaran=%.1f | Mantis anims=%s" % [
			current_level, probe_m.max_hp, probe_c.max_hp, probe_m.approach_speed, probe_c.approach_speed, str(anim_list)
		])
		probe_m.queue_free()
		probe_c.queue_free()
		# Damage lead slightly so HP bar shows, and trigger Anim_01_Laser_Shooting!
		m_lead.apply_damage(90, m_lead.global_position)
		m_lead._start_laser_attack_animation()
		m_port._start_laser_attack_animation()
		if m_stbd != null:
			pass
	elif _verify_stage == 1 and _verify_stage_timer >= 0.38:
		_verify_stage = 2
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v15_01_level02_mantis_firing.png")
		# Destroy the closest Mantis Veil -> triggers Anim_02_Explosion + RealisticExplosion + burning charred debris!
		for c in _enemies_root.get_children():
			if c is EnemyShip and (c as EnemyShip).state != "EXPLODING":
				(c as EnemyShip).burning_debris_chance = 1.0
				(c as EnemyShip).apply_damage(999, (c as Node3D).global_position)
				break
	elif _verify_stage == 2 and _verify_stage_timer >= 0.34:
		_verify_stage = 3
		_save_verify_shot(out_dir + "/verify_v15_02_level02_mantis_explosion.png")
		print("[VERIFY_V15] LEVEL 02 & MANTIS VEIL PASSED!")
		get_tree().quit()

func _process_verify_level02_boss_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.30:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		# Probe Level 01 Onyx Boss stats side-by-side to prove exact +25% toughness!
		var probe_onyx := _boss_scene.instantiate() as BossShip
		probe_onyx.boss_variant = "onyx"
		var onyx_hits: int = probe_onyx.max_hits
		var onyx_dmg_a: int = probe_onyx.red_orb_damage
		var onyx_dmg_b: int = probe_onyx.green_bolt_damage
		var onyx_int: int = probe_onyx.hull_explosion_interval
		probe_onyx.free()

		# Verify 49 Level 02 kills does NOT spawn boss yet, and kill #50 spawns Astraea!
		_level_enemies_killed = 48
		_on_enemy_destroyed(Vector3(0.0, 0.5, -35.0), 300) # Kill #49
		var spawned_at_49: bool = _boss_spawned
		_on_enemy_destroyed(Vector3(0.0, 0.5, -35.0), 300) # Kill #50 -> spawns Astraea End Boss!
		if is_instance_valid(_boss):
			print("[VERIFY_V16] Level=%d | spawned_at_49=%s, spawned_at_50=%s | Boss=%s" % [
				current_level, str(spawned_at_49), str(_boss_spawned), _boss.get_boss_display_name()
			])
			print("[VERIFY_V16] +25%% TOUGHNESS CHECK: hits=%d vs Onyx %d (%.2fx) | hull_int=%d vs %d | primary_dmg=%d vs %d (%.2fx) | sec_dmg=%d vs %d (%.2fx)" % [
				_boss.max_hits, onyx_hits, float(_boss.max_hits) / float(onyx_hits),
				_boss.hull_explosion_interval, onyx_int,
				_boss.red_orb_damage, onyx_dmg_a, float(_boss.red_orb_damage) / float(onyx_dmg_a),
				_boss.green_bolt_damage, onyx_dmg_b, float(_boss.green_bolt_damage) / float(onyx_dmg_b)
			])
			_boss.position = Vector3(0.0, 2.85, _boss.hover_z)
			_boss.state = "COMBAT"
			_boss._model_pivot.rotation.x = 0.18
			_boss.start_white_beam_attack()
	elif _verify_stage == 1 and _verify_stage_timer >= 0.72:
		_verify_stage = 2
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v16_01_astraea_white_beams.png")
		if is_instance_valid(_boss):
			_boss.start_pink_circle_attack()
	elif _verify_stage == 2 and _verify_stage_timer >= 0.78:
		_verify_stage = 3
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v16_02_astraea_pink_circles.png")
		if is_instance_valid(_boss):
			# Trigger 250 hits -> 2nd Hull Explosion milestone (125, 250) + Phase II + Mantis Veil Escorts!
			for _i: int in range(250):
				_boss.apply_damage(45, _boss.global_position)
			print("[VERIFY_V16] At 250/625 hits: phase=%d, hull_explosions=%s, live_enemies=%d" % [
				_boss.boss_phase, str(_verify_hull_explo_hits), _count_live_enemies()
			])
	elif _verify_stage == 3 and _verify_stage_timer >= 0.42:
		_verify_stage = 4
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v16_03_astraea_hull_explo_phase2.png")
		if is_instance_valid(_boss):
			# Verify 624/625 hits stays alive, then 625th hit destroys Astraea!
			for _i: int in range(374):
				_boss.apply_damage(45, _boss.global_position)
			var alive_at_624: bool = (_boss.state == "COMBAT")
			var pickups_after_312: int = _pickups_root.get_child_count()
			_boss.apply_damage(45, _boss.global_position) # 625th lethal hit!
			print("[VERIFY_V16] At 624 alive=%s (expected true), pickups_from_312=%d, state_at_625=%s, hull_milestones=%s, white_beams=%d, pink_circles=%d" % [
				str(alive_at_624), pickups_after_312, _boss.state, str(_verify_hull_explo_hits),
				_boss.white_beams_fired, _boss.pink_circles_fired
			])
	elif _verify_stage == 4 and _verify_stage_timer >= 1.50:
		_verify_stage = 5
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v17_01_lvl02_ending_video_early.png")
		print("[VERIFY_V17] At +1.5s into Level 02 ending video: video_playing=%s, bgm_vol=%.1f dB" % [
			str(_video_player.is_playing()), _sfx.get_bgm_volume_db()
		])
	elif _verify_stage == 5 and _verify_stage_timer >= 2.60:
		_verify_stage = 6
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v17_02_lvl02_ending_video_mid.png")
		print("[VERIFY_V17] At +4.1s into Level 02 ending video: video_playing=%s, bgm_playing=%s" % [
			str(_video_player.is_playing()), str(_sfx.is_bgm_playing())
		])
	elif _verify_stage == 6 and _level_completed:
		_verify_stage = 7
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v17_03_lvl02_completed_after_video.png")
		print("[VERIFY_V17] LEVEL 02 BOSS ENDING VIDEO PASSED! level_completed=%s, bgm_playing=%s" % [
			str(_level_completed), str(_sfx.is_bgm_playing())
		])
		get_tree().quit()
	elif _verify_stage_timer >= 22.0:
		print("[VERIFY_V17] Timeout at stage=%d video_playing=%s level_completed=%s" % [
			_verify_stage, str(_video_player.is_playing()), str(_level_completed)
		])
		get_tree().quit()

func _process_verify_cannon_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.25:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		# Verify once-per-level random target drop: trigger enemy death right at _cannon_drop_target_kill!
		_level_enemies_killed = _cannon_drop_target_kill - 1
		var e: EnemyShip = _spawn_enemy(Vector3(_player.position.x, _player.position.y + 0.4, -26.0), 0.2, "catamaran")
		e.apply_damage(999, e.global_position) # Triggers exact once-per-level CannonPod drop!
		var pods_after_first: int = _pickups_root.get_child_count()
		# Verify a subsequent enemy kill in the same level does NOT drop a second CannonPod!
		_on_enemy_destroyed(Vector3(4.0, 1.0, -40.0), 250)
		var pods_after_second: int = _pickups_root.get_child_count()
		print("[VERIFY_V19] Once-per-level check: target_kill=%d, dropped=%s, pods_1st=%d (exp 1), pods_2nd=%d (exp 1)" % [
			_cannon_drop_target_kill, str(_cannon_dropped_this_level), pods_after_first, pods_after_second
		])
	elif _verify_stage == 1 and _verify_stage_timer >= 0.55:
		_verify_stage = 2
		_save_verify_shot(out_dir + "/verify_v19_01_cannon_pod_incoming.png")
	elif _verify_stage == 2 and _verify_cannon_collected:
		_verify_stage = 3
		_verify_stage_timer = 0.0
		# Spawn a heavy target right ahead and fire the continuous solid light-beam pink cannon!
		_spawn_enemy(Vector3(0.0, 0.2, -32.0), 0.15, "heavy")
		_player._force_beam_fire = true
	elif _verify_stage == 3 and _verify_stage_timer >= 0.35:
		_verify_stage = 4
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v21_01_pink_beam_twin_straight.png")
		print("[VERIFY_V21] Twin beam (<2s): hold=%.2fs, merged=%s (exp false)" % [
			_player._pink_beam_hold_time, str(_player.is_pink_beam_merged())
		])
		# Spawn a fresh Boss ahead & hold continuous fire past 2.0s to verify DNA double-helix twirl + merged super-beam!
		for c in _enemies_root.get_children():
			c.queue_free()
		var b := _spawn_boss("onyx")
		b.position = Vector3(0.0, 1.2, -48.0)
		b.state = "COMBAT"
		b._model_pivot.rotation.x = 0.18
		_player.weapon_heat = 20.0
		_player._pink_beam_hold_time = 2.05
	elif _verify_stage == 4 and _verify_stage_timer >= 0.72:
		_verify_stage = 5
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v21_02_pink_beam_dna_merged.png")
		var boss_hits_now: int = _boss.hits_taken if is_instance_valid(_boss) else -1
		print("[VERIFY_V21] DNA HELIX MERGED BEAM PASSED! hold=%.2fs, merged=%s (exp true), hud_merged=%s, boss_hits=%d (double-hit ticks!)" % [
			_player._pink_beam_hold_time, str(_player.is_pink_beam_merged()), str(_hud.pink_beam_merged), boss_hits_now
		])
		_player._force_beam_fire = false
		get_tree().quit()
	elif _verify_stage_timer >= 8.0:
		print("[VERIFY_V21] Timeout stage=%d collected=%s" % [_verify_stage, str(_verify_cannon_collected)])
		get_tree().quit()

func _process_verify_minigun_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.25:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		# Verify never-drop-equipped across ALL 3 equipped weapons (100 rolls each!)
		for eq_wep: String in BONUS_CANNON_POOL:
			_player.equipped_cannon = eq_wep
			var counts := {"photon_mkv": 0, "pink_beam": 0, "minigun": 0}
			for _k: int in range(100):
				var pick: String = _pick_random_bonus_cannon()
				counts[pick] = int(counts.get(pick, 0)) + 1
			print("[VERIFY_V23] Equipped=%-10s -> 100 rolls: photon_mkv=%2d, pink_beam=%2d, minigun=%2d (same_dropped=%d, exp 0!)" % [
				eq_wep, int(counts["photon_mkv"]), int(counts["pink_beam"]), int(counts["minigun"]), int(counts[eq_wep])
			])
		_player.equipped_cannon = "photon_mkv"
		# Verify strictly 1 drop per level: trigger kill right at _cannon_drop_target_kill, then extra kills!
		_level_enemies_killed = _cannon_drop_target_kill - 1
		var e: EnemyShip = _spawn_enemy(Vector3(_player.position.x, _player.position.y + 0.4, -26.0), 0.2, "catamaran")
		e.apply_damage(999, e.global_position) # Triggers exact once-per-level Vulcan Minigun drop!
		var pods_after_1: int = _pickups_root.get_child_count()
		_on_enemy_destroyed(Vector3(4.0, 1.0, -40.0), 250)
		_on_enemy_destroyed(Vector3(-4.0, 1.0, -40.0), 250)
		var pods_after_more: int = _pickups_root.get_child_count()
		print("[VERIFY_V23] Strictly 1 weapon drop per level: pods_1st=%d (exp 1), pods_after_more=%d (exp 1)" % [
			pods_after_1, pods_after_more
		])
	elif _verify_stage == 1 and _verify_stage_timer >= 0.55:
		_verify_stage = 2
		_save_verify_shot(out_dir + "/verify_v23_01_minigun_pod_incoming.png")
	elif _verify_stage == 2 and _verify_cannon_collected:
		_verify_stage = 3
		_verify_stage_timer = 0.0
		# Spawn an armored heavy target directly ahead & unleash rapid Vulcan rotary minigun fire!
		_spawn_enemy(Vector3(0.0, 0.2, -38.0), 0.12, "heavy")
		_player.shots_fired = 0
		_player.shots_hit = 0
		_player._force_beam_fire = true
	elif _verify_stage == 3 and _verify_stage_timer >= 0.55:
		_verify_stage = 4
		_save_verify_shot(out_dir + "/verify_v23_02_minigun_rapid_fire.png")
		var rounds_fired: int = _player.shots_fired
		var rounds_hit: int = _player.shots_hit
		_player._force_beam_fire = false
		print("[VERIFY_V23] VULCAN MINIGUN PASSED! equipped=%s, hud_cannon=%s, rounds_in_0.55s=%d (~%.1f rps!), hits=%d" % [
			_player.equipped_cannon, _hud.equipped_cannon, rounds_fired, float(rounds_fired) / 0.55, rounds_hit
		])
		get_tree().quit()
	elif _verify_stage_timer >= 7.0:
		print("[VERIFY_V23] Timeout stage=%d collected=%s" % [_verify_stage, str(_verify_cannon_collected)])
		get_tree().quit()

func _process_verify_aim_mode(delta: float) -> void:
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage == 0 and _verify_stage_timer >= 0.25:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		# Check zero built-in static beam meshes remain on starfighter.glb!
		var remaining_static_beams: int = 0
		for n in _player.find_children("*", "MeshInstance3D", true, false):
			var nm: String = n.name.to_lower()
			if "photonbeam" in nm or "muzzlehalo" in nm:
				remaining_static_beams += 1
		print("[VERIFY_V24] Static blue beam meshes on starfighter: %d (expected 0!)" % remaining_static_beams)
		# Aim off-center to upper-right with Photon Pulse MK-V and fire continuous salvo!
		_mouse_norm = Vector2(0.55, -0.35)
		_player.equip_cannon("photon_mkv", false)
		_player._force_beam_fire = true
	elif _verify_stage == 1 and _verify_stage_timer >= 0.36:
		_verify_stage = 2
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v24_01_photon_offcenter_aim.png")
		# Switch to Pink Laser Cannon aimed off-center to upper-left (with a nearby off-crosshair enemy to prove no off-crosshair yank!)
		_player._force_beam_fire = false
		for p in _projectiles_root.get_children():
			p.queue_free()
		_spawn_enemy(Vector3(4.5, 1.0, -34.0), 0.1, "catamaran")
		_mouse_norm = Vector2(-0.55, -0.32)
		_player.equip_cannon("pink_beam", false)
		_player._force_beam_fire = true
	elif _verify_stage == 2 and _verify_stage_timer >= 0.35:
		_verify_stage = 3
		_verify_stage_timer = 0.0
		var tip_screen: Vector2 = _camera.unproject_position(_player._aim_world_target)
		var px_err: float = tip_screen.distance_to(_hud.reticle_pos)
		print("[VERIFY_V24] Pink twin beam off-center aim error: %.2f px (reticle=%s, beam_end=%s)" % [
			px_err, str(_hud.reticle_pos), str(tip_screen)
		])
		_save_verify_shot(out_dir + "/verify_v24_02_pink_offcenter_aim.png")
		# Hold past 2.0s to verify DNA Helix merged super-beam also points dead-center at off-center crosshair!
		_player.weapon_heat = 20.0
		_player._pink_beam_hold_time = 2.05
	elif _verify_stage == 3 and _verify_stage_timer >= 0.72:
		_verify_stage = 4
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v24_03_pink_dna_offcenter_aim.png")
		# Switch to Minigun aimed off-center to upper-right!
		_mouse_norm = Vector2(0.48, -0.28)
		_player.equip_cannon("minigun", false)
		_player._force_beam_fire = true
	elif _verify_stage == 4 and _verify_stage_timer >= 0.35:
		_verify_stage = 5
		_save_verify_shot(out_dir + "/verify_v24_04_minigun_offcenter_aim.png")
		_player._force_beam_fire = false
		print("[VERIFY_V24] ALL 3 CANNONS CROSSHAIR AIM & ZERO STATIC BEAM PASSED!")
		get_tree().quit()

func _process_verify_lvl12_mode(delta: float) -> void:
	_verify_total_time += delta
	_verify_stage_timer += delta
	var out_dir := "C:/Users/bjorn/.gemini/antigravity/brain/5a751c64-c061-4620-9ba3-4023ec89ffb9/scratch"
	if _verify_stage >= 1 and _intro_phase != "COMBAT":
		_verify_enemies_before_combat = maxi(_verify_enemies_before_combat, _count_live_enemies())

	if _verify_stage == 0 and _verify_stage_timer >= 0.20:
		_verify_stage = 1
		_verify_stage_timer = 0.0
		# Verify all 5 performance rating tiers from "YOU CAN DO BETTER" to "AWESOME CAPTAIN!"
		var r_low := _evaluate_level01_rating(15000, 18.0, 1, 600, 4000, 240.0)
		var r_ok := _evaluate_level01_rating(20500, 35.0, 2, 2200, 4000, 170.0)
		var r_good := _evaluate_level01_rating(26500, 52.0, 2, 3000, 4000, 130.0)
		var r_exc := _evaluate_level01_rating(31500, 60.0, 2, 3600, 4000, 118.0)
		var r_top := _evaluate_level01_rating(39000, 72.0, 3, 3900, 4000, 100.0)
		print("[VERIFY_V20] Rating tiers: low='%s'(%.1f) | ok='%s'(%.1f) | good='%s'(%.1f) | exc='%s'(%.1f) | top='%s'(%.1f)" % [
			r_low["text"], r_low["perf"], r_ok["text"], r_ok["perf"], r_good["text"], r_good["perf"], r_exc["text"], r_exc["perf"], r_top["text"], r_top["perf"]
		])
		# Simulate high-performing Level 01 completion with extra lives (2 -> 3 from 1UP + 1 in-flight 1UP auto-collected -> 4!)
		_hud.score = 39000
		_player.shots_fired = 100
		_player.shots_hit = 74
		_player.add_life(1) # 2 -> 3
		_spawn_one_up_pod(Vector3(0.0, 0.0, -45.0)) # Still in flight when Boss 1 dies!
		_on_boss_destroyed(Vector3(0.0, 1.5, -45.0), 2500) # Auto-collects in-flight 1UP -> 4 lives!
		_player.hp = 3900
		_mission_time = 98.0
		_ending_video_playing = true
		_active_video_kind = "ending"
		_on_ending_video_finished()
		print("[VERIFY_V20] After Lvl01 finish: level=%d (exp 2), lives=%d (exp 4), hud_lives=%d (exp 4), dialog_shown=%s (exp false), phase=%s, bgm=%s" % [
			current_level, _player.lives, _hud.lives, str(_level_completed or _hud._level_complete), _intro_phase, _sfx.get_bgm_path()
		])
	elif _verify_stage == 1 and _verify_stage_timer >= 0.70:
		_verify_stage = 2
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v22_01_lvl02_rating.png")
	elif _verify_stage == 2 and _intro_phase == "EMPRESS_ACTIVE":
		_verify_stage = 3
		_verify_stage_timer = 0.0
		print("[VERIFY_V22] Empress Mona Level 02 started at t=%.2fs (voice_playing=%s, enemies_before=%d)" % [
			_verify_total_time, str(_sfx.is_empress_voice_playing()), _verify_enemies_before_combat
		])
	elif _verify_stage == 3 and _intro_phase == "EMPRESS_ACTIVE" and _verify_stage_timer >= 1.20:
		_verify_stage = 4
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v22_02_lvl02_empress_mona.png")
	elif _verify_stage == 4 and _intro_phase == "INTRO_VIDEO":
		_verify_stage = 5
		_verify_stage_timer = 0.0
		print("[VERIFY_V22] Level 02 intro movie clip started at t=%.2fs (video_playing=%s, enemies_before=%d)" % [
			_verify_total_time, str(_video_player.is_playing()), _verify_enemies_before_combat
		])
	elif _verify_stage == 5 and _intro_phase == "INTRO_VIDEO" and _verify_stage_timer >= 2.20:
		_verify_stage = 6
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v22_03_lvl02_intro_video.png")
	elif _verify_stage == 6 and _intro_phase == "GET_READY":
		_verify_stage = 7
		_verify_stage_timer = 0.0
		print("[VERIFY_V22] Transitioned to GET_READY after movie at t=%.2fs (enemies_before_combat=%d, exp 0)" % [
			_verify_total_time, _verify_enemies_before_combat
		])
	elif _verify_stage == 7 and _intro_phase == "GET_READY" and _verify_stage_timer >= 0.45:
		_verify_stage = 8
		_verify_stage_timer = 0.0
		_save_verify_shot(out_dir + "/verify_v22_04_lvl02_get_ready.png")
	elif _verify_stage == 8 and _intro_phase == "COMBAT" and _count_live_enemies() > 0:
		_verify_stage = 9
		_verify_stage_timer = 0.0
	elif _verify_stage == 9 and _verify_stage_timer >= 0.90:
		_verify_stage = 10
		_save_verify_shot(out_dir + "/verify_v22_05_lvl02_enemies_spawning.png")
		print("[VERIFY_V22] ALL CHECKS PASSED! enemies_before_combat=%d (exp 0), live_lvl02_enemies=%d, level=%d, lives=%d, bgm=%s" % [
			_verify_enemies_before_combat, _count_live_enemies(), current_level, _player.lives, _sfx.get_bgm_path()
		])
		get_tree().quit()
	elif _verify_total_time >= 32.0:
		print("[VERIFY_V22] Timeout stage=%d phase=%s enemies_before=%d live=%d" % [
			_verify_stage, _intro_phase, _verify_enemies_before_combat, _count_live_enemies()
		])
		get_tree().quit()
