class_name BossShip
extends Node3D

signal boss_hit_changed(hits_taken: int, max_hits: int)
signal boss_hull_explosion(hits_taken: int, max_hits: int)
signal boss_phase_changed(new_phase: int)
signal boss_escort_requested(phase: int)
signal boss_mid_health_drop(world_pos: Vector3)
signal boss_destroyed(world_pos: Vector3, xp_reward: int)
signal boss_explosion_finished()

@export var boss_variant: String = "onyx" # "onyx" (Level 01) | "astraea" (Level 02, +25% tougher!)
@export var max_hits: int = 500
@export var hull_explosion_interval: int = 100
@export var major_stagger_interval: int = 100
@export var xp_reward: int = 2500
@export var hover_z: float = -40.0
@export var entry_speed: float = 54.0
@export var red_orb_damage: int = 65
@export var red_orb_speed: float = 60.0
@export var green_bolt_damage: int = 35
@export var green_bolt_speed: float = 112.0

const MODEL_SCALE := 0.84
const ASTRAEA_MODEL_SCALE := 0.98

var _model_scale: float = MODEL_SCALE
var hits_taken: int = 0
var boss_phase: int = 1
var hull_explosions_triggered: int = 0
var red_orbs_fired: int = 0
var green_bolts_fired: int = 0
var white_beams_fired: int = 0
var pink_circles_fired: int = 0
var state: String = "ENTERING" # ENTERING | COMBAT | EXPLODING | DONE

var _model_pivot: Node3D
var _model_root: Node3D
var _anim_player: AnimationPlayer
var _hitbox: Area3D
var _hit_light: OmniLight3D
var _explo_light: OmniLight3D
var _weapon_light: OmniLight3D
var _telegraph_node: MeshInstance3D
var _telegraph_mat: ShaderMaterial
var _burst_root: Node3D
var _damage_vents: Array[Dictionary] = []
var _mid_drop_done: bool = false
var _escort_200_done: bool = false
var _escort_350_done: bool = false

var _player_ref: Node3D
var _projectiles_parent: Node3D
var _sfx: SfxManager

var _patrol_time: float = 0.0
var _attack_cooldown: float = 0.45
var _attack_mode: String = "NONE" # NONE | TELEGRAPH_RED | TELEGRAPH_GREEN | RED_ORBS | GREEN_BOLTS | HULL_EXPLO
var _attack_elapsed: float = 0.0
var _next_attack_is_red: bool = true

var _red_salvo_flags: Array[bool] = [false, false, false, false, false]
var _green_salvo_flags: Array[bool] = [false, false, false, false, false, false, false, false, false, false, false, false]

var _hit_flash_timer: float = 0.0
var _impact_spark_cd: float = 0.0
var _impact_jolt: float = 0.0
var _dest_timer: float = 0.0
var _dest_chain_stage: int = 0
var _burst_flash_timer: float = 0.0

func is_astraea() -> bool:
	return boss_variant == "astraea"

func get_boss_display_name() -> String:
	return "ASTRAEA CRUISER" if is_astraea() else "ONYX FRIGATE"

func _apply_variant_stats() -> void:
	if is_astraea():
		# Exact +25% toughness over Level 01 Onyx Boss across HP, hull milestones, weapon damage, speed & cadence!
		_model_scale = ASTRAEA_MODEL_SCALE
		max_hits = 625               # 500 * 1.25
		hull_explosion_interval = 125 # 100 * 1.25 (5 crisp milestones: 125, 250, 375, 500, 625)
		major_stagger_interval = 125
		xp_reward = 3250
		hover_z = -34.0
		entry_speed = 62.0
		red_orb_damage = 81          # White Light Beams: round(65 * 1.25) = 81
		red_orb_speed = 138.0        # Fast sweeping coherent white light beams
		green_bolt_damage = 44       # Pink Laser Beam Circle Projectiles: round(35 * 1.25) = 44
		green_bolt_speed = 76.0      # Whirling neon-pink laser circles (~27% faster than Onyx red orbs)
	else:
		_model_scale = MODEL_SCALE

