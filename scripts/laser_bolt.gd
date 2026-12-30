class_name LaserBolt
extends Area3D

signal enemy_hit(target: Node, hit_pos: Vector3)

@export var speed: float = 165.0
@export var damage: int = 45
@export var is_enemy: bool = false
@export var lifetime: float = 2.8

var projectile_style: String = "standard" # standard | minigun_tracer | boss_red_orb | boss_green_bolt | mantis_ew_bolt | boss_white_beam | boss_pink_circle
var direction: Vector3 = Vector3.FORWARD
var _age: float = 0.0
var _hit_done: bool = false
var _spin_node: Node3D = null

static var _bolt_cache: Dictionary = {}

func setup(start_pos: Vector3, dir: Vector3, enemy_bolt: bool, dmg: int, bolt_speed: float, style: String = "standard") -> void:
	is_enemy = enemy_bolt
	damage = dmg
	speed = bolt_speed
	projectile_style = style
	direction = dir.normalized()
	global_position = start_pos
	if style == "boss_red_orb" or style == "boss_pink_circle":
		lifetime = 4.2
	elif style == "boss_white_beam":
		lifetime = 3.2
	if direction.length_squared() > 0.001:
		look_at(start_pos + direction, Vector3.UP)
	_build_visuals()

func _ready() -> void:
	monitoring = true
	monitorable = false
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)

func _build_visuals() -> void:
	if projectile_style == "boss_red_orb":
		_build_boss_red_orb()
		return
	if projectile_style == "boss_pink_circle":
		_build_boss_pink_circle()
		return

	var cache_key: String = "%s_%s" % [projectile_style, "e" if is_enemy else "p"]
	var cached: Dictionary = _bolt_cache.get(cache_key, {})
	if cached.is_empty():
		var cap := CapsuleShape3D.new()
		if projectile_style == "boss_white_beam":
			cap.radius = 0.72
			cap.height = 11.5
		elif projectile_style == "boss_green_bolt":
			cap.radius = 0.68
			cap.height = 5.4
		elif projectile_style == "minigun_tracer":
			cap.radius = 0.46
			cap.height = 4.4
		else:
			cap.radius = 0.55 if not is_enemy else 0.65
			cap.height = 4.6 if not is_enemy else 4.0

		var core_col: Color
		var glow_col: Color
		var bolt_len: float
		var core_r: float = 0.085
		var glow_r: float = 0.28
		if projectile_style == "boss_white_beam":
			core_col = Color(1.0, 1.0, 1.0)
			glow_col = Color(0.84, 0.94, 1.0)
			bolt_len = 9.8
			core_r = 0.088
			glow_r = 0.22
		elif projectile_style == "boss_green_bolt":
			core_col = Color(0.84, 1.0, 0.72)
			glow_col = Color(0.08, 1.0, 0.22)
			bolt_len = 6.4
			core_r = 0.115
			glow_r = 0.34
		elif projectile_style == "mantis_ew_bolt":
			core_col = Color(0.96, 0.86, 1.0)
			glow_col = Color(0.76, 0.16, 1.0)
			bolt_len = 6.2
			core_r = 0.105
			glow_r = 0.34
		elif projectile_style == "minigun_tracer":
			core_col = Color(1.0, 0.94, 0.68)
			glow_col = Color(1.0, 0.48, 0.06)
			bolt_len = 1.35
			core_r = 0.020
			glow_r = 0.044
		elif is_enemy:
			core_col = Color(1.0, 0.90, 0.72)
			glow_col = Color(1.0, 0.14, 0.03)
			bolt_len = 4.8
		else:
			core_col = Color(0.85, 0.98, 1.0)
			glow_col = Color(0.14, 0.68, 1.0)
			bolt_len = 5.8

		var is_web_bolt: bool = OS.has_feature("web")
		var segs: int = 6 if is_web_bolt else 10
		var core_cyl := CylinderMesh.new()
		core_cyl.top_radius = core_r
		core_cyl.bottom_radius = core_r
		core_cyl.height = bolt_len
		core_cyl.radial_segments = segs
		var core_mult: float = 2.2 if is_web_bolt else (2.6 if projectile_style == "minigun_tracer" else (3.1 if projectile_style == "boss_white_beam" else 5.0))
		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color = Color(core_col.r * core_mult, core_col.g * core_mult, core_col.b * core_mult, 1.0)
		core_cyl.material = core_mat

		var glow_cyl := CylinderMesh.new()
		glow_cyl.top_radius = glow_r
		glow_cyl.bottom_radius = glow_r
		glow_cyl.height = bolt_len * 1.12
		glow_cyl.radial_segments = segs
		var glow_mult: float = (1.35 if projectile_style != "boss_white_beam" else 1.55) if is_web_bolt else (1.65 if projectile_style == "minigun_tracer" else (1.9 if projectile_style == "boss_white_beam" else 3.8))
		var glow_alpha: float = (0.64 if projectile_style != "boss_white_beam" else 0.45) if is_web_bolt else (0.42 if projectile_style == "minigun_tracer" else (0.36 if projectile_style == "boss_white_beam" else 0.54))
		var glow_mat := StandardMaterial3D.new()
		glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		glow_mat.albedo_color = Color(glow_col.r * glow_mult, glow_col.g * glow_mult, glow_col.b * glow_mult, glow_alpha)
		glow_cyl.material = glow_mat

		var tip_sph: SphereMesh = null
		if projectile_style == "boss_white_beam":
			tip_sph = SphereMesh.new()
			tip_sph.radius = 0.24
			tip_sph.height = 0.48
			tip_sph.radial_segments = 8 if OS.has_feature("web") else 12
			tip_sph.rings = 6 if OS.has_feature("web") else 8
			var tip_mat := StandardMaterial3D.new()
			tip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			tip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			tip_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			tip_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			tip_mat.albedo_color = Color(2.8, 3.0, 3.3, 0.72)
			tip_sph.material = tip_mat

		cached = {
			"cap": cap,
			"core_cyl": core_cyl,
			"glow_cyl": glow_cyl,
			"tip_sph": tip_sph,
			"bolt_len": bolt_len,
		}
		_bolt_cache[cache_key] = cached

	var col := CollisionShape3D.new()
	col.shape = cached["cap"]
	col.rotation_degrees.x = 90.0
	add_child(col)

	var core_mi := MeshInstance3D.new()
	core_mi.mesh = cached["core_cyl"]
	core_mi.rotation_degrees.x = 90.0
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core_mi)

	var glow_mi := MeshInstance3D.new()
	glow_mi.mesh = cached["glow_cyl"]
	glow_mi.rotation_degrees.x = 90.0
	glow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow_mi)

	if cached["tip_sph"] != null:
		var tip_mi := MeshInstance3D.new()
		tip_mi.mesh = cached["tip_sph"]
		tip_mi.position = Vector3(0.0, 0.0, -float(cached["bolt_len"]) * 0.46)
		tip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tip_mi)

