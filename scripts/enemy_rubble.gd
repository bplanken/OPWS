class_name EnemyRubbleChunk
extends Node3D

signal flew_past(min_xy_dist: float, min_ellip: float, final_scale: float)

@export var safe_clear_x: float = 8.4
@export var safe_clear_y: float = 5.2
@export var despawn_z: float = 24.0

var _player_ref: Node3D
var _vel_xy := Vector2.ZERO
var _z_speed: float = 34.0
var _flyby_z_speed: float = 88.0
var _ang_vel := Vector3.ZERO
var _evade_committed: bool = false
var _evade_side: float = 1.0
var _evade_vert: float = 0.45
var _min_pass_xy: float = 999.0
var _min_pass_ellip: float = 999.0

var _is_burning: bool = false
var _age: float = 0.0
var _flame_nodes: Array[MeshInstance3D] = []
var _flame_mats: Array[ShaderMaterial] = []
var _fire_light: OmniLight3D = null
var _trail_puffs: Array[Dictionary] = []
var _trail_emit_timer: float = 0.0
var _trail_next_idx: int = 0

static var _char_shader: Shader = null
static var _fire_shader: Shader = null
static var _sphere_mesh: SphereMesh = null

static func _ensure_resources() -> void:
	var is_web: bool = OS.has_feature("web")
	if _char_shader == null:
		_char_shader = load("res://shaders/vfx_charred_debris_web.gdshader" if is_web else "res://shaders/vfx_charred_debris.gdshader")
	if _fire_shader == null:
		_fire_shader = load("res://shaders/vfx_fireball_web.gdshader" if is_web else "res://shaders/vfx_fireball.gdshader")
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 0.55
		_sphere_mesh.height = 1.10
		_sphere_mesh.radial_segments = 10 if is_web else 16
		_sphere_mesh.rings = 6 if is_web else 10

func _make_charred_mat(base_col: Color, metallic: float, roughness: float, burn_amt: float, ember_int: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _char_shader
	mat.set_shader_parameter("base_color", Vector3(base_col.r, base_col.g, base_col.b))
	mat.set_shader_parameter("base_metallic", metallic)
	mat.set_shader_parameter("base_roughness", roughness)
	mat.set_shader_parameter("burn_amount", burn_amt)
	mat.set_shader_parameter("ember_intensity", ember_int)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 95.0))
	return mat

func setup(spawn_pos: Vector3, player: Node3D, burst_dir: Vector3, base_z_speed: float, chunk_variant: int, force_burning: bool = false, with_light: bool = false) -> void:
	_ensure_resources()
	position = spawn_pos
	_player_ref = player
	_is_burning = force_burning

	# Wide, chaotic 3D radial scatter with strong ballistic inertia so parts fly FAR apart across the screen!
	var b2 := Vector2(burst_dir.x, burst_dir.y)
	if b2.length_squared() < 0.04:
		b2 = Vector2(1.0 if (chunk_variant % 2 == 0) else -1.0, randf_range(-0.6, 0.6)).normalized()
	else:
		b2 = b2.normalized()
	# Wide speed tier spread: pieces scatter dramatically across the full viewport while staying visible as they whip past!
	var scatter_speed: float = randf_range(12.0, 34.0)
	_vel_xy = Vector2(b2.x * scatter_speed * 1.15, b2.y * scatter_speed * 0.84)
	_evade_side = 1.0 if b2.x >= 0.0 else -1.0
	_evade_vert = 0.65 if b2.y >= 0.0 else -0.55

	# Wide Z-depth velocity variance so the debris cloud stretches deeply in 3D instead of moving as a flat clump!
	var z_tier: float = randf_range(-16.0, 32.0)
	_z_speed = clampf(base_z_speed + z_tier, 14.0, 74.0)
	_flyby_z_speed = randf_range(62.0, 118.0)

	_ang_vel = Vector3(
		randf_range(-9.5, 9.5),
		randf_range(-9.5, 9.5),
		randf_range(-9.5, 9.5)
	)
	_build_wreckage_piece(chunk_variant)
	if _is_burning:
		_attach_burning_fire_and_smoke(with_light)