func _ready() -> void:
	add_to_group("enemies")
	add_to_group("boss")
	_apply_variant_stats()

	_model_pivot = Node3D.new()
	_model_pivot.name = "BossModelPivot"
	add_child(_model_pivot)

	_burst_root = Node3D.new()
	_burst_root.name = "LocalHullExplosions"
	_model_pivot.add_child(_burst_root)

	var glb_path: String = "res://astraea_boss_cruiser.glb" if is_astraea() else "res://onyx_boss_frigate.glb"
	var glb_res: PackedScene = load(glb_path)
	if glb_res != null:
		_model_root = glb_res.instantiate()
		_model_root.name = "AstraeaBossCruiserModel" if is_astraea() else "OnyxBossFrigateModel"
		_model_root.scale = Vector3(_model_scale, _model_scale, _model_scale)
		# Rotate 180 deg Y so Blender +Y bow prongs face +Z (toward the player!)
		_model_root.rotation_degrees.y = 180.0
		_model_pivot.add_child(_model_root)
		if is_astraea():
			VfxMatHelper.upgrade_astraea_vfx(_model_root)
		else:
			VfxMatHelper.upgrade_boss_vfx(_model_root)

		_anim_player = _model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _anim_player != null:
			print("[BossShip] Loaded %s animations: %s" % [glb_path, str(_anim_player.get_animation_list())])
			_reset_to_idle_pose()

		# Hide decorative Blender explosion clouds/shocks & decorative beam/ring meshes so real aimed Godot
		# LaserBolt white beams, spinning pink circles, and volumetric RealisticExplosion blasts read razor-crisp!
		for child in _model_root.find_children("*", "MeshInstance3D", true, false):
			var nm: String = child.name
			if is_astraea():
				if ("VFX_HullExplo_" in nm and not ("_DebrisMesh" in nm)) or ("VFX_MainReactor_" in nm) or ("VFX_PinkCircle_" in nm) or ("VFX_WhiteBeam_" in nm):
					(child as Node3D).visible = false
			else:
				if "VFX_HullExplo_" in nm or "VFX_BossMainExplo" in nm or "VFX_BossShockRing2" in nm:
					(child as Node3D).visible = false
	else:
		push_error("[BossShip] Failed to load %s!" % glb_path)

	# Multi-shape generous hitbox covering both main fuselage/wings and forward twin prongs
	_hitbox = Area3D.new()
	_hitbox.name = "BossHitbox"
	_hitbox.add_to_group("enemies")
	_hitbox.monitoring = false
	_hitbox.monitorable = true

	var col_main := CollisionShape3D.new()
	var box_main := BoxShape3D.new()
	if is_astraea():
		box_main.size = Vector3(12.8, 5.6, 15.8)
		col_main.position = Vector3(0.0, 0.5, -3.5)
	else:
		box_main.size = Vector3(11.4, 5.0, 15.6)
		col_main.position = Vector3(0.0, 0.3, -4.2)
	col_main.shape = box_main
	_hitbox.add_child(col_main)

	var col_prongs := CollisionShape3D.new()
	var box_prongs := BoxShape3D.new()
	box_prongs.size = Vector3(6.6, 3.0, 14.5)
	col_prongs.shape = box_prongs
	col_prongs.position = Vector3(0.0, 0.2, 7.8)
	_hitbox.add_child(col_prongs)
	add_child(_hitbox)

	# =====================================================================
	# DEDICATED CAPITAL-SHIP STAGE LIGHTING
	# Travels cleanly with the boss so hull plating, trim & rings gleam!
	# (Uses 1 boosted key light on WebGL2 for crisp visibility at 60 FPS!)
	# =====================================================================
	var is_web: bool = OS.has_feature("web")
	var front_key := OmniLight3D.new()
	front_key.name = "BossFrontKeyLight"
	front_key.light_color = Color(0.92, 0.98, 1.0) if is_astraea() else Color(0.86, 0.94, 1.0)
	front_key.light_energy = (19.5 if is_astraea() else 18.0) if is_web else (13.5 if is_astraea() else 12.5)
	front_key.omni_range = 34.0 if is_web else 29.0
	front_key.omni_attenuation = 1.0
	front_key.position = Vector3(8.5, 9.5, 13.5)
	add_child(front_key)

	if not is_web:
		var side_fill := OmniLight3D.new()
		side_fill.name = "BossPortFillLight"
		side_fill.light_color = Color(1.0, 0.82, 0.48) if is_astraea() else Color(0.48, 0.76, 1.0)
		side_fill.light_energy = 10.5 if is_astraea() else 9.0
		side_fill.omni_range = 28.0
		side_fill.omni_attenuation = 1.0
		side_fill.position = Vector3(-11.5, 6.5, 10.0)
		add_child(side_fill)

		var under_fill := OmniLight3D.new()
		under_fill.name = "BossVentralFillLight"
		under_fill.light_color = Color(0.42, 0.88, 0.96) if is_astraea() else Color(0.55, 0.74, 1.0)
		under_fill.light_energy = 6.8 if is_astraea() else 6.0
		under_fill.omni_range = 25.0
		under_fill.omni_attenuation = 1.0
		under_fill.position = Vector3(0.0, -7.5, 11.0)
		add_child(under_fill)

		# Dynamic impact, weapon, and detonation flash lights
		_hit_light = OmniLight3D.new()
		_hit_light.light_color = Color(0.32, 0.88, 1.0)
		_hit_light.light_energy = 0.0
		_hit_light.omni_range = 18.0
		_hit_light.visible = false
		add_child(_hit_light)

		_weapon_light = OmniLight3D.new()
		_weapon_light.light_color = Color(1.0, 1.0, 1.0) if is_astraea() else Color(1.0, 0.2, 0.08)
		_weapon_light.light_energy = 0.0
		_weapon_light.omni_range = 26.0
		_weapon_light.position = Vector3(0.0, 0.6, 12.5)
		_weapon_light.visible = false
		_model_pivot.add_child(_weapon_light)

	# Glowing forward muzzle charge telegraph sphere (warns player before each major volley!)
	_telegraph_node = MeshInstance3D.new()
	var tele_sph := SphereMesh.new()
	tele_sph.radius = 1.0
	tele_sph.height = 2.0
	tele_sph.radial_segments = 10 if is_web else 16
	tele_sph.rings = 6 if is_web else 10
	_telegraph_node.mesh = tele_sph
	_telegraph_mat = VfxMatHelper._make_halo_mat(Color(1.0, 0.16, 0.05), 5.2, 2.2, 0.0)
	_telegraph_node.material_override = _telegraph_mat
	_telegraph_node.position = Vector3(0.0, 0.25, (12.2 if is_astraea() else 13.4) * _model_scale)
	_telegraph_node.visible = false
	_telegraph_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model_pivot.add_child(_telegraph_node)

	if not is_web:
		_explo_light = OmniLight3D.new()
		_explo_light.light_color = Color(1.0, 0.52, 0.10)
		_explo_light.light_energy = 0.0
		_explo_light.omni_range = 65.0
		_explo_light.visible = false
		add_child(_explo_light)

