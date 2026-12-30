class_name PowerupPod
extends Node3D

signal collected(powerup_type: String, world_pos: Vector3)

@export var approach_speed: float = 23.0
@export var collect_radius: float = 3.7
@export var magnet_radius: float = 7.2
@export var despawn_z: float = 18.0

var powerup_type: String = "rapid_fire" # "rapid_fire" | "shield_boost"
var _player_ref: Node3D
var _visual_root: Node3D
var _ring_node: Node3D
var _label: Label3D
var _age: float = 0.0
var _collected: bool = false

func setup(spawn_pos: Vector3, player: Node3D, p_type: String = "rapid_fire") -> void:
	powerup_type = p_type
	position = Vector3(
		clampf(spawn_pos.x, -9.0, 9.0),
		clampf(spawn_pos.y, -3.0, 4.0),
		spawn_pos.z
	)
	_player_ref = player
	_build_visuals()

func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "PowerupVisual"
	add_child(_visual_root)

	var is_rapid: bool = (powerup_type == "rapid_fire")
	var accent_col: Color = Color(0.16, 0.88, 1.0) if is_rapid else Color(0.56, 0.36, 1.0)
	var badge_txt: String = "OVERCLOCK" if is_rapid else "SHIELD+"

	# Armored dark titanium endcaps
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.26, 0.32, 0.40)
	cap_mat.metallic = 0.82
	cap_mat.roughness = 0.26

	for sign_y: float in [-1.0, 1.0]:
		var cap_mi := MeshInstance3D.new()
		var cap_cyl := CylinderMesh.new()
		cap_cyl.top_radius = 0.52 if sign_y > 0.0 else 0.74
		cap_cyl.bottom_radius = 0.74 if sign_y > 0.0 else 0.52
		cap_cyl.height = 0.32
		cap_cyl.radial_segments = 6
		cap_mi.mesh = cap_cyl
		cap_mi.material_override = cap_mat
		cap_mi.position = Vector3(0.0, sign_y * 0.74, 0.0)
		_visual_root.add_child(cap_mi)

	# Glowing energy crystal core
	var core_mi := MeshInstance3D.new()
	var core_cyl := CylinderMesh.new()
	core_cyl.top_radius = 0.58
	core_cyl.bottom_radius = 0.58
	core_cyl.height = 1.16
	core_cyl.radial_segments = 6
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = accent_col * 0.45
	core_mat.metallic = 0.22
	core_mat.roughness = 0.16
	core_mat.emission_enabled = true
	core_mat.emission = accent_col
	core_mat.emission_energy_multiplier = 1.35
	core_mi.mesh = core_cyl
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(core_mi)

	# Glowing chevron / diamond emblem bars on all 4 sides
	var emb_mat := StandardMaterial3D.new()
	emb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emb_mat.albedo_color = Color(1.45, 1.80, 2.0, 1.0) if is_rapid else Color(1.65, 1.45, 2.1, 1.0)
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.22, 0.78, 0.08) if is_rapid else Vector3(0.62, 0.62, 0.08)
	for side_i: int in range(4):
		var h := Node3D.new()
		h.rotation.y = float(side_i) * PI * 0.5
		_visual_root.add_child(h)
		var b := MeshInstance3D.new()
		b.mesh = bar_mesh
		b.material_override = emb_mat
		b.position = Vector3(0.0, 0.0, 0.62)
		if is_rapid:
			b.rotation_degrees.z = -24.0
		else:
			b.rotation_degrees.z = 45.0
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.add_child(b)

	# Crisp floating billboard badge
	_label = Label3D.new()
	_label.text = badge_txt
	_label.font_size = 54
	_label.pixel_size = 0.0135
	_label.modulate = Color(0.58, 0.96, 1.0, 1.0) if is_rapid else Color(0.78, 0.66, 1.0, 1.0)
	_label.outline_modulate = Color(0.04, 0.10, 0.22, 1.0)
	_label.outline_size = 16
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.shaded = false
	_label.position = Vector3(0.0, 1.48, 0.0)
	add_child(_label)

	# Rotating holographic ring
	_ring_node = Node3D.new()
	add_child(_ring_node)
	var ring_mi := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.22
	tor.outer_radius = 1.31
	tor.rings = 28
	tor.ring_segments = 8
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ring_mat.albedo_color = Color(accent_col.r * 1.9, accent_col.g * 1.9, accent_col.b * 1.9, 0.66)
	ring_mi.mesh = tor
	ring_mi.material_override = ring_mat
	ring_mi.rotation_degrees = Vector3(64.0, 0.0, -24.0)
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_node.add_child(ring_mi)

	# Soft halo + beacon light
	var aura_mi := MeshInstance3D.new()
	var aura_sph := SphereMesh.new()
	aura_sph.radius = 1.46
	aura_sph.height = 2.92
	aura_sph.radial_segments = 14
	aura_sph.rings = 8
	aura_mi.mesh = aura_sph
	aura_mi.material_override = VfxMatHelper._make_halo_mat(accent_col, 1.35, 3.8, 0.22)
	aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aura_mi)

	if not OS.has_feature("web"):
		var glow_light := OmniLight3D.new()
		glow_light.light_color = accent_col
		glow_light.light_energy = 3.2
		glow_light.omni_range = 10.0
		add_child(glow_light)

	var area := Area3D.new()
	area.name = "PowerupArea"
	area.monitoring = true
	area.monitorable = false
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.5
	col.shape = sph
	area.add_child(col)
	area.area_entered.connect(_on_area_entered)
	add_child(area)

func _on_area_entered(other: Area3D) -> void:
	if _collected or other == null:
		return
	if other.is_in_group("player") or (other.get_parent() != null and other.get_parent().is_in_group("player")):
		_collect()

func _process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	position.z += approach_speed * delta

	if _visual_root != null:
		_visual_root.rotation.y += delta * 2.8
		_visual_root.rotation.z = sin(_age * 3.6) * 0.16
		_visual_root.position.y = sin(_age * 4.4) * 0.20
	if _ring_node != null:
		_ring_node.rotation.y -= delta * 3.8
		_ring_node.rotation.x += delta * 1.5
	if _label != null:
		_label.position.y = 1.48 + sin(_age * 4.4) * 0.15

	if is_instance_valid(_player_ref):
		var p_pos: Vector3 = _player_ref.global_position
		var dist: float = global_position.distance_to(p_pos)
		if dist <= collect_radius:
			_collect()
			return
		elif dist <= magnet_radius:
			var pull_t: float = clampf(1.0 - (dist / magnet_radius), 0.0, 1.0)
			position = position.lerp(p_pos, clampf(delta * (4.8 + pull_t * 10.5), 0.0, 1.0))

	if position.z >= despawn_z:
		queue_free()

func _collect() -> void:
	if _collected:
		return
	_collected = true
	collected.emit(powerup_type, global_position)
	queue_free()