func _build_boss_pink_circle() -> void:
	# Razor-sharp spinning neon-pink laser beam circle projectile matching Astraea's Anim_02_Shoot_Pink_Circles!
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.25
	col.shape = sph
	add_child(col)

	_spin_node = Node3D.new()
	add_child(_spin_node)

	# Outer vivid neon-pink laser ring (sleek hollow ring silhouette, no over-bloom fill!)
	var outer_mi := MeshInstance3D.new()
	var outer_torus := TorusMesh.new()
	outer_torus.inner_radius = 1.08
	outer_torus.outer_radius = 1.24
	outer_torus.rings = 32
	outer_torus.ring_segments = 10
	var outer_mat := StandardMaterial3D.new()
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.albedo_color = Color(2.8, 0.12, 1.55, 1.0)
	outer_torus.material = outer_mat
	outer_mi.mesh = outer_torus
	outer_mi.rotation_degrees.x = 90.0
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin_node.add_child(outer_mi)

	# Crisp pink-white inner laser core filament
	var core_mi := MeshInstance3D.new()
	var core_torus := TorusMesh.new()
	core_torus.inner_radius = 1.13
	core_torus.outer_radius = 1.19
	core_torus.rings = 32
	core_torus.ring_segments = 8
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(3.4, 1.65, 2.95, 1.0)
	core_torus.material = core_mat
	core_mi.mesh = core_torus
	core_mi.rotation_degrees.x = 90.0
	core_mi.position.z = -0.05
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin_node.add_child(core_mi)

	# Concentric inner resonance laser ring
	var inner_mi := MeshInstance3D.new()
	var inner_torus := TorusMesh.new()
	inner_torus.inner_radius = 0.56
	inner_torus.outer_radius = 0.63
	inner_torus.rings = 24
	inner_torus.ring_segments = 8
	var inner_mat := StandardMaterial3D.new()
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.albedo_color = Color(2.5, 0.10, 1.45, 1.0)
	inner_torus.material = inner_mat
	inner_mi.mesh = inner_torus
	inner_mi.rotation_degrees.x = 90.0
	inner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin_node.add_child(inner_mi)

	# 4 crisp radial glowing laser energy spokes so the rapid spin reads sharply in flight
	for k in range(4):
		var spoke_mi := MeshInstance3D.new()
		var scyl := CylinderMesh.new()
		scyl.top_radius = 0.036
		scyl.bottom_radius = 0.036
		scyl.height = 0.54
		scyl.radial_segments = 8
		scyl.material = core_mat
		spoke_mi.mesh = scyl
		var ang: float = float(k) * (PI * 0.5)
		spoke_mi.position = Vector3(cos(ang) * 0.88, sin(ang) * 0.88, 0.0)
		spoke_mi.rotation.z = ang + PI * 0.5
		spoke_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_spin_node.add_child(spoke_mi)

	# Subtle additive magenta laser aura halo ring
	var aura_mi := MeshInstance3D.new()
	var aura_torus := TorusMesh.new()
	aura_torus.inner_radius = 0.98
	aura_torus.outer_radius = 1.38
	aura_torus.rings = 24
	aura_torus.ring_segments = 8
	var aura_mat := StandardMaterial3D.new()
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	aura_mat.albedo_color = Color(2.4, 0.08, 1.45, 0.22)
	aura_torus.material = aura_mat
	aura_mi.mesh = aura_torus
	aura_mi.rotation_degrees.x = 90.0
	aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin_node.add_child(aura_mi)