func setup(player: Node3D, projectiles_parent: Node3D, sfx: SfxManager) -> void:
	_player_ref = player
	_projectiles_parent = projectiles_parent
	_sfx = sfx
	position = Vector3(0.0, 3.8, -162.0)
	state = "ENTERING"
	hits_taken = 0
	boss_hit_changed.emit(hits_taken, max_hits)

func _find_anim_name(substr: String) -> String:
	if _anim_player == null:
		return ""
	for aname in _anim_player.get_animation_list():
		if substr.to_lower() in String(aname).to_lower():
			return String(aname)
	return ""

func _reset_to_idle_pose() -> void:
	if _anim_player == null:
		return
	var a: String = _find_anim_name("Shoot_White_Beams") if is_astraea() else _find_anim_name("Shoot_Red_Orbs")
	if a != "":
		_anim_player.play(a)
		_anim_player.seek(0.0, true)
		_anim_player.pause()

func _process(delta: float) -> void:
	_process_local_bursts(delta)

	if state == "DONE":
		return
	if state == "EXPLODING":
		_process_ship_explosion(delta)
		return

	# Dramatic warp-in approach down to commanding capital-ship hover range (Z = -40m)
	if state == "ENTERING":
		var dz: float = hover_z - position.z
		var step: float = maxf(20.0, dz * 1.55) * delta
		position.z = minf(hover_z, position.z + step)
		position.y = lerpf(position.y, 2.8, clampf(delta * 2.2, 0.0, 1.0))
		# Slight downward display pitch so the dorsal deck, bridge, and cloaking wings read clearly!
		_model_pivot.rotation.x = lerpf(_model_pivot.rotation.x, 0.18, clampf(delta * 2.5, 0.0, 1.0))
		if absf(position.z - hover_z) < 0.35:
			position.z = hover_z
			state = "COMBAT"
			_attack_cooldown = 0.65 if is_astraea() else 0.85
			print("[BossShip] %s locked into combat range at z=%.1f (max_hits=%d)!" % [
				get_boss_display_name(), position.z, max_hits
			])
	else:
		# Menacing capital-ship patrol weave (25% faster & wider on Level 02 Astraea Boss, escalating across Phases II & III!)
		var variant_spd: float = 1.25 if is_astraea() else 1.0
		var phase_spd: float = (1.0 + float(boss_phase - 1) * 0.24) * variant_spd
		_patrol_time += delta * phase_spd
		var base_weave: float = 6.6 if is_astraea() else 5.6
		var target_x: float = sin(_patrol_time * 0.42) * (base_weave + float(boss_phase - 1) * 0.95)
		var target_y: float = 2.75 + cos(_patrol_time * 0.58) * (1.45 if is_astraea() else 1.25)
		var vx: float = (target_x - position.x) * 1.6
		position.x = lerpf(position.x, target_x, clampf(delta * 1.4, 0.0, 1.0))
		position.y = lerpf(position.y, target_y, clampf(delta * 1.4, 0.0, 1.0))
		position.z = lerpf(position.z, hover_z, clampf(delta * 2.5, 0.0, 1.0))

		var target_roll: float = clampf(-vx * 0.032, -0.22, 0.22)
		_model_pivot.rotation.z = lerpf(_model_pivot.rotation.z, target_roll, clampf(delta * 3.0, 0.0, 1.0))

		if is_instance_valid(_player_ref):
			var to_p: Vector3 = _player_ref.global_position - global_position
			var yaw_to: float = clampf(atan2(to_p.x, maxf(8.0, to_p.z)), -0.24, 0.24)
			# Keep a slight heroic downward showcase pitch so dorsal deck, bridge & wings gleam clearly!
			var base_pitch: float = 0.25 if is_astraea() else 0.16
			var pitch_to: float = clampf(-atan2(to_p.y, maxf(8.0, to_p.z)) * 0.45 + base_pitch, 0.08, 0.34)
			_model_pivot.rotation.y = lerpf(_model_pivot.rotation.y, yaw_to, clampf(delta * 2.5, 0.0, 1.0))
			_model_pivot.rotation.x = lerpf(_model_pivot.rotation.x, pitch_to, clampf(delta * 2.5, 0.0, 1.0))

		_process_attacks_and_hull_explosions(delta)

	# Hit shudder & dynamic flash lights decay
	if _impact_jolt > 0.001:
		_impact_jolt = maxf(0.0, _impact_jolt - delta * 2.8)
		_model_pivot.position = Vector3(
			randf_range(-_impact_jolt, _impact_jolt) * 0.45,
			randf_range(-_impact_jolt, _impact_jolt) * 0.35,
			-_impact_jolt * 0.65
		)
	else:
		_model_pivot.position = Vector3.ZERO

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_light != null:
			_hit_light.visible = true
			_hit_light.light_energy = 18.0 * (_hit_flash_timer / 0.14)
	elif _hit_light != null and _hit_light.visible:
		_hit_light.light_energy = 0.0
		_hit_light.visible = false
	_impact_spark_cd = maxf(0.0, _impact_spark_cd - delta)

	if _weapon_light != null:
		_weapon_light.light_energy = lerpf(_weapon_light.light_energy, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		_weapon_light.visible = _weapon_light.light_energy > 0.05
	if _burst_flash_timer > 0.0:
		_burst_flash_timer = maxf(0.0, _burst_flash_timer - delta)
		if _attack_mode != "HULL_EXPLO" and _explo_light != null:
			_explo_light.visible = true
			_explo_light.light_energy = maxf(_explo_light.light_energy, 18.0 * (_burst_flash_timer / 0.45))
	elif _attack_mode != "HULL_EXPLO" and _explo_light != null:
		_explo_light.light_energy = lerpf(_explo_light.light_energy, 0.0, clampf(delta * 6.0, 0.0, 1.0))
		_explo_light.visible = _explo_light.light_energy > 0.05

func _phase_cooldown() -> float:
	var base_cd: float = 0.40
	if boss_phase >= 3:
		base_cd = 0.22
	elif boss_phase == 2:
		base_cd = 0.30
	return base_cd * (0.80 if is_astraea() else 1.0)

func _start_telegraph(is_primary: bool) -> void:
	_attack_mode = "TELEGRAPH_RED" if is_primary else "TELEGRAPH_GREEN"
	_attack_elapsed = 0.0
	if _sfx != null:
		_sfx.play_boss_charge()
	var tele_col: Color
	if is_astraea():
		tele_col = Color(0.94, 0.98, 1.0) if is_primary else Color(1.0, 0.14, 0.66)
	else:
		tele_col = Color(1.0, 0.16, 0.06) if is_primary else Color(0.14, 1.0, 0.28)
	if _telegraph_node != null and _telegraph_mat != null:
		_telegraph_node.visible = true
		_telegraph_mat.set_shader_parameter("glow_color", Vector3(tele_col.r, tele_col.g, tele_col.b))
		_telegraph_mat.set_shader_parameter("max_alpha", 0.0)
	if _weapon_light != null:
		_weapon_light.light_color = tele_col

func _process_attacks_and_hull_explosions(delta: float) -> void:
	if _attack_mode == "HULL_EXPLO":
		if _telegraph_node != null:
			_telegraph_node.visible = false
		_attack_elapsed += delta
		var pulse: float = 0.55 + 0.45 * absf(sin(_attack_elapsed * 9.5))
		if _explo_light != null:
			_explo_light.visible = true
			_explo_light.light_energy = lerpf(18.0, 2.0, clampf(_attack_elapsed / 2.2, 0.0, 1.0)) * pulse
		if _attack_elapsed >= 2.15:
			_attack_mode = "NONE"
			_attack_cooldown = _phase_cooldown()
			_reset_to_idle_pose()
		return

	if _attack_mode == "TELEGRAPH_RED" or _attack_mode == "TELEGRAPH_GREEN":
		_attack_elapsed += delta
		var t: float = clampf(_attack_elapsed / 0.42, 0.0, 1.0)
		if _telegraph_node != null and _telegraph_mat != null:
			var sc: float = lerpf(0.5, 3.2, pow(t, 0.65)) * (1.0 + 0.14 * sin(_attack_elapsed * 40.0))
			_telegraph_node.scale = Vector3(sc, sc, sc)
			_telegraph_mat.set_shader_parameter("max_alpha", sin(PI * t) * 0.85)
		if _weapon_light != null:
			_weapon_light.visible = true
			_weapon_light.light_energy = lerpf(2.0, 20.0, t)
		if _attack_elapsed >= 0.42:
			if _telegraph_node != null:
				_telegraph_node.visible = false
			if _attack_mode == "TELEGRAPH_RED":
				start_red_orb_attack()
			else:
				start_green_projectile_attack()
		return

	if _attack_mode == "RED_ORBS":
		_attack_elapsed += delta
		# Primary heavy barrage: Onyx fires 5 Red Orb salvos | Astraea fires 5 triple White Light Beam volleys!
		var times: Array[float] = [0.22, 0.58, 0.94, 1.32, 1.72]
		for k in range(5):
			if not _red_salvo_flags[k] and _attack_elapsed >= times[k]:
				_red_salvo_flags[k] = true
				if is_astraea():
					_fire_white_beam_salvo(k)
				else:
					_fire_red_orb_salvo(k)
		if _attack_elapsed >= 2.15:
			_attack_mode = "NONE"
			_attack_cooldown = _phase_cooldown()
			_reset_to_idle_pose()
		return

	if _attack_mode == "GREEN_BOLTS":
		_attack_elapsed += delta
		# Secondary barrage: Onyx fires 12 Green Bolt bursts | Astraea launches 10 spinning Pink Laser Circle rings!
		if is_astraea():
			var p_times: Array[float] = [0.12, 0.31, 0.50, 0.69, 0.88, 1.07, 1.26, 1.45, 1.64, 1.83]
			for k in range(10):
				if not _green_salvo_flags[k] and _attack_elapsed >= p_times[k]:
					_green_salvo_flags[k] = true
					_fire_pink_circle_burst(k)
		else:
			var g_times: Array[float] = [0.10, 0.26, 0.42, 0.58, 0.74, 0.90, 1.06, 1.22, 1.38, 1.54, 1.70, 1.86]
			for k in range(12):
				if not _green_salvo_flags[k] and _attack_elapsed >= g_times[k]:
					_green_salvo_flags[k] = true
					_fire_green_bolt_burst(k)
		if _attack_elapsed >= 2.15:
			_attack_mode = "NONE"
			_attack_cooldown = _phase_cooldown()
			_reset_to_idle_pose()
		return

	_attack_cooldown -= delta
	if _attack_cooldown <= 0.0:
		_start_telegraph(_next_attack_is_red)
		_next_attack_is_red = not _next_attack_is_red

func start_red_orb_attack() -> void:
	if state == "EXPLODING" or state == "DONE":
		return
	_attack_mode = "RED_ORBS"
	_attack_elapsed = 0.0
	_red_salvo_flags = [false, false, false, false, false]
	if _anim_player != null:
		var aname: String = _find_anim_name("Shoot_White_Beams") if is_astraea() else _find_anim_name("Shoot_Red_Orbs")
		if aname != "":
			_anim_player.stop()
			_anim_player.play(aname, -1.0, 1.22 if is_astraea() else 1.18)
			print("[BossShip] Playing animation '%s'!" % aname)

func start_green_projectile_attack() -> void:
	if state == "EXPLODING" or state == "DONE":
		return
	_attack_mode = "GREEN_BOLTS"
	_attack_elapsed = 0.0
	_green_salvo_flags = [false, false, false, false, false, false, false, false, false, false, false, false]
	if _anim_player != null:
		var aname: String = _find_anim_name("Shoot_Pink_Circles") if is_astraea() else _find_anim_name("Shoot_Green_Projectiles")
		if aname != "":
			_anim_player.stop()
			_anim_player.play(aname, -1.0, 1.22 if is_astraea() else 1.18)
			print("[BossShip] Playing animation '%s'!" % aname)

func start_white_beam_attack() -> void:
	start_red_orb_attack()

func start_pink_circle_attack() -> void:
	start_green_projectile_attack()

func _fire_white_beam_salvo(salvo_idx: int) -> void:
	if _projectiles_parent == null or not is_instance_valid(_player_ref):
		return
	if _sfx != null:
		_sfx.play_boss_white_beam()
	if _weapon_light != null:
		_weapon_light.visible = true
		_weapon_light.light_color = Color(0.95, 0.98, 1.0)
		_weapon_light.light_energy = 24.0

	# Twin bow prong cyan optical cannons + central heavy forward scanner canyon!
	var muzzles: Array[Vector3] = [
		Vector3( 1.92 * _model_scale, 0.18 * _model_scale, 11.8 * _model_scale),
		Vector3(-1.92 * _model_scale, 0.18 * _model_scale, 11.8 * _model_scale),
		Vector3( 0.00,                0.26 * _model_scale, 11.9 * _model_scale),
	]
	var fan_x: Array[float] = [-3.6, 3.6, 0.0]
	var wave_x: float = sin(float(salvo_idx) * 1.45) * 2.6
	var wave_y: float = cos(float(salvo_idx) * 1.15) * 1.15

	for i in range(muzzles.size()):
		var muzzle_world: Vector3 = _model_pivot.global_transform * muzzles[i]
		var spread_x: float = fan_x[i] + wave_x + randf_range(-0.45, 0.45)
		var spread_y: float = wave_y + (0.0 if i == 2 else -0.45) + randf_range(-0.35, 0.35)
		var target_pos: Vector3 = _player_ref.global_position + Vector3(spread_x, spread_y, 0.0)
		var dir: Vector3 = (target_pos - muzzle_world).normalized()
		var beam := LaserBolt.new()
		_projectiles_parent.add_child(beam)
		beam.setup(muzzle_world, dir, true, red_orb_damage, red_orb_speed, "boss_white_beam")
		white_beams_fired += 1

func _fire_pink_circle_burst(burst_idx: int) -> void:
	if _projectiles_parent == null or not is_instance_valid(_player_ref):
		return
	if _sfx != null:
		_sfx.play_boss_pink_circle()
	if _weapon_light != null:
		_weapon_light.visible = true
		_weapon_light.light_color = Color(1.0, 0.14, 0.66)
		_weapon_light.light_energy = 18.0

	# Aft wingtip cannons + mid-hull shoulder wing mounts!
	var muzzles: Array[Vector3] = [
		Vector3( 6.82 * _model_scale, -0.65 * _model_scale, -6.70 * _model_scale),
		Vector3(-6.82 * _model_scale, -0.65 * _model_scale, -6.70 * _model_scale),
		Vector3( 5.02 * _model_scale,  0.05 * _model_scale, -0.75 * _model_scale),
		Vector3(-5.02 * _model_scale,  0.05 * _model_scale, -0.75 * _model_scale),
	]
	# Fire pairs in Phase I, escalating to sweeping triple-ring patterns in Phases II & III!
	var active: Array[int]
	if boss_phase >= 2 and (burst_idx % 2 == 0):
		active = [0, 1, 2 if (burst_idx % 4 == 0) else 3]
	elif burst_idx % 2 == 0:
		active = [0, 1]
	else:
		active = [2, 3]

	var sweep_x: float = sin(float(burst_idx) * 0.92) * 3.4
	var sweep_y: float = cos(float(burst_idx) * 0.72) * 1.45
	for j in range(active.size()):
		var m_idx: int = active[j]
		var muzzle_world: Vector3 = _model_pivot.global_transform * muzzles[m_idx]
		var fan: float = (float(j) - (float(active.size() - 1) * 0.5)) * 2.8 + sweep_x + randf_range(-0.65, 0.65)
		var target_pos: Vector3 = _player_ref.global_position + Vector3(fan, sweep_y + randf_range(-0.6, 0.6), 0.0)
		var dir: Vector3 = (target_pos - muzzle_world).normalized()
		var ring := LaserBolt.new()
		_projectiles_parent.add_child(ring)
		ring.setup(muzzle_world, dir, true, green_bolt_damage, green_bolt_speed, "boss_pink_circle")
		pink_circles_fired += 1

func _fire_red_orb_salvo(salvo_idx: int) -> void:
	if _projectiles_parent == null or not is_instance_valid(_player_ref):
		return
	if _sfx != null:
		_sfx.play_boss_red_orb()
	if _weapon_light != null:
		_weapon_light.visible = true
		_weapon_light.light_color = Color(1.0, 0.16, 0.05)
		_weapon_light.light_energy = 18.0

	# Fire from ALL 4 heavy forward red-orb cannons (twin prongs + twin central EW barrels) in a sweeping fan!
	var muzzles: Array[Vector3] = [
		Vector3(-1.68 * MODEL_SCALE, 0.04 * MODEL_SCALE, 16.0 * MODEL_SCALE),
		Vector3( 1.68 * MODEL_SCALE, 0.04 * MODEL_SCALE, 16.0 * MODEL_SCALE),
		Vector3(-0.52 * MODEL_SCALE, 0.14 * MODEL_SCALE, 10.9 * MODEL_SCALE),
		Vector3( 0.52 * MODEL_SCALE, 0.14 * MODEL_SCALE, 10.9 * MODEL_SCALE),
	]
	var fan_offsets_x: Array[float] = [-4.2, 4.2, -1.5, 1.5]
	var wave_shift_x: float = sin(float(salvo_idx) * 1.35) * 2.2
	var wave_shift_y: float = cos(float(salvo_idx) * 1.1) * 1.15

	for i in range(muzzles.size()):
		var local_m: Vector3 = muzzles[i]
		var muzzle_world: Vector3 = _model_pivot.global_transform * local_m
		var spread_x: float = fan_offsets_x[i] + wave_shift_x + randf_range(-0.55, 0.55)
		var spread_y: float = wave_shift_y + (-0.65 if i < 2 else 0.65) + randf_range(-0.45, 0.45)
		var target_pos: Vector3 = _player_ref.global_position + Vector3(spread_x, spread_y, 0.0)
		var dir: Vector3 = (target_pos - muzzle_world).normalized()
		var orb := LaserBolt.new()
		_projectiles_parent.add_child(orb)
		orb.setup(muzzle_world, dir, true, red_orb_damage, red_orb_speed, "boss_red_orb")
		red_orbs_fired += 1

func _fire_green_bolt_burst(burst_idx: int) -> void:
	if _projectiles_parent == null or not is_instance_valid(_player_ref):
		return
	# Play punchy SFX on every burst (alternating slight volume/pitch)
	if _sfx != null and (burst_idx % 2 == 0):
		_sfx.play_boss_green_laser()
	if _weapon_light != null:
		_weapon_light.visible = true
		_weapon_light.light_color = Color(0.18, 1.0, 0.28)
		_weapon_light.light_energy = 14.0

	var turret_muzzles: Array[Vector3] = [
		Vector3( 2.55 * MODEL_SCALE, 0.96 * MODEL_SCALE,  8.1 * MODEL_SCALE),
		Vector3(-2.55 * MODEL_SCALE, 0.96 * MODEL_SCALE,  8.1 * MODEL_SCALE),
		Vector3( 4.15 * MODEL_SCALE, 1.02 * MODEL_SCALE, -2.3 * MODEL_SCALE),
		Vector3(-4.15 * MODEL_SCALE, 1.02 * MODEL_SCALE, -2.3 * MODEL_SCALE),
	]
	# Fire 2-3 turrets simultaneously in criss-cross & sweeping volleys!
	var active_indices: Array[int]
	if burst_idx % 3 == 0:
		active_indices = [0, 1, 2]
	elif burst_idx % 3 == 1:
		active_indices = [1, 2, 3]
	else:
		active_indices = [0, 3]

	var sweep_x: float = sin(float(burst_idx) * 0.78) * 3.8
	var sweep_y: float = cos(float(burst_idx) * 0.62) * 1.4
	for j in range(active_indices.size()):
		var t_idx: int = active_indices[j]
		var local_m: Vector3 = turret_muzzles[t_idx]
		var muzzle_world: Vector3 = _model_pivot.global_transform * local_m
		var side_spread: float = (float(j) - 1.0) * 2.2 + sweep_x + randf_range(-0.8, 0.8)
		var target_pos: Vector3 = _player_ref.global_position + Vector3(side_spread, sweep_y + randf_range(-0.7, 0.7), 0.0)
		var dir: Vector3 = (target_pos - muzzle_world).normalized()
		var bolt := LaserBolt.new()
		_projectiles_parent.add_child(bolt)
		bolt.setup(muzzle_world, dir, true, green_bolt_damage, green_bolt_speed, "boss_green_bolt")
		green_bolts_fired += 1

func apply_damage(_dmg: int, hit_pos: Vector3) -> void:
	if state == "EXPLODING" or state == "DONE":
		return
	if state == "ENTERING" and position.z < -120.0:
		return

	# Exact hit counter: Boss must be hit 500 times before it is killed and explodes!
	hits_taken = mini(max_hits, hits_taken + 1)
	_hit_flash_timer = 0.14
	if _hit_light != null:
		_hit_light.global_position = hit_pos
	_impact_jolt = maxf(_impact_jolt, 0.22)

	# Tactile armor impact sparks on player hits (throttled cleanly for high frame rate)
	if _impact_spark_cd <= 0.0 and hits_taken < max_hits and (hits_taken % hull_explosion_interval != 0):
		_impact_spark_cd = 0.22 if OS.has_feature("web") else 0.11
		var local_hit: Vector3 = _model_pivot.to_local(hit_pos)
		RealisticExplosion.spawn(_burst_root, local_hit, "impact", Vector3.ZERO, true)

	boss_hit_changed.emit(hits_taken, max_hits)

	# Multi-phase escalation, escort deployments, and guaranteed 50%-hit Health Booster Pod!
	var phase2_hits: int = int(round(float(max_hits) * 0.40))   # 200 on Onyx | 250 on Astraea
	var mid_drop_hits: int = int(round(float(max_hits) * 0.50)) # 250 on Onyx | 312 on Astraea
	var escort2_hits: int = int(round(float(max_hits) * 0.70))  # 350 on Onyx | 438 on Astraea
	var phase3_hits: int = int(round(float(max_hits) * 0.80))   # 400 on Onyx | 500 on Astraea

	if hits_taken >= phase2_hits and boss_phase < 2:
		boss_phase = 2
		boss_phase_changed.emit(2)
		_spawn_persistent_damage_vent(Vector3(-2.6 * _model_scale, 1.15 * _model_scale, 4.2 * _model_scale))
		_spawn_persistent_damage_vent(Vector3( 3.2 * _model_scale, 0.85 * _model_scale, -2.5 * _model_scale))
		print("[BossShip] %s ENTERED PHASE II (%d/%d hits) — hull venting fire & deploying escorts!" % [
			get_boss_display_name(), hits_taken, max_hits
		])
	if hits_taken >= phase2_hits and not _escort_200_done:
		_escort_200_done = true
		boss_escort_requested.emit(2)
	if hits_taken >= mid_drop_hits and not _mid_drop_done:
		_mid_drop_done = true
		boss_mid_health_drop.emit(global_position + Vector3(0.0, -1.2, 8.0))
	if hits_taken >= escort2_hits and not _escort_350_done:
		_escort_350_done = true
		boss_escort_requested.emit(2)
	if hits_taken >= phase3_hits and boss_phase < 3:
		boss_phase = 3
		boss_phase_changed.emit(3)
		_spawn_persistent_damage_vent(Vector3( 1.8 * _model_scale, 1.55 * _model_scale, 8.8 * _model_scale))
		_spawn_persistent_damage_vent(Vector3(-3.8 * _model_scale, 0.90 * _model_scale, -5.2 * _model_scale))
		print("[BossShip] %s ENTERED PHASE III — CRITICAL MELTDOWN (%d/%d hits)!" % [
			get_boss_display_name(), hits_taken, max_hits
		])

	if hits_taken >= max_hits:
		_trigger_boss_destruction()
	elif hits_taken % hull_explosion_interval == 0:
		_trigger_hull_explosion(hit_pos)

func apply_missile_hit(hit_count: int, hit_pos: Vector3) -> void:
	for _k: int in range(hit_count):
		if state == "EXPLODING" or state == "DONE":
			break
		apply_damage(45, hit_pos)

func _spawn_persistent_damage_vent(local_pos: Vector3) -> void:
	var fm := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 16
	sph.rings = 10
	fm.mesh = sph
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/vfx_fireball.gdshader")
	mat.set_shader_parameter("progress", 0.42)
	mat.set_shader_parameter("hot_strength", 3.4)
	mat.set_shader_parameter("displace_amount", 0.46)
	mat.set_shader_parameter("noise_scale", 2.8)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 95.0))
	mat.set_shader_parameter("smoke_density", 0.94)
	fm.material_override = mat
	fm.position = local_pos
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_burst_root.add_child(fm)
	_damage_vents.append({
		"node": fm,
		"mat": mat,
		"phase": randf_range(0.0, TAU),
		"base_s": randf_range(1.25, 1.85),
	})

