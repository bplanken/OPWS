class_name EnemyShip
extends Node3D

signal destroyed(world_pos: Vector3, xp_reward: int)
signal destroyed_ex(enemy: EnemyShip, world_pos: Vector3, score_reward: int, overdrive_gain: float, drop_mult: float)
signal fired_lasers(enemy_pos: Vector3)
signal flew_past(min_xy_clearance: float, min_ellip_clearance: float, peak_z_speed: float)
signal rubble_spawned(chunks: Array)

@export var max_hp: int = 120
@export var xp_reward: int = 250
@export var approach_speed: float = 28.0
@export var flyby_speed: float = 84.0
@export var enemy_laser_damage: int = 173
@export var enemy_bolt_speed: float = 104.0
@export var safe_clear_x: float = 7.4
@export var safe_clear_y: float = 4.4
@export var despawn_z: float = 24.0
@export var burning_debris_chance: float = 0.45

var hp: int = 120
var archetype: String = "catamaran" # "interceptor" | "catamaran" | "heavy"
var overdrive_reward: float = 16.0
var drop_bonus_mult: float = 1.0
var state: String = "APPROACHING" # APPROACHING | FLYBY | EXPLODING

var _model_pivot: Node3D
var _model_root: Node3D
var _anim_player: AnimationPlayer
var _hitbox: Area3D
var _explo_light: OmniLight3D
var _hit_light: OmniLight3D

var _player_ref: Node3D
var _projectiles_parent: Node3D
var _sfx: SfxManager

var _base_x: float = 0.0
var _base_y: float = 1.5
var _weave_phase: float = 0.0
var _weave_amp_x: float = 2.6
var _weave_amp_y: float = 1.1
var _weave_freq: float = 1.15

var _current_z_speed: float = 28.0
var _peak_z_speed: float = 0.0
var _evade_committed: bool = false
var _evade_side: float = 1.0
var _evade_vert: float = 0.45
var _flyby_sfx_played: bool = false
var _passed_player: bool = false
var _min_pass_xy_dist: float = 999.0
var _min_pass_ellip: float = 999.0

var _shoot_cooldown: float = 0.9
var _shooting_active: bool = false
var _shoot_anim_time: float = 0.0
var _salvo_fired_flags: Array[bool] = [false, false, false]
var _hit_flash_timer: float = 0.0
var _explo_timer: float = 0.0
var _impact_fx_cd: float = 0.0
var _rubble_parent: Node3D
var _rubble_emitted: bool = false
var _explo_anim_paused: bool = false

func _ready() -> void:
	add_to_group("enemies")
	hp = max_hp
	_weave_phase = randf_range(0.0, TAU)
	_weave_amp_x = randf_range(1.6, 3.2)
	_weave_amp_y = randf_range(0.55, 1.35)
	_weave_freq = randf_range(0.95, 1.45)
	_shoot_cooldown = randf_range(0.10, 0.45)

	_model_pivot = Node3D.new()
	_model_pivot.name = "ModelPivot"
	add_child(_model_pivot)

	# Instantiate enemy_catamaran_ship.glb by default (swapped cleanly to razor03_mantis_veil.glb if archetype == "mantis_veil")
	_load_enemy_model("res://enemy_catamaran_ship.glb", 0.78, false)

	# Enemy hitbox Area3D (generous fair arcade hit zone covering both booms & center pod!)
	_hitbox = Area3D.new()
	_hitbox.name = "EnemyHitbox"
	_hitbox.add_to_group("enemies")
	_hitbox.monitoring = false
	_hitbox.monitorable = true
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.6, 2.4, 7.6)
	col.shape = box
	_hitbox.add_child(col)
	add_child(_hitbox)

	# Fiery orange explosion & hit spark lights (skipped on WebGL2 to avoid 30+ forward lights!)
	if not OS.has_feature("web"):
		_explo_light = OmniLight3D.new()
		_explo_light.light_color = Color(1.0, 0.56, 0.12)
		_explo_light.light_energy = 0.0
		_explo_light.omni_range = 32.0
		_explo_light.visible = false
		add_child(_explo_light)

		_hit_light = OmniLight3D.new()
		_hit_light.light_color = Color(0.35, 0.85, 1.0)
		_hit_light.light_energy = 0.0
		_hit_light.omni_range = 10.0
		_hit_light.visible = false
		add_child(_hit_light)

