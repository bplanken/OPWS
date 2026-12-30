class_name RealisticExplosion
extends Node3D

## Multi-layered Hollywood pyrotechnic space explosion VFX:
## 1) Blinding sub-second core ignition star-flare + dynamic OmniLight3D spike
## 2) Staggered cluster of 3D vertex-displaced FBM rolling fire-to-dark-smoke plumes
## 3) Feathered radial plasma blast shockwave disc
## 4) GPU-instanced blazing needle spark streaks (MultiMeshInstance3D)
## 5) Delayed secondary fuel-cell/ammo pop micro-detonations
## 6) Optional crackling electric blue-white reactor arcs (for boss hull damage!)

static var _fire_shader: Shader = null
static var _shock_shader: Shader = null
static var _halo_shader: Shader = null
static var _sphere_mesh: SphereMesh = null
static var _quad_mesh: QuadMesh = null
static var _spark_mesh: BoxMesh = null
static var _arc_mesh: BoxMesh = null
static var _spark_mat: StandardMaterial3D = null
static var _arc_mat: StandardMaterial3D = null

var _age: float = 0.0
var _total_duration: float = 2.2
var _drift_vel := Vector3.ZERO
var _scale_mult: float = 1.0

var _flash_node: MeshInstance3D = null
var _flash_mat: ShaderMaterial = null
var _flash_dur: float = 0.22
var _flash_max_s: float = 4.5

var _shock_node: MeshInstance3D = null
var _shock_mat: ShaderMaterial = null
var _shock_dur: float = 0.52
var _shock_max_s: float = 9.0

var _light: OmniLight3D = null
var _light_peak: float = 22.0

var _plumes: Array[Dictionary] = []
var _sparks_mm: MultiMeshInstance3D = null
var _spark_data: Array[Dictionary] = []
var _arcs_mm: MultiMeshInstance3D = null
var _arc_data: Array[Dictionary] = []

static func _ensure_resources() -> void:
	var is_web: bool = OS.has_feature("web")
	if _fire_shader == null:
		_fire_shader = load("res://shaders/vfx_fireball_web.gdshader" if is_web else "res://shaders/vfx_fireball.gdshader")
	if _shock_shader == null:
		_shock_shader = load("res://shaders/vfx_shockwave_ring.gdshader")
	if _halo_shader == null:
		_halo_shader = load("res://shaders/vfx_halo.gdshader")
	if _sphere_mesh == null:
		# Smooth sphere for vertex FBM billowing lobes (lean segment count on WebGL2 for 60 FPS!)
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 1.0
		_sphere_mesh.height = 2.0
		_sphere_mesh.radial_segments = 12 if is_web else 28
		_sphere_mesh.rings = 8 if is_web else 18
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
		_quad_mesh.size = Vector2(2.0, 2.0)
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.065, 0.065, 1.0)
	if _arc_mesh == null:
		_arc_mesh = BoxMesh.new()
		_arc_mesh.size = Vector3(0.055, 0.055, 1.0)
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.vertex_color_use_as_albedo = true
		_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_spark_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if _arc_mat == null:
		_arc_mat = StandardMaterial3D.new()
		_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_arc_mat.vertex_color_use_as_albedo = true
		_arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_arc_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_arc_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

static func spawn(parent: Node3D, world_or_local_pos: Vector3, preset: String = "enemy", drift_velocity: Vector3 = Vector3.ZERO, is_local: bool = false) -> RealisticExplosion:
	var fx := RealisticExplosion.new()
	parent.add_child(fx)
	if is_local:
		fx.position = world_or_local_pos
	else:
		fx.global_position = world_or_local_pos
	fx.setup(preset, drift_velocity)
	return fx