func _build_wreckage_piece(variant: int) -> void:
	var piece_root := Node3D.new()
	piece_root.name = "WreckagePiece"
	piece_root.rotation = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), randf_range(0.0, TAU))
	add_child(piece_root)

	var cream_col := Color(0.78, 0.73, 0.64)
	var steel_col := Color(0.18, 0.21, 0.26)
	var cobalt_col := Color(0.14, 0.36, 0.80)
	var soot_col := Color(0.09, 0.08, 0.09)

	var burn_lvl: float = randf_range(0.68, 0.94) if _is_burning else randf_range(0.45, 0.82)
	var ember_lvl: float = randf_range(2.8, 5.2) if _is_burning else randf_range(0.4, 2.0)

	var mod_v: int = variant % 6
	if mod_v == 0:
		# Torn catamaran cream outer hull armor plate with blackened internal frame rib
		var plate := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(randf_range(1.15, 1.85), randf_range(0.18, 0.30), randf_range(1.05, 1.75))
		plate.mesh = pb
		plate.material_override = _make_charred_mat(cream_col, 0.28, 0.42, burn_lvl, ember_lvl)
		piece_root.add_child(plate)

		var rib := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(pb.size.x * 0.88, 0.34, 0.26)
		rib.mesh = rb
		rib.position = Vector3(0.0, -0.18, pb.size.z * 0.24)
		rib.material_override = _make_charred_mat(steel_col, 0.72, 0.46, minf(0.96, burn_lvl + 0.16), ember_lvl * 1.15)
		piece_root.add_child(rib)
	elif mod_v == 1:
		# Severed scorched engine thruster pod
		var pod := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = randf_range(0.36, 0.52)
		cyl.bottom_radius = cyl.top_radius * 1.18
		cyl.height = randf_range(1.35, 2.05)
		cyl.radial_segments = 10
		pod.mesh = cyl
		pod.rotation_degrees.x = 90.0
		pod.material_override = _make_charred_mat(steel_col, 0.78, 0.38, minf(0.95, burn_lvl + 0.12), ember_lvl * 1.3)
		piece_root.add_child(pod)

		var shroud := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(cyl.bottom_radius * 1.9, 0.22, cyl.height * 0.65)
		shroud.mesh = sb
		shroud.position = Vector3(0.0, cyl.top_radius * 0.85, 0.0)
		shroud.material_override = _make_charred_mat(cream_col, 0.25, 0.45, burn_lvl, ember_lvl)
		piece_root.add_child(shroud)
	elif mod_v == 2:
		# Shattered cobalt-accented wing fin with heavy black blast scorching
		var fin := MeshInstance3D.new()
		var pr := PrismMesh.new()
		pr.size = Vector3(randf_range(1.25, 1.95), randf_range(0.55, 0.95), randf_range(0.22, 0.34))
		fin.mesh = pr
		fin.material_override = _make_charred_mat(cobalt_col, 0.52, 0.36, burn_lvl, ember_lvl)
		piece_root.add_child(fin)

		var trim := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(pr.size.x * 0.75, 0.24, 0.36)
		trim.mesh = tb
		trim.position = Vector3(0.0, -pr.size.y * 0.35, 0.0)
		trim.material_override = _make_charred_mat(cream_col, 0.28, 0.42, minf(0.94, burn_lvl + 0.1), ember_lvl)
		piece_root.add_child(trim)
	elif mod_v == 3:
		# Split catamaran prow / cockpit cowling with dark burned edge damage
		var prow := MeshInstance3D.new()
		var pr := PrismMesh.new()
		pr.size = Vector3(randf_range(0.95, 1.45), randf_range(0.70, 1.05), randf_range(1.35, 2.10))
		prow.mesh = pr
		prow.rotation_degrees.x = -90.0
		prow.material_override = _make_charred_mat(cream_col, 0.30, 0.40, burn_lvl, ember_lvl)
		piece_root.add_child(prow)
	elif mod_v == 4:
		# Long blackened structural boom spar with twisted flange
		var spar := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(randf_range(0.26, 0.44), randf_range(0.26, 0.44), randf_range(1.75, 2.75))
		spar.mesh = sb
		spar.material_override = _make_charred_mat(soot_col, 0.65, 0.58, minf(0.98, burn_lvl + 0.18), ember_lvl * 1.1)
		piece_root.add_child(spar)

		var flange := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(0.95, 0.14, 0.62)
		flange.mesh = fb
		flange.position = Vector3(0.28, 0.10, -0.45)
		flange.rotation_degrees.z = 24.0
		flange.material_override = _make_charred_mat(cream_col, 0.25, 0.46, burn_lvl, ember_lvl)
		piece_root.add_child(flange)
	else:
		# Heavily carbonized black reactor/hull core fragment glowing with molten slag fissures!
		var core := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(randf_range(0.75, 1.25), randf_range(0.55, 0.95), randf_range(0.85, 1.45))
		core.mesh = cb
		core.material_override = _make_charred_mat(soot_col, 0.42, 0.68, 0.95, randf_range(3.8, 6.2))
		piece_root.add_child(core)