func _load_enemy_model(glb_path: String, model_scale: float, is_mantis: bool) -> void:
	if is_instance_valid(_model_root):
		_model_root.queue_free()
		_model_root = null
		_anim_player = null
	var glb_res: PackedScene = load(glb_path)
	if glb_res == null:
		push_error("[EnemyShip] Failed to load model: %s" % glb_path)
		return
	_model_root = glb_res.instantiate()
	_model_root.name = "MantisVeilModel" if is_mantis else "EnemyCatamaranModel"
	_model_root.scale = Vector3(model_scale, model_scale, model_scale)
	# Rotate 180 deg Y so Blender +Y bow faces +Z (toward the player!)
	_model_root.rotation_degrees.y = 180.0
	_model_pivot.add_child(_model_root)
	if is_mantis:
		VfxMatHelper.upgrade_mantis_vfx(_model_root)
	else:
		VfxMatHelper.upgrade_enemy_vfx(_model_root)

	_anim_player = _model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player != null:
		var shoot_anim: String = _find_anim_name("Laser_Shooting")
		if shoot_anim != "":
			_anim_player.play(shoot_anim)
			_anim_player.seek(0.0, true)
			_anim_player.pause()

func setup(spawn_pos: Vector3, player: Node3D, projectiles_parent: Node3D, sfx: SfxManager, speed_scale: float = 1.0, rubble_parent: Node3D = null, ship_archetype: String = "catamaran") -> void:
	archetype = ship_archetype
	position = spawn_pos
	_base_x = spawn_pos.x
	_base_y = spawn_pos.y
	_player_ref = player
	_projectiles_parent = projectiles_parent
	_rubble_parent = rubble_parent if rubble_parent != null else get_parent()
	_sfx = sfx

	var arch_speed_mult: float = 1.0
	if archetype == "mantis_veil":
		# Level 02 RAZOR-03 MANTIS VEIL: Stronger armor, faster lightspeed interception, heavy triple EW cannons!
		_load_enemy_model("res://razor03_mantis_veil.glb", 0.62, true)
		max_hp = 240
		hp = 240
		xp_reward = 400
		overdrive_reward = 20.0
		drop_bonus_mult = 1.45
		enemy_laser_damage = 205
		enemy_bolt_speed = 128.0
		arch_speed_mult = 1.42
		_weave_freq *= 1.45
		_weave_amp_x *= 1.25
		if _hitbox != null and _hitbox.get_child_count() > 0:
			var col_m: CollisionShape3D = _hitbox.get_child(0) as CollisionShape3D
			if col_m != null and col_m.shape is BoxShape3D:
				(col_m.shape as BoxShape3D).size = Vector3(6.8, 2.5, 9.6)
	elif archetype == "interceptor":
		max_hp = 45
		hp = 45
		xp_reward = 150
		overdrive_reward = 12.0
		drop_bonus_mult = 0.75
		enemy_laser_damage = 135
		arch_speed_mult = 1.26
		_weave_freq *= 1.35
		if _model_root != null:
			_model_root.scale = Vector3(0.58, 0.58, 0.58)
			_apply_archetype_palette("interceptor")
	elif archetype == "heavy":
		max_hp = 280
		hp = 280
		xp_reward = 450
		overdrive_reward = 24.0
		drop_bonus_mult = 2.20
		enemy_laser_damage = 195
		arch_speed_mult = 0.76
		_weave_amp_x *= 0.65
		if _model_root != null:
			_model_root.scale = Vector3(1.06, 1.06, 1.06)
			_apply_archetype_palette("heavy")
		if _hitbox != null and _hitbox.get_child_count() > 0:
			var col_s: CollisionShape3D = _hitbox.get_child(0) as CollisionShape3D
			if col_s != null and col_s.shape is BoxShape3D:
				(col_s.shape as BoxShape3D).size = Vector3(7.2, 3.2, 9.6)
	else:
		max_hp = 120
		hp = 120
		xp_reward = 250
		overdrive_reward = 16.0
		drop_bonus_mult = 1.0

	# Much faster high-energy approach and blistering flyby pass speed!
	approach_speed = 26.5 * speed_scale * arch_speed_mult * randf_range(0.90, 1.14)
	flyby_speed = maxf(approach_speed * 2.55, 78.0) * randf_range(0.95, 1.12)
	_current_z_speed = approach_speed
	_peak_z_speed = approach_speed