func setup(preset: String = "enemy", drift_velocity: Vector3 = Vector3.ZERO) -> void:
	_ensure_resources()
	_drift_vel = drift_velocity

	var plume_count: int = 6
	var spark_count: int = 56
	var arc_count: int = 0
	var secondary_pops: int = 2
	var shock_col := Color(1.0, 0.56, 0.16)

	if preset == "impact":
		# Crisp small laser-hit spark puff!
		_scale_mult = 0.28
		_total_duration = 0.42
		plume_count = 2
		spark_count = 14
		secondary_pops = 0
		_flash_dur = 0.10
		_flash_max_s = 1.4
		_shock_dur = 0.0
		_light_peak = 6.0
	elif preset == "boss_hull":
		# Dramatic localized boss armor rupture with secondary blasts & crackling blue reactor arcs!
		_scale_mult = 1.35
		_total_duration = 2.45
		plume_count = 8
		spark_count = 76
		arc_count = 12
		secondary_pops = 3
		_flash_dur = 0.26
		_flash_max_s = 7.2
		_shock_dur = 0.56
		_shock_max_s = 13.5
		_light_peak = 30.0
		shock_col = Color(1.0, 0.50, 0.14)
	elif preset == "boss_massive":
		# Catastrophic capital-ship meltdown blast!
		_scale_mult = 2.45
		_total_duration = 3.2
		plume_count = 11
		spark_count = 110
		arc_count = 20
		secondary_pops = 4
		_flash_dur = 0.38
		_flash_max_s = 14.5
		_shock_dur = 0.78
		_shock_max_s = 28.0
		_light_peak = 48.0
		shock_col = Color(0.55, 0.78, 1.0)
	else:
		# "enemy": Believable multi-lobed starfighter detonation!
		_scale_mult = 1.0
		_total_duration = 1.75
		plume_count = 6
		spark_count = 54
		arc_count = 4
		secondary_pops = 2
		_flash_dur = 0.20
		_flash_max_s = 5.2
		_shock_dur = 0.46
		_shock_max_s = 10.5
		_light_peak = 22.0

	var is_web: bool = OS.has_feature("web")
	if is_web:
		plume_count = maxi(1, int(ceil(float(plume_count) * 0.50)))
		spark_count = maxi(8, int(ceil(float(spark_count) * 0.45)))
		arc_count = int(ceil(float(arc_count) * 0.50))
		secondary_pops = mini(secondary_pops, 1 if preset != "boss_massive" else 2)

	_build_core_flash()
	if _shock_dur > 0.01:
		_build_shockwave(shock_col)
	_build_fire_smoke_plumes(plume_count, secondary_pops)
	_build_sparks(spark_count)
	if arc_count > 0:
		_build_reactor_arcs(arc_count)
	if not is_web:
		_build_light()

func _build_core_flash() -> void:
	_flash_node = MeshInstance3D.new()
	_flash_node.mesh = _sphere_mesh
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = _halo_shader
	_flash_mat.set_shader_parameter("glow_color", Vector3(1.0, 0.90, 0.62))
	_flash_mat.set_shader_parameter("emission_strength", 7.5)
	_flash_mat.set_shader_parameter("falloff_power", 2.8)
	_flash_mat.set_shader_parameter("max_alpha", 0.95)
	_flash_node.material_override = _flash_mat
	_flash_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_node.scale = Vector3(0.1, 0.1, 0.1)
	add_child(_flash_node)

func _build_shockwave(col: Color) -> void:
	_shock_node = MeshInstance3D.new()
	_shock_node.mesh = _quad_mesh
	_shock_mat = ShaderMaterial.new()
	_shock_mat.shader = _shock_shader
	_shock_mat.set_shader_parameter("progress", 0.0)
	_shock_mat.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
	_shock_mat.set_shader_parameter("hot_color", Vector3(1.0, 0.94, 0.78))
	_shock_mat.set_shader_parameter("intensity", 4.5)
	_shock_node.material_override = _shock_mat
	_shock_node.rotation = Vector3(randf_range(-0.65, 0.65), randf_range(-0.55, 0.55), randf_range(0.0, TAU))
	_shock_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shock_node.scale = Vector3(0.1, 0.1, 0.1)
	add_child(_shock_node)

func _build_fire_smoke_plumes(count: int, secondary_pops: int) -> void:
	# Primary billowing cluster: inner incandescent core + outer rolling fire-to-dark-smoke lobes
	for i in range(count):
		var is_core: bool = (i == 0)
		var mi := MeshInstance3D.new()
		mi.mesh = _sphere_mesh
		var mat := ShaderMaterial.new()
		mat.shader = _fire_shader
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("hot_strength", 4.6 if is_core else randf_range(2.8, 3.8))
		mat.set_shader_parameter("displace_amount", 0.32 if is_core else randf_range(0.38, 0.52))
		mat.set_shader_parameter("noise_scale", randf_range(2.2, 3.4))
		mat.set_shader_parameter("seed_offset", randf_range(0.0, 80.0))
		mat.set_shader_parameter("smoke_density", 0.52 if is_core else randf_range(0.76, 0.96))
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)

		var ang: float = (float(i) / float(maxi(1, count - 1))) * TAU + randf_range(-0.4, 0.4)
		var elev: float = randf_range(-0.7, 0.7)
		var dir := Vector3.ZERO if is_core else Vector3(cos(ang) * cos(elev), sin(elev), sin(ang) * cos(elev)).normalized()
		var delay: float = 0.0 if is_core else randf_range(0.02, 0.14)
		var dur: float = _total_duration * (0.68 if is_core else randf_range(0.75, 1.0))
		var max_r: float = _scale_mult * (randf_range(1.6, 2.2) if is_core else randf_range(1.35, 2.35))
		var vel: Vector3 = dir * _scale_mult * randf_range(2.2, 5.2)

		_plumes.append({
			"node": mi,
			"mat": mat,
			"delay": delay,
			"dur": dur,
			"start_pos": dir * _scale_mult * randf_range(0.15, 0.65),
			"vel": vel,
			"max_r": max_r,
			"spin": Vector3(randf_range(-1.4, 1.4), randf_range(-1.4, 1.4), randf_range(-1.4, 1.4)),
		})

	# Secondary fuel-cell / ammo pop micro-detonations (huge boost to believability!)
	for s in range(secondary_pops):
		var mi := MeshInstance3D.new()
		mi.mesh = _sphere_mesh
		var mat := ShaderMaterial.new()
		mat.shader = _fire_shader
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("hot_strength", 4.2)
		mat.set_shader_parameter("displace_amount", 0.44)
		mat.set_shader_parameter("noise_scale", 3.1)
		mat.set_shader_parameter("seed_offset", randf_range(10.0, 95.0))
		mat.set_shader_parameter("smoke_density", 0.82)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)

		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.7, 0.9), randf_range(-0.8, 0.8)).normalized()
		var delay: float = 0.18 + float(s) * randf_range(0.16, 0.28)
		_plumes.append({
			"node": mi,
			"mat": mat,
			"delay": delay,
			"dur": minf(_total_duration - delay, randf_range(0.85, 1.25)),
			"start_pos": dir * _scale_mult * randf_range(1.2, 2.8),
			"vel": dir * _scale_mult * randf_range(2.8, 5.5),
			"max_r": _scale_mult * randf_range(0.95, 1.55),
			"spin": Vector3(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0), randf_range(-2.0, 2.0)),
		})

