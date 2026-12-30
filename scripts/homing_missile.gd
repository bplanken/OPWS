class_name HomingMissile
extends Node3D

signal missile_hit(target: Node, hit_pos: Vector3, is_boss: bool)

@export var speed: float = 118.0
@export var turn_rate: float = 6.8
@export var enemy_damage: int = 260
@export var boss_hit_value: int = 10
@export var lifetime: float = 4.2

var _enemies_root: Node3D
var _target: Node3D = null
var _vel: Vector3 = Vector3.FORWARD * 80.0
var _age: float = 0.0
var _hit_done: bool = false
var _trail_puffs: Array[Dictionary] = []
var _trail_timer: float = 0.0
var _trail_idx: int = 0

static var _puff_mesh: SphereMesh = null

static func _ensure_meshes() -> void:
	if _puff_mesh == null:
		_puff_mesh = SphereMesh.new()
		_puff_mesh.radius = 0.28
		_puff_mesh.height = 0.56
		_puff_mesh.radial_segments = 10
		_puff_mesh.rings = 6

func setup(start_pos: Vector3, launch_dir: Vector3, enemies_root: Node3D, initial_target: Node3D = null) -> void:
	_ensure_meshes()
	global_position = start_pos
	_enemies_root = enemies_root
	_target = initial_target
	_vel = launch_dir.normalized() * (speed * 0.72)
	if _vel.length_squared() > 0.01:
		look_at(global_position + _vel, Vector3.UP)
	_build_visuals()

func _build_visuals() -> void:
	# Sleek metallic-white photon torpedo body
	var body_mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.13
	cyl.bottom_radius = 0.18
	cyl.height = 1.65
	cyl.radial_segments = 10
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.86, 0.92, 0.98)
	bmat.metallic = 0.78
	bmat.roughness = 0.24
	body_mi.mesh = cyl
	body_mi.material_override = bmat
	body_mi.rotation_degrees.x = 90.0
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body_mi)

	# Glowing cyan-gold warhead tip
	var tip_mi := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.14
	cone.height = 0.52
	cone.radial_segments = 10
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.albedo_color = Color(2.4, 3.6, 4.6, 1.0)
	tip_mi.mesh = cone
	tip_mi.material_override = tmat
	tip_mi.rotation_degrees.x = -90.0
	tip_mi.position = Vector3(0.0, 0.0, -1.04)
	tip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tip_mi)

	# Blazing amber-cyan thruster exhaust core
	var flame_mi := MeshInstance3D.new()
	var fmesh := SphereMesh.new()
	fmesh.radius = 0.34
	fmesh.height = 0.95
	flame_mi.mesh = fmesh
	flame_mi.rotation_degrees.x = 90.0
	flame_mi.position = Vector3(0.0, 0.0, 1.05)
	flame_mi.material_override = VfxMatHelper._make_halo_mat(Color(1.0, 0.72, 0.22), 4.2, 2.2, 0.90)
	flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame_mi)

	# Pooled curved plasma/smoke contrail puffs (world-space via top_level!)
	for i: int in range(8):
		var p := MeshInstance3D.new()
		p.mesh = _puff_mesh
		p.top_level = true
		p.visible = false
		var pmat := StandardMaterial3D.new()
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		pmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		pmat.albedo_color = Color(0.55, 1.85, 2.6, 0.72)
		p.material_override = pmat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_trail_puffs.append({
			"node": p,
			"mat": pmat,
			"age": 99.0,
			"life": 0.32,
		})

func _acquire_target() -> Node3D:
	if not is_instance_valid(_enemies_root):
		return null
	var best: Node3D = null
	var best_score: float = 999999.0
	for child in _enemies_root.get_children():
		if child is Node3D and child.is_in_group("enemies"):
			var ep: Vector3 = (child as Node3D).global_position
			if ep.z < 4.0:
				var d: float = global_position.distance_to(ep)
				if d < best_score:
					best_score = d
					best = child as Node3D
	return best