func _apply_archetype_palette(arch: String) -> void:
	if _model_root == null:
		return
	var pal: Dictionary = {}
	if arch == "interceptor":
		pal = {
			"Mat_Enemy_CreamArmor":   [Color(0.56, 0.12, 0.10), 0.35, 0.34],
			"Mat_Enemy_LightGrey":    [Color(0.28, 0.14, 0.16), 0.45, 0.36],
			"Mat_Enemy_CobaltAccent": [Color(0.92, 0.24, 0.12), 0.55, 0.28],
		}
	elif arch == "heavy":
		pal = {
			"Mat_Enemy_CreamArmor":   [Color(0.22, 0.25, 0.30), 0.72, 0.34],
			"Mat_Enemy_LightGrey":    [Color(0.14, 0.16, 0.20), 0.80, 0.38],
			"Mat_Enemy_CobaltAccent": [Color(0.92, 0.52, 0.10), 0.62, 0.28],
		}
	if pal.is_empty():
		return
	for child in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi != null and mi.mesh != null:
			VfxMatHelper._apply_pbr_by_name(mi, pal, 3.2)

func _find_anim_name(substr: String) -> String:
	if _anim_player == null:
		return ""
	for aname in _anim_player.get_animation_list():
		if substr.to_lower() in String(aname).to_lower():
			return String(aname)
	return ""