func _build_sparks(count: int) -> void:
	_sparks_mm = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _spark_mesh
	mm.instance_count = count

	_sparks_mm.material_override = _spark_mat
	_sparks_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparks_mm.multimesh = mm
	add_child(_sparks_mm)

	for i in range(count):
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
		if dir.length_squared() < 0.01:
			dir = Vector3.UP
		var spd: float = randf_range(14.0, 48.0) * maxf(0.55, _scale_mult * 0.85)
		var life: float = randf_range(0.32, minf(1.35, _total_duration * 0.82))
		var delay: float = 0.0 if i < int(count * 0.75) else randf_range(0.10, 0.35)
		var length: float = randf_range(0.7, 2.4) * maxf(0.45, _scale_mult * 0.8)
		_spark_data.append({
			"pos": dir * randf_range(0.1, 0.8) * _scale_mult,
			"dir": dir,
			"speed": spd,
			"life": life,
			"delay": delay,
			"len": length,
		})
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3.ZERO))
		mm.set_instance_color(i, Color(0, 0, 0, 0))

func _build_reactor_arcs(count: int) -> void:
	_arcs_mm = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _arc_mesh
	mm.instance_count = count

	_arcs_mm.material_override = _arc_mat
	_arcs_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arcs_mm.multimesh = mm
	add_child(_arcs_mm)

	for i in range(count):
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.9, 0.9), randf_range(-1.0, 1.0)).normalized()
		_arc_data.append({
			"dir": dir,
			"delay": randf_range(0.0, 0.42),
			"life": randf_range(0.09, 0.22),
			"len": randf_range(2.2, 5.5) * _scale_mult,
			"off": dir * randf_range(0.3, 1.2) * _scale_mult,
		})
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3.ZERO))
		mm.set_instance_color(i, Color(0, 0, 0, 0))

func _build_light() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.22)
	_light.light_energy = _light_peak
	_light.omni_range = maxf(14.0, 28.0 * _scale_mult)
	add_child(_light)