func _process(delta: float) -> void:
	if _hit_done:
		return
	_age += delta
	if _age >= lifetime or global_position.z < -230.0 or global_position.z > 40.0:
		queue_free()
		return

	# Re-acquire live enemy if current target died
	if not is_instance_valid(_target) or not _target.is_in_group("enemies"):
		_target = _acquire_target()

	# Smooth curved arc during first 0.16s, then aggressive lock-on homing!
	var cur_speed: float = lerpf(speed * 0.72, speed * 1.18, clampf(_age / 0.45, 0.0, 1.0))
	var cur_dir: Vector3 = _vel.normalized()
	if is_instance_valid(_target) and _age >= 0.12:
		var aim_pos: Vector3 = _target.global_position
		if _target.is_in_group("boss"):
			aim_pos += Vector3(0.0, 0.4, 2.0)
		var desired_dir: Vector3 = (aim_pos - global_position).normalized()
		var steer_strength: float = turn_rate * (1.0 + clampf(_age * 1.4, 0.0, 2.5))
		cur_dir = cur_dir.lerp(desired_dir, clampf(delta * steer_strength, 0.0, 1.0)).normalized()
	elif _age >= 0.18:
		cur_dir = cur_dir.lerp(Vector3.FORWARD, clampf(delta * 2.5, 0.0, 1.0)).normalized()

	_vel = cur_dir * cur_speed
	global_position += _vel * delta
	if cur_dir.length_squared() > 0.001:
		look_at(global_position + cur_dir, Vector3.UP)

	# Update curved contrail puffs
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.032
		var pd: Dictionary = _trail_puffs[_trail_idx]
		_trail_idx = (_trail_idx + 1) % _trail_puffs.size()
		var pnode: MeshInstance3D = pd["node"] as MeshInstance3D
		pnode.global_position = global_position - cur_dir * 0.85
		pnode.visible = true
		pd["age"] = 0.0

	for pd: Dictionary in _trail_puffs:
		var pa: float = float(pd["age"])
		var pl: float = float(pd["life"])
		var pnode: MeshInstance3D = pd["node"] as MeshInstance3D
		if pa >= pl:
			pnode.visible = false
			continue
		pa += delta
		pd["age"] = pa
		var t: float = clampf(pa / pl, 0.0, 1.0)
		var sc: float = lerpf(0.75, 2.4, t)
		pnode.scale = Vector3(sc, sc, sc)
		var pmat: StandardMaterial3D = pd["mat"] as StandardMaterial3D
		var c := Color(1.0, 0.80, 0.34).lerp(Color(0.24, 0.72, 1.0), clampf(t * 1.6, 0.0, 1.0))
		pmat.albedo_color = Color(c.r * 2.2, c.g * 2.2, c.b * 2.2, (1.0 - t) * 0.65)

	# Reliable proximity hit check against all live enemies & boss!
	if is_instance_valid(_enemies_root):
		for child in _enemies_root.get_children():
			if child is Node3D and child.is_in_group("enemies"):
				var is_boss: bool = child.is_in_group("boss")
				var hit_r: float = 9.5 if is_boss else 4.2
				if global_position.distance_to((child as Node3D).global_position) <= hit_r:
					_detonate_on(child as Node3D, is_boss)
					return

func _detonate_on(target: Node3D, is_boss: bool) -> void:
	if _hit_done:
		return
	_hit_done = true
	var hit_pos: Vector3 = global_position
	var fx_parent: Node3D = get_parent() as Node3D
	if fx_parent != null:
		RealisticExplosion.spawn(fx_parent, hit_pos, "enemy" if is_boss else "impact", Vector3.ZERO)
	missile_hit.emit(target, hit_pos, is_boss)
	if is_boss and target.has_method("apply_missile_hit"):
		target.call("apply_missile_hit", boss_hit_value, hit_pos)
	elif target.has_method("apply_damage"):
		target.call("apply_damage", enemy_damage, hit_pos)
	queue_free()