func _process(delta: float) -> void:
	if state == "EXPLODING":
		_process_explosion(delta)
		return

	var prev_pos: Vector3 = position

	# High-speed approach transitioning smoothly into a blazing afterburner flyby past the player!
	if position.z >= -42.0 and state == "APPROACHING":
		state = "FLYBY"

	var flyby_t: float = clampf((position.z - (-42.0)) / 40.0, 0.0, 1.0)
	_current_z_speed = lerpf(approach_speed, flyby_speed, pow(flyby_t, 1.25))
	_peak_z_speed = maxf(_peak_z_speed, _current_z_speed)
	position.z += _current_z_speed * delta

	# Play high-speed Doppler flyby whoosh right as the enemy rockets past your wing!
	if not _flyby_sfx_played and position.z >= -6.0:
		_flyby_sfx_played = true
		if _sfx != null:
			_sfx.play_flyby()

	# Dynamic lateral/vertical weaving during long-range approach
	_weave_phase += delta * _weave_freq
	var weave_x: float = clampf(_base_x + sin(_weave_phase) * _weave_amp_x, -11.5, 11.5)
	var weave_y: float = clampf(_base_y + cos(_weave_phase * 0.72) * _weave_amp_y, -2.4, 5.8)

	var target_x: float = weave_x
	var target_y: float = weave_y
	var steer_rate: float = 2.8

	# Predictive evasive swerve + unbreakable no-touch exclusion envelope around the player ship!
	if is_instance_valid(_player_ref):
		var p_pos: Vector3 = _player_ref.global_position
		if position.z > -50.0:
			var dx_now: float = position.x - p_pos.x
			if not _evade_committed:
				_evade_committed = true
				if absf(dx_now) > 1.0:
					_evade_side = 1.0 if dx_now >= 0.0 else -1.0
				else:
					_evade_side = -1.0 if p_pos.x > 0.0 else 1.0
				if position.y >= p_pos.y:
					_evade_vert = randf_range(0.28, 0.95)
				else:
					_evade_vert = randf_range(-0.65, -0.18)
			elif position.z < -28.0 and absf(dx_now) > 4.5:
				# Gently adapt breakaway side while still well ahead if player crosses far over
				_evade_side = 1.0 if dx_now >= 0.0 else -1.0

			var dodge_blend: float = clampf((position.z - (-50.0)) / 30.0, 0.0, 1.0)
			# Bypass lane sits comfortably outside the player's safe clearance radius in open space
			var bypass_x: float = p_pos.x + _evade_side * (safe_clear_x + 2.2)
			var bypass_y: float = clampf(p_pos.y + _evade_vert * 2.8, -4.8, 8.2)
			target_x = lerpf(weave_x, bypass_x, dodge_blend)
			target_y = lerpf(weave_y, bypass_y, dodge_blend)
			steer_rate = lerpf(3.2, 12.5, dodge_blend)

		position.x = lerpf(position.x, target_x, clampf(delta * steer_rate, 0.0, 1.0))
		position.y = lerpf(position.y, target_y, clampf(delta * steer_rate, 0.0, 1.0))

		# Hard mathematical non-collision safety envelope during close flyby (-18m .. +12m)!
		if position.z > -18.0 and position.z < 12.0:
			var dx: float = position.x - p_pos.x
			var dy: float = position.y - p_pos.y
			var nx: float = dx / safe_clear_x
			var ny: float = dy / safe_clear_y
			var ellip_sq: float = nx * nx + ny * ny
			if ellip_sq < 1.0:
				var push_dir: Vector2
				if ellip_sq < 0.0004:
					push_dir = Vector2(_evade_side, 0.25).normalized()
				else:
					push_dir = Vector2(nx, ny).normalized()
				var safe_x: float = p_pos.x + push_dir.x * safe_clear_x
				var safe_y: float = p_pos.y + push_dir.y * safe_clear_y
				if position.z < -10.0:
					var ramp: float = clampf((position.z - (-18.0)) / 8.0, 0.0, 1.0)
					position.x = lerpf(position.x, safe_x, clampf(ramp * 0.55 + delta * 14.0, 0.0, 1.0))
					position.y = lerpf(position.y, safe_y, clampf(ramp * 0.55 + delta * 14.0, 0.0, 1.0))
				else:
					# Strict guarantee: never enters the player's exclusion ellipse while passing!
					position.x = safe_x
					position.y = safe_y

		# Record closest clearance while passing longitudinally alongside the player ship
		if position.z >= -8.0 and position.z <= 8.0:
			var cdx: float = position.x - p_pos.x
			var cdy: float = position.y - p_pos.y
			var xy_dist: float = Vector2(cdx, cdy).length()
			var ellip_norm: float = Vector2(cdx / safe_clear_x, cdy / safe_clear_y).length()
			_min_pass_xy_dist = minf(_min_pass_xy_dist, xy_dist)
			_min_pass_ellip = minf(_min_pass_ellip, ellip_norm)
	else:
		position.x = lerpf(position.x, target_x, clampf(delta * steer_rate, 0.0, 1.0))
		position.y = lerpf(position.y, target_y, clampf(delta * steer_rate, 0.0, 1.0))

	# Dramatic aerodynamic roll banking & sleek nose alignment into the high-speed flyby
	var inv_dt: float = 1.0 / maxf(delta, 0.001)
	var actual_vx: float = (position.x - prev_pos.x) * inv_dt
	var actual_vy: float = (position.y - prev_pos.y) * inv_dt
	var bank_limit: float = 0.36 if state == "APPROACHING" else 0.88
	var target_bank: float = clampf(-actual_vx * 0.042, -bank_limit, bank_limit)
	_model_pivot.rotation.z = lerpf(_model_pivot.rotation.z, target_bank, clampf(delta * 6.5, 0.0, 1.0))

	if state == "FLYBY":
		var fly_yaw: float = clampf(atan2(actual_vx, maxf(10.0, _current_z_speed)), -0.45, 0.45)
		var fly_pitch: float = clampf(-atan2(actual_vy, maxf(10.0, _current_z_speed)) * 0.65, -0.32, 0.32)
		_model_pivot.rotation.y = lerpf(_model_pivot.rotation.y, fly_yaw, clampf(delta * 6.0, 0.0, 1.0))
		_model_pivot.rotation.x = lerpf(_model_pivot.rotation.x, fly_pitch, clampf(delta * 6.0, 0.0, 1.0))
	elif is_instance_valid(_player_ref):
		var to_player: Vector3 = (_player_ref.global_position - global_position)
		var yaw_to: float = clampf(atan2(to_player.x, maxf(1.0, to_player.z)), -0.35, 0.35)
		var pitch_to: float = clampf(-atan2(to_player.y, maxf(1.0, to_player.z)) * 0.6, -0.22, 0.22)
		_model_pivot.rotation.y = lerpf(_model_pivot.rotation.y, yaw_to, clampf(delta * 3.5, 0.0, 1.0))
		_model_pivot.rotation.x = lerpf(_model_pivot.rotation.x, pitch_to, clampf(delta * 3.5, 0.0, 1.0))

	# Enemy Laser Shooting Animation + Synchronized Crimson Laser Bolts (rapid aggressive fire!)
	if _shooting_active:
		_shoot_anim_time += delta
		# Sync with 1.35x speed Anim_01_Laser_Shooting salvo timestamps
		var salvo_times: Array[float] = [0.30, 0.78, 1.22]
		for k in range(3):
			if not _salvo_fired_flags[k] and _shoot_anim_time >= salvo_times[k]:
				_salvo_fired_flags[k] = true
				if position.z < -12.0:
					_spawn_enemy_laser_salvo()
		if _shoot_anim_time >= 1.82:
			_shooting_active = false
			_shoot_cooldown = randf_range(0.35, 0.85)
			if _anim_player != null:
				var shoot_anim: String = _find_anim_name("Laser_Shooting")
				if shoot_anim != "":
					_anim_player.seek(0.0, true)
					_anim_player.pause()
	else:
		if position.z > -142.0 and position.z < -16.0:
			_shoot_cooldown -= delta
			if _shoot_cooldown <= 0.0:
				_start_laser_attack_animation()

	_impact_fx_cd = maxf(0.0, _impact_fx_cd - delta)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_light != null:
			_hit_light.visible = true
			_hit_light.light_energy = 14.0 * (_hit_flash_timer / 0.16)
	elif _hit_light != null and _hit_light.visible:
		_hit_light.light_energy = 0.0
		_hit_light.visible = false

	# Once safely past the player ship, release target lock & hitbox cleanly
	if not _passed_player and position.z > 2.5:
		_passed_player = true
		remove_from_group("enemies")
		if _hitbox != null:
			_hitbox.remove_from_group("enemies")
			_hitbox.set_deferred("monitorable", false)

	# Despawn cleanly once well behind the chase camera
	if position.z >= despawn_z:
		flew_past.emit(_min_pass_xy_dist, _min_pass_ellip, _peak_z_speed)
		queue_free()