func _attach_burning_fire_and_smoke(with_light: bool) -> void:
	var is_web: bool = OS.has_feature("web")
	# 1) Live attached flickering flames licking directly off the burning hull chunk!
	var flame_cnt: int = 1 if is_web else 2
	for f_idx: int in range(flame_cnt):
		var fm := MeshInstance3D.new()
		fm.mesh = _sphere_mesh
		var fmat := ShaderMaterial.new()
		fmat.shader = _fire_shader
		fmat.set_shader_parameter("progress", 0.20 if f_idx == 0 else 0.34)
		fmat.set_shader_parameter("hot_strength", 4.2 if f_idx == 0 else 3.2)
		fmat.set_shader_parameter("displace_amount", 0.42)
		fmat.set_shader_parameter("noise_scale", 2.9)
		fmat.set_shader_parameter("seed_offset", randf_range(0.0, 90.0))
		fmat.set_shader_parameter("smoke_density", 0.58 if f_idx == 0 else 0.85)
		fm.material_override = fmat
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fm.position = Vector3(randf_range(-0.35, 0.35), randf_range(-0.20, 0.35), randf_range(-0.35, 0.35))
		var sc: float = randf_range(0.95, 1.45) if f_idx == 0 else randf_range(0.75, 1.15)
		fm.scale = Vector3(sc, sc * 1.25, sc)
		add_child(fm)
		_flame_nodes.append(fm)
		_flame_mats.append(fmat)

	# 2) Optional warm flickering firelight illuminating nearby charred hull plates
	if with_light and not is_web:
		_fire_light = OmniLight3D.new()
		_fire_light.light_color = Color(1.0, 0.48, 0.12)
		_fire_light.light_energy = 8.5
		_fire_light.omni_range = 14.0
		add_child(_fire_light)

	# 3) World-space pooled streaming trail of fire cooling into rich dark billowing smoke!
	var puff_count: int = 4 if is_web else 8
	for i: int in range(puff_count):
		var puff := MeshInstance3D.new()
		puff.mesh = _sphere_mesh
		puff.top_level = true
		puff.visible = false
		var pmat := ShaderMaterial.new()
		pmat.shader = _fire_shader
		pmat.set_shader_parameter("progress", 0.58)
		pmat.set_shader_parameter("hot_strength", 2.9)
		pmat.set_shader_parameter("displace_amount", 0.48)
		pmat.set_shader_parameter("noise_scale", 2.7)
		pmat.set_shader_parameter("seed_offset", randf_range(0.0, 95.0))
		pmat.set_shader_parameter("smoke_density", 0.98)
		puff.material_override = pmat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(puff)
		_trail_puffs.append({
			"node": puff,
			"mat": pmat,
			"age": 99.0,
			"life": 0.55,
			"vel": Vector3.ZERO,
			"base_s": randf_range(0.95, 1.50),
		})

func _update_burning_vfx(delta: float, cur_vel_3d: Vector3) -> void:
	if not _is_burning:
		return

	# Flicker attached flames organically
	for i: int in range(_flame_nodes.size()):
		var fm: MeshInstance3D = _flame_nodes[i]
		var fmat: ShaderMaterial = _flame_mats[i]
		var p_osc: float = (0.16 if i == 0 else 0.30) + 0.10 * sin(_age * (11.0 + float(i) * 3.7) + float(i) * 2.1)
		fmat.set_shader_parameter("progress", clampf(p_osc, 0.08, 0.62))
		var pulse_s: float = 1.0 + 0.22 * sin(_age * 16.0 + float(i) * 1.7)
		var base_sc: float = 1.15 if i == 0 else 0.92
		fm.scale = Vector3(base_sc * pulse_s, base_sc * 1.25 * pulse_s, base_sc * pulse_s)

	if _fire_light != null:
		_fire_light.light_energy = 7.5 + 2.8 * sin(_age * 28.0)

	# Emit pooled streaming fire-to-black-smoke trail puffs behind the tumbling burning chunk!
	_trail_emit_timer -= delta
	if _trail_emit_timer <= 0.0 and not _trail_puffs.is_empty():
		_trail_emit_timer = 0.048
		var pd: Dictionary = _trail_puffs[_trail_next_idx]
		_trail_next_idx = (_trail_next_idx + 1) % _trail_puffs.size()
		var puff: MeshInstance3D = pd["node"] as MeshInstance3D
		puff.global_position = global_position + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
		puff.rotation = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), randf_range(0.0, TAU))
		puff.visible = true
		pd["age"] = 0.0
		pd["life"] = randf_range(0.42, 0.62)
		# Trail puffs lag noticeably behind the streaking debris chunk to draw a long fiery-smoke contrail!
		pd["vel"] = cur_vel_3d * 0.24 + Vector3(randf_range(-2.0, 2.0), randf_range(-1.5, 2.5), randf_range(-3.0, 2.0))

	for pd: Dictionary in _trail_puffs:
		var p_age: float = float(pd["age"])
		var p_life: float = float(pd["life"])
		var puff: MeshInstance3D = pd["node"] as MeshInstance3D
		if p_age >= p_life:
			puff.visible = false
			continue
		p_age += delta
		pd["age"] = p_age
		var t: float = clampf(p_age / maxf(0.05, p_life), 0.0, 1.0)
		puff.global_position += (pd["vel"] as Vector3) * delta
		var sc: float = float(pd["base_s"]) * lerpf(0.75, 2.35, pow(t, 0.55))
		puff.scale = Vector3(sc, sc, sc)
		var pmat: ShaderMaterial = pd["mat"] as ShaderMaterial
		# Rapidly cool from burning orange embers (0.28) into thick dark billowing black smoke (0.96)!
		pmat.set_shader_parameter("progress", lerpf(0.28, 0.96, pow(t, 0.72)))