func _spawn_local_hull_burst(local_pos: Vector3) -> void:
	# Multi-layered realistic pyrotechnic boss hull rupture (billowing FBM fire/smoke + sparks + reactor arcs + feathered shockwave!)
	RealisticExplosion.spawn(_burst_root, local_pos, "boss_hull", Vector3.ZERO, true)

func _process_local_bursts(delta: float) -> void:
	for vd: Dictionary in _damage_vents:
		vd["phase"] = float(vd["phase"]) + delta * 5.2
		var ph: float = float(vd["phase"])
		var fm: MeshInstance3D = vd["node"] as MeshInstance3D
		var mat: ShaderMaterial = vd["mat"] as ShaderMaterial
		if is_instance_valid(fm):
			var sc: float = float(vd["base_s"]) * (0.90 + 0.20 * sin(ph * 1.7))
			fm.scale = Vector3(sc, sc * 1.35, sc)
			mat.set_shader_parameter("progress", 0.34 + 0.16 * sin(ph))

func _trigger_hull_explosion(_hit_pos: Vector3) -> void:
	hull_explosions_triggered += 1
	_impact_jolt = maxf(_impact_jolt, 0.95)
	_burst_flash_timer = 0.65
	if _sfx != null:
		_sfx.play_boss_hull_explosion()

	# Spawn realistic multi-point hull ruptures across boss armor zones at each hit milestone!
	var hull_sites: Array[Vector3]
	if is_astraea():
		hull_sites = [
			Vector3( 1.65 * _model_scale,  0.48 * _model_scale, 10.65 * _model_scale),
			Vector3(-2.38 * _model_scale,  0.98 * _model_scale,  4.65 * _model_scale),
			Vector3( 0.98 * _model_scale,  1.92 * _model_scale,  3.10 * _model_scale),
			Vector3( 3.45 * _model_scale,  0.42 * _model_scale,  0.05 * _model_scale),
			Vector3(-0.85 * _model_scale,  2.10 * _model_scale, -3.55 * _model_scale),
			Vector3( 3.85 * _model_scale,  0.10 * _model_scale, -8.85 * _model_scale),
		]
	else:
		hull_sites = [
			Vector3( 1.95 * MODEL_SCALE,  0.65 * MODEL_SCALE, 10.2 * MODEL_SCALE),
			Vector3(-4.10 * MODEL_SCALE,  0.30 * MODEL_SCALE, -1.2 * MODEL_SCALE),
			Vector3( 0.00,                1.65 * MODEL_SCALE,  3.5 * MODEL_SCALE),
			Vector3( 4.65 * MODEL_SCALE,  0.80 * MODEL_SCALE, -6.8 * MODEL_SCALE),
			Vector3(-1.95 * MODEL_SCALE,  0.65 * MODEL_SCALE, 10.2 * MODEL_SCALE),
			Vector3(-1.20 * MODEL_SCALE,  2.45 * MODEL_SCALE, -4.8 * MODEL_SCALE),
		]
	var idx_a: int = (hull_explosions_triggered - 1) % hull_sites.size()
	var idx_b: int = (idx_a + 2) % hull_sites.size()
	var site_a: Vector3 = hull_sites[idx_a]
	var site_b: Vector3 = hull_sites[idx_b]
	_spawn_local_hull_burst(site_a)
	_spawn_local_hull_burst(site_b)
	if _explo_light != null:
		_explo_light.position = site_a

	# Play Blender's Anim_03_Hull_Explosions for authentic boss hull shudder & flying molten armor chunks!
	var is_major_milestone: bool = (hits_taken % major_stagger_interval == 0)
	if (is_major_milestone or _attack_mode == "NONE") and _anim_player != null:
		var aname: String = _find_anim_name("Hull_Explosions")
		if aname != "":
			_attack_mode = "HULL_EXPLO"
			_attack_elapsed = 0.0
			_anim_player.stop()
			_anim_player.play(aname)
			print("[BossShip] %d/%d hits! Playing realistic hull explosions + '%s' (count=%d)!" % [
				hits_taken, max_hits, aname, hull_explosions_triggered
			])
	else:
		print("[BossShip] %d/%d hits! Realistic localized hull explosion #%d!" % [
			hits_taken, max_hits, hull_explosions_triggered
		])

	boss_hull_explosion.emit(hits_taken, max_hits)