func _start_laser_attack_animation() -> void:
	_shooting_active = true
	_shoot_anim_time = 0.0
	_salvo_fired_flags = [false, false, false]
	if _anim_player != null:
		var shoot_anim: String = _find_anim_name("Laser_Shooting")
		if shoot_anim != "":
			_anim_player.stop()
			_anim_player.play(shoot_anim, -1.0, 1.35)
			print("[EnemyShip] Playing animation '%s' at z=%.1f" % [shoot_anim, position.z])

func _spawn_enemy_laser_salvo() -> void:
	if _projectiles_parent == null or not is_instance_valid(_player_ref):
		return
	if _sfx != null:
		_sfx.play_enemy_laser()

	# Aim from forward weapon muzzles toward player's current position with archetype-specific patterns!
	var target_pos: Vector3 = _player_ref.global_position + Vector3(randf_range(-1.15, 1.15), randf_range(-0.75, 0.75), 0.0)
	if archetype == "mantis_veil":
		# RAZOR-03 Mantis Veil fires triple high-speed violet EW plasma bolts (Sensor Boom + Port EW Pod + Starboard Emitter!)
		var m_offsets: Array[Vector3] = [
			Vector3( 0.00, 0.03, 5.75),
			Vector3( 3.40, 0.02, 0.58),
			Vector3(-2.84, 0.02, 0.02),
		]
		var m_spreads_x: Array[float] = [0.0, 1.45, -1.45]
		for k: int in range(3):
			var muzzle_pos: Vector3 = _model_pivot.global_transform * m_offsets[k]
			var aim_p: Vector3 = target_pos + Vector3(m_spreads_x[k], randf_range(-0.4, 0.4), 0.0)
			var dir: Vector3 = (aim_p - muzzle_pos).normalized()
			var bolt := LaserBolt.new()
			_projectiles_parent.add_child(bolt)
			bolt.setup(muzzle_pos, dir, true, enemy_laser_damage, enemy_bolt_speed, "mantis_ew_bolt")
	elif archetype == "interceptor":
		var muzzle_pos: Vector3 = _model_pivot.global_transform * Vector3(0.0, -0.05, 3.2)
		var dir: Vector3 = (target_pos - muzzle_pos).normalized()
		var bolt := LaserBolt.new()
		_projectiles_parent.add_child(bolt)
		bolt.setup(muzzle_pos, dir, true, enemy_laser_damage, enemy_bolt_speed * 1.12)
	elif archetype == "heavy":
		# Heavy armored gunship unleashes a 3-bolt fan volley!
		var offsets_h: Array[Vector3] = [Vector3(-2.1, -0.06, 5.2), Vector3(0.0, 0.10, 4.8), Vector3(2.1, -0.06, 5.2)]
		var spreads_x: Array[float] = [-2.6, 0.0, 2.6]
		for k: int in range(3):
			var muzzle_pos: Vector3 = _model_pivot.global_transform * offsets_h[k]
			var aim_p: Vector3 = target_pos + Vector3(spreads_x[k], 0.0, 0.0)
			var dir: Vector3 = (aim_p - muzzle_pos).normalized()
			var bolt := LaserBolt.new()
			_projectiles_parent.add_child(bolt)
			bolt.setup(muzzle_pos, dir, true, enemy_laser_damage, enemy_bolt_speed * 0.94)
	else:
		var prong_offsets: Array[Vector3] = [Vector3(-1.65, -0.06, 4.30), Vector3(1.65, -0.06, 4.30)]
		for local_off: Vector3 in prong_offsets:
			var muzzle_pos: Vector3 = _model_pivot.global_transform * local_off
			var dir: Vector3 = (target_pos - muzzle_pos).normalized()
			var bolt := LaserBolt.new()
			_projectiles_parent.add_child(bolt)
			bolt.setup(muzzle_pos, dir, true, enemy_laser_damage, enemy_bolt_speed)

	fired_lasers.emit(global_position)