func _build_boss_red_orb() -> void:
	# Menacing large crimson glowing plasma orb matching Blender's Anim_01_Shoot_Red_Orbs!
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.10
	col.shape = sph
	add_child(col)

	_spin_node = Node3D.new()
	add_child(_spin_node)

	# Hot crimson-white inner sphere
	var core_mi := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.56
	core_mesh.height = 1.12
	core_mesh.radial_segments = 16
	core_mesh.rings = 10
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(4.8, 1.35, 0.55, 1.0)
	core_mesh.material = core_mat
	core_mi.mesh = core_mesh
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin_node.add_child(core_mi)

	# Outer blazing volumetric crimson plasma aura
	var aura_mi := MeshInstance3D.new()
	var aura_mesh := SphereMesh.new()
	aura_mesh.radius = 1.08
	aura_mesh.height = 2.16
	aura_mesh.radial_segments = 16
	aura_mesh.rings = 10
	var aura_mat := StandardMaterial3D.new()
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	aura_mat.albedo_color = Color(4.2, 0.25, 0.08, 0.48)
	aura_mesh.material = aura_mat
	aura_mi.mesh = aura_mesh
	aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin_node.add_child(aura_mi)

	# Spinning crimson plasma energy torus ring around orb
	var ring_mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.02
	torus.outer_radius = 1.24
	torus.rings = 18
	torus.ring_segments = 8
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ring_mat.albedo_color = Color(4.5, 0.42, 0.14, 0.72)
	torus.material = ring_mat
	ring_mi.mesh = torus
	ring_mi.rotation_degrees = Vector3(32.0, 22.0, 0.0)
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin_node.add_child(ring_mi)

func _physics_process(delta: float) -> void:
	if _hit_done:
		return
	global_position += direction * speed * delta
	if _spin_node != null:
		if projectile_style == "boss_pink_circle":
			_spin_node.rotation.z += delta * 11.5
			var pulse_p: float = 1.0 + sin(_age * 18.0) * 0.07
			_spin_node.scale = Vector3(pulse_p, pulse_p, pulse_p)
		else:
			_spin_node.rotation.y += delta * 7.5
			_spin_node.rotation.x += delta * 4.2
			var pulse: float = 1.0 + sin(_age * 16.0) * 0.08
			_spin_node.scale = Vector3(pulse, pulse, pulse)
	_age += delta
	if _age >= lifetime or global_position.z < -230.0 or global_position.z > 35.0:
		queue_free()

func _on_area_entered(other: Area3D) -> void:
	_try_hit(other)

func _on_body_entered(body: Node3D) -> void:
	_try_hit(body)

func _try_hit(node: Node) -> void:
	if _hit_done or node == null:
		return
	var target := node
	if not target.has_method("apply_damage") and target.get_parent() != null and target.get_parent().has_method("apply_damage"):
		target = target.get_parent()
	if not target.has_method("apply_damage"):
		return
	if is_enemy and target.is_in_group("player"):
		_hit_done = true
		target.call("apply_damage", damage, global_position)
		queue_free()
	elif (not is_enemy) and target.is_in_group("enemies"):
		_hit_done = true
		enemy_hit.emit(target, global_position)
		target.call("apply_damage", damage, global_position)
		queue_free()