func _process(delta: float) -> void:
	_age += delta
	position += _drift_vel * delta
	_drift_vel = _drift_vel.lerp(Vector3.ZERO, clampf(delta * 0.45, 0.0, 1.0))

	# 1) Blinding core ignition flash
	if _flash_node != null:
		if _age < _flash_dur:
			var ft: float = _age / _flash_dur
			var s: float = lerpf(0.4, _flash_max_s, pow(ft, 0.35))
			_flash_node.scale = Vector3(s, s, s)
			_flash_mat.set_shader_parameter("max_alpha", pow(1.0 - ft, 1.8) * 0.95)
		else:
			_flash_node.visible = false

	# 2) Feathered radial plasma shockwave disc
	if _shock_node != null:
		if _age < _shock_dur:
			var st: float = _age / _shock_dur
			var ss: float = lerpf(0.6, _shock_max_s, pow(st, 0.55))
			_shock_node.scale = Vector3(ss, ss, ss)
			_shock_mat.set_shader_parameter("progress", st)
		else:
			_shock_node.visible = false

	# 3) Dynamic flickering black-body firelight
	if _light != null:
		var lt: float = clampf(_age / maxf(0.1, _total_duration * 0.72), 0.0, 1.0)
		var flicker: float = 0.85 + 0.15 * sin(_age * 42.0)
		_light.light_energy = _light_peak * pow(1.0 - lt, 2.2) * flicker
		_light.light_color = Color(1.0, 0.88, 0.65).lerp(Color(1.0, 0.32, 0.05), clampf(lt * 2.2, 0.0, 1.0))

	# 4) Rolling vertex-displaced FBM fire-to-dark-smoke plumes
	for p: Dictionary in _plumes:
		var delay: float = float(p["delay"])
		var dur: float = float(p["dur"])
		var mi: MeshInstance3D = p["node"] as MeshInstance3D
		var mat: ShaderMaterial = p["mat"] as ShaderMaterial
		if _age < delay or _age >= delay + dur:
			mi.visible = false
			continue
		mi.visible = true
		var pt: float = (_age - delay) / maxf(0.05, dur)
		# Explosive rapid expansion then slow billowing deceleration (authentic blast physics!)
		var radius: float = float(p["max_r"]) * (0.20 + 0.80 * pow(pt, 0.38))
		mi.scale = Vector3(radius, radius, radius)
		var vel: Vector3 = p["vel"] as Vector3
		var drift_dist: float = (1.0 - pow(1.0 - pt, 2.2)) * 0.55
		mi.position = (p["start_pos"] as Vector3) + vel * drift_dist
		mi.rotation += (p["spin"] as Vector3) * delta
		mat.set_shader_parameter("progress", pt)

	# 5) GPU-instanced high-velocity blazing needle spark streaks
	if _sparks_mm != null:
		var mm: MultiMesh = _sparks_mm.multimesh
		for i in range(_spark_data.size()):
			var sd: Dictionary = _spark_data[i]
			var s_age: float = _age - float(sd["delay"])
			var life: float = float(sd["life"])
			if s_age < 0.0 or s_age >= life:
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3.ZERO))
				mm.set_instance_color(i, Color(0, 0, 0, 0))
				continue
			var st: float = s_age / life
			var dir: Vector3 = sd["dir"] as Vector3
			var spd: float = float(sd["speed"])
			# Decelerating streak trajectory
			var dist: float = spd * s_age * (1.0 - 0.32 * st)
			var cur_pos: Vector3 = (sd["pos"] as Vector3) + dir * dist
			var cur_len: float = float(sd["len"]) * (1.15 - 0.65 * st)
			var thick: float = lerpf(1.35, 0.45, st)
			var up_v: Vector3 = Vector3.UP if absf(dir.y) < 0.92 else Vector3.RIGHT
			var basis: Basis = Basis.looking_at(dir, up_v).scaled(Vector3(thick, thick, cur_len))
			mm.set_instance_transform(i, Transform3D(basis, cur_pos))
			# Cool from blazing white-gold -> bright orange -> deep ember red!
			var c_hot := Color(4.5, 3.8, 2.2, 1.0)
			var c_mid := Color(4.2, 1.4, 0.25, 0.95)
			var c_end := Color(2.4, 0.28, 0.04, 0.0)
			var col: Color = c_hot.lerp(c_mid, clampf(st * 2.0, 0.0, 1.0)) if st < 0.5 else c_mid.lerp(c_end, (st - 0.5) * 2.0)
			mm.set_instance_color(i, col)

	# 6) Crackling electric blue-white reactor discharge arcs
	if _arcs_mm != null:
		var amm: MultiMesh = _arcs_mm.multimesh
		for i in range(_arc_data.size()):
			var ad: Dictionary = _arc_data[i]
			var a_age: float = _age - float(ad["delay"])
			var life: float = float(ad["life"])
			if a_age < 0.0 or a_age >= life:
				amm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3.ZERO))
				amm.set_instance_color(i, Color(0, 0, 0, 0))
				continue
			var at: float = a_age / life
			var dir: Vector3 = ad["dir"] as Vector3
			var jitter_dir: Vector3 = (dir + Vector3(randf_range(-0.18, 0.18), randf_range(-0.18, 0.18), randf_range(-0.18, 0.18))).normalized()
			var up_v: Vector3 = Vector3.UP if absf(jitter_dir.y) < 0.92 else Vector3.RIGHT
			var cur_len: float = float(ad["len"]) * sin(PI * at)
			var basis: Basis = Basis.looking_at(jitter_dir, up_v).scaled(Vector3(1.2, 1.2, maxf(0.1, cur_len)))
			amm.set_instance_transform(i, Transform3D(basis, (ad["off"] as Vector3) + jitter_dir * cur_len * 0.5))
			amm.set_instance_color(i, Color(1.6, 3.2, 5.0, 1.0 - at))

	if _age >= _total_duration:
		queue_free()