func apply_damage(dmg: int, hit_pos: Vector3) -> void:
	if state == "EXPLODING":
		return
	hp -= dmg
	_hit_flash_timer = 0.16
	# Brief impact kick + tactile spark burst right at laser impact point!
	position.z -= 0.45
	if hp > 0:
		var is_web: bool = OS.has_feature("web")
		if not is_web or _impact_fx_cd <= 0.0:
			if is_web:
				_impact_fx_cd = 0.14
			var fx_parent: Node3D = _rubble_parent if is_instance_valid(_rubble_parent) else (get_parent() as Node3D)
			if fx_parent != null:
				RealisticExplosion.spawn(fx_parent, hit_pos, "impact", Vector3(0.0, 0.0, _current_z_speed * 0.4))
	if hp <= 0:
		_trigger_explosion()

func _trigger_explosion() -> void:
	state = "EXPLODING"
	_shooting_active = false
	_explo_timer = 0.0
	_rubble_emitted = false
	_explo_anim_paused = false
	remove_from_group("enemies")

	# Disable collision immediately so dead enemy never blocks shots or hurts player
	if _hitbox != null:
		_hitbox.remove_from_group("enemies")
		_hitbox.set_deferred("monitorable", false)

	if _sfx != null:
		_sfx.play_explosion()

	# Play Blender Anim_02_Explosion for hull break-apart, while swapping out old sphere VFX for our realistic pyrotechnic explosion!
	if _anim_player != null:
		var explo_anim: String = _find_anim_name("Explosion")
		if explo_anim != "":
			_anim_player.stop()
			_anim_player.play(explo_anim)
			print("[EnemyShip] Playing realistic explosion + hull shatter '%s'!" % explo_anim)
	if _model_root != null:
		for child in _model_root.find_children("*", "MeshInstance3D", true, false):
			var nm: String = child.name
			if "VFX_Explo_" in nm or "VFX_Ion" in nm:
				(child as Node3D).visible = false

	# Spawn multi-layered realistic billowing fire/smoke/spark/shockwave explosion!
	var fx_parent: Node3D = _rubble_parent if is_instance_valid(_rubble_parent) else (get_parent() as Node3D)
	if fx_parent != null:
		var out_x: float = (1.0 if position.x >= 0.0 else -1.0) * 6.5
		RealisticExplosion.spawn(fx_parent, global_position, "enemy", Vector3(out_x, 0.8, maxf(_current_z_speed * 0.35, 10.0)))

	# Spawn persistent solid tumbling hull rubble that NEVER fades away and flies widely past the player!
	_spawn_persistent_rubble()

	destroyed.emit(global_position, xp_reward)
	destroyed_ex.emit(self, global_position, xp_reward, overdrive_reward, drop_bonus_mult)