func _trigger_boss_destruction() -> void:
	state = "EXPLODING"
	_attack_mode = "NONE"
	_dest_timer = 0.0
	_dest_chain_stage = 0
	if _telegraph_node != null:
		_telegraph_node.visible = false
	remove_from_group("enemies")
	remove_from_group("boss")
	if _hitbox != null:
		_hitbox.remove_from_group("enemies")
		_hitbox.set_deferred("monitorable", false)

	# Massive initial realistic reactor detonation right as the ending video begins!
	var core_pos := Vector3(0.0, 0.2, -4.65 * _model_scale) if is_astraea() else Vector3(0.0, 0.8, 2.0)
	RealisticExplosion.spawn(_burst_root, core_pos, "boss_massive", Vector3.ZERO, true)

	if _anim_player != null:
		var aname: String = _find_anim_name("Ship_Explosion")
		if aname != "":
			_anim_player.stop()
			_anim_player.play(aname)
			print("[BossShip] %d/%d HITS REACHED! Playing '%s' on %s!" % [
				hits_taken, max_hits, aname, get_boss_display_name()
			])

	boss_destroyed.emit(global_position, xp_reward)

func _process_ship_explosion(delta: float) -> void:
	_dest_timer += delta
	# Chain secondary visual pyrotechnic blasts cleanly in background without clashing with ending video audio
	if is_astraea():
		if _dest_chain_stage == 0 and _dest_timer >= 0.55:
			_dest_chain_stage = 1
			RealisticExplosion.spawn(_burst_root, Vector3( 2.2 * _model_scale, 0.6,  8.5 * _model_scale), "boss_hull", Vector3.ZERO, true)
			RealisticExplosion.spawn(_burst_root, Vector3(-2.2 * _model_scale, 0.6,  8.5 * _model_scale), "boss_hull", Vector3.ZERO, true)
		elif _dest_chain_stage == 1 and _dest_timer >= 1.15:
			_dest_chain_stage = 2
			RealisticExplosion.spawn(_burst_root, Vector3(0.0, 0.5, -4.65 * _model_scale), "boss_massive", Vector3.ZERO, true)
		elif _dest_chain_stage == 2 and _dest_timer >= 1.85:
			_dest_chain_stage = 3
			RealisticExplosion.spawn(_burst_root, Vector3(0.0, 0.2, -9.2 * _model_scale), "boss_hull", Vector3.ZERO, true)

	if _explo_light != null:
		_explo_light.position = Vector3.ZERO
		if _dest_timer < 0.85:
			_explo_light.visible = true
			_explo_light.light_energy = 12.0 + sin(_dest_timer * 24.0) * 6.0
		elif _dest_timer < 1.85:
			_explo_light.visible = true
			_explo_light.light_energy = lerpf(38.0, 18.0, (_dest_timer - 0.85) / 1.0)
		elif _dest_timer < 3.85:
			_explo_light.visible = true
			_explo_light.light_energy = lerpf(18.0, 0.0, (_dest_timer - 1.85) / 2.0)
		else:
			_explo_light.light_energy = 0.0
			_explo_light.visible = false

	if _dest_timer >= 4.05:
		state = "DONE"
		boss_explosion_finished.emit()
		queue_free()