func _process(delta: float) -> void:
	_age += delta
	var prev_pos: Vector3 = position

	# Tumble wildly through warp space — NEVER shrinks or fades away!
	rotation += _ang_vel * delta

	# Surge forward (+Z) past the player & camera at varied warp velocities!
	var fly_t: float = clampf((position.z - (-55.0)) / 48.0, 0.0, 1.0)
	var cur_z_spd: float = lerpf(_z_speed, _flyby_z_speed, fly_t * fly_t)
	position.z += cur_z_spd * delta

	# Keep strong ballistic outward scatter (minimal damping!) so pieces spread HUGE across space!
	position.x += _vel_xy.x * delta
	position.y += _vel_xy.y * delta
	_vel_xy = _vel_xy.lerp(Vector2.ZERO, clampf(delta * 0.05, 0.0, 1.0))

	# Gentle center-corridor parting ONLY for pieces still inside the central sightline,
	# NEVER pulling already-widely-scattered outer pieces inward!
	if is_instance_valid(_player_ref):
		var p_pos: Vector3 = _player_ref.global_position
		if position.z > -95.0:
			var dx_now: float = position.x - p_pos.x
			var dy_now: float = position.y - p_pos.y
			if not _evade_committed:
				_evade_committed = true
				if absf(dx_now) > 0.5:
					_evade_side = 1.0 if dx_now >= 0.0 else -1.0
				_evade_vert = 0.65 if dy_now >= 0.0 else -0.55

			var nx0: float = dx_now / (safe_clear_x + 3.2)
			var ny0: float = dy_now / (safe_clear_y + 2.0)
			var e0_sq: float = nx0 * nx0 + ny0 * ny0
			if e0_sq < 1.0:
				var push_v: Vector2 = Vector2(_evade_side, _evade_vert).normalized() if (e0_sq < 0.02) else Vector2(nx0, ny0).normalized()
				# Add outward impulse rather than clamping to a fixed ring!
				_vel_xy += push_v * (24.0 * delta)
				position.x += push_v.x * (12.0 * delta)
				position.y += push_v.y * (8.5 * delta)

		# Unbreakable mathematical exclusion envelope during longitudinal pass-through!
		if position.z > -18.0 and position.z < 11.0:
			var dx: float = position.x - p_pos.x
			var dy: float = position.y - p_pos.y
			var nx: float = dx / safe_clear_x
			var ny: float = dy / safe_clear_y
			var ellip_sq: float = nx * nx + ny * ny
			if ellip_sq < 1.0:
				var push_dir: Vector2 = Vector2(_evade_side, _evade_vert).normalized() if ellip_sq < 0.0004 else Vector2(nx, ny).normalized()
				var safe_x: float = p_pos.x + push_dir.x * safe_clear_x
				var safe_y: float = p_pos.y + push_dir.y * safe_clear_y
				if position.z < -8.0:
					var ramp: float = clampf((position.z + 18.0) / 10.0, 0.0, 1.0)
					position.x = lerpf(position.x, safe_x, clampf(ramp * 0.65 + delta * 14.0, 0.0, 1.0))
					position.y = lerpf(position.y, safe_y, clampf(ramp * 0.65 + delta * 14.0, 0.0, 1.0))
				else:
					position.x = safe_x
					position.y = safe_y

		# Record closest clearance while passing player Z plane
		if position.z >= -7.0 and position.z <= 7.0:
			var cdx: float = position.x - p_pos.x
			var cdy: float = position.y - p_pos.y
			_min_pass_xy = minf(_min_pass_xy, Vector2(cdx, cdy).length())
			_min_pass_ellip = minf(_min_pass_ellip, Vector2(cdx / safe_clear_x, cdy / safe_clear_y).length())

	var cur_vel_3d: Vector3 = (position - prev_pos) / maxf(delta, 0.001)
	_update_burning_vfx(delta, cur_vel_3d)

	# Only free AFTER rubble has completely flown past the player & behind the camera!
	if position.z >= despawn_z:
		flew_past.emit(_min_pass_xy, _min_pass_ellip, scale.x)
		queue_free()