func _spawn_persistent_rubble() -> void:
	if _rubble_emitted:
		return
	_rubble_emitted = true
	var parent_node: Node3D = _rubble_parent if is_instance_valid(_rubble_parent) else (get_parent() as Node3D)
	if parent_node == null:
		return
	var is_web: bool = OS.has_feature("web")
	var spawned: Array = []
	# Widely scattered black-charred wreckage parts; occasionally pieces burn with dark smoke trails!
	var count: int = 7 if is_web else 14
	var burning_indices: Dictionary = {}
	if randf() < burning_debris_chance:
		var pool: Array[int] = []
		for idx: int in range(count):
			pool.append(idx)
		pool.shuffle()
		var burn_cnt: int = randi_range(1, 2) if is_web else randi_range(2, 3)
		for b: int in range(burn_cnt):
			burning_indices[pool[b]] = true

	var base_angle_offset: float = randf_range(0.0, TAU)
	for i: int in range(count):
		var chunk := EnemyRubbleChunk.new()
		var ang: float = base_angle_offset + (float(i) / float(count)) * TAU + randf_range(-0.28, 0.28)
		var dir := Vector3(cos(ang), sin(ang) * randf_range(0.58, 0.95), 0.0).normalized()
		var radius_off: float = randf_range(1.4, 6.2)
		var spawn_off := Vector3(dir.x * radius_off, dir.y * radius_off * 0.80, randf_range(-4.5, 4.5))
		var is_burning: bool = burning_indices.has(i)
		var with_light: bool = is_burning and not is_web
		parent_node.add_child(chunk)
		chunk.setup(global_position + spawn_off, _player_ref, dir, maxf(_current_z_speed, 28.0), i, is_burning, with_light)
		spawned.append(chunk)
	rubble_spawned.emit(spawned)

func _process_explosion(delta: float) -> void:
	_explo_timer += delta
	# Hide the intact ship model right inside the blinding blast flash so it completely shatters
	# into the 14 widely scattering charred & burning wreckage pieces (no intact rigid clump left behind!)
	if not _explo_anim_paused and _explo_timer >= 0.08:
		_explo_anim_paused = true
		if _anim_player != null:
			_anim_player.stop()
		if _model_root != null:
			_model_root.visible = false

	# Dynamic detonation OmniLight3D curve synced to RealisticExplosion
	if _explo_timer < 0.25:
		if _explo_light != null:
			_explo_light.visible = true
			_explo_light.light_energy = 16.0
	elif _explo_timer < 1.35:
		if _explo_light != null:
			_explo_light.visible = true
			_explo_light.light_energy = lerpf(16.0, 0.0, (_explo_timer - 0.25) / 1.10)
	else:
		if _explo_light != null:
			_explo_light.light_energy = 0.0
			_explo_light.visible = false
		queue_free()
