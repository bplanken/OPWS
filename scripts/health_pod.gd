class_name HealthPod
extends Node3D

signal collected(world_pos: Vector3)

@export var approach_speed: float = 24.0
@export var collect_radius: float = 3.6
@export var magnet_radius: float = 6.8
@export var despawn_z: float = 18.0

var _player_ref: Node3D
var _visual_root: Node3D
var _ring_node: Node3D
var _age: float = 0.0
var _collected: bool = false
var _base_y: float = 0.0

func setup(spawn_pos: Vector3, player: Node3D) -> void:
	# Keep spawned pod inside the player's reachable flight envelope so it can always be caught!
	position = Vector3(
		clampf(spawn_pos.x, -9.2, 9.2),
		clampf(spawn_pos.y, -3.2, 4.2),
		spawn_pos.z
	)
	_base_y = position.y
	_player_ref = player
	_build_visuals()

func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "HealthPodVisual"
	add_child(_visual_root)

	# Metallic titanium-silver armored endcaps with crisp beveled silhouette
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.30, 0.36, 0.44)
	cap_mat.metallic = 0.78
	cap_mat.roughness = 0.28

	for sign_y: float in [-1.0, 1.0]:
		var cap_mi := MeshInstance3D.new()
		var cap_cyl := CylinderMesh.new()
		cap_cyl.top_radius = 0.56 if sign_y > 0.0 else 0.78
		cap_cyl.bottom_radius = 0.78 if sign_y > 0.0 else 0.56
		cap_cyl.height = 0.36
		cap_cyl.radial_segments = 8
		cap_mi.mesh = cap_cyl
		cap_mi.material_override = cap_mat
		cap_mi.position = Vector3(0.0, sign_y * 0.76, 0.0)
		_visual_root.add_child(cap_mi)

	# Rich emerald-green bio-nanite core capsule (balanced glow so the '+' cross stays razor-sharp!)
	var core_mi := MeshInstance3D.new()
	var core_cyl := CylinderMesh.new()
	core_cyl.top_radius = 0.64
	core_cyl.bottom_radius = 0.64
	core_cyl.height = 1.18
	core_cyl.radial_segments = 12
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.04, 0.32, 0.14)
	core_mat.roughness = 0.18
	core_mat.metallic = 0.15
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.08, 0.88, 0.34)
	core_mat.emission_energy_multiplier = 1.15
	core_mi.mesh = core_cyl
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(core_mi)

	# Crisp bright white-mint 3D Medical Cross (+) emblems mounted on all 4 sides of the canister!
	var cross_mat := StandardMaterial3D.new()
	cross_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cross_mat.albedo_color = Color(1.45, 1.72, 1.50, 1.0)

	var v_bar := BoxMesh.new()
	v_bar.size = Vector3(0.24, 0.86, 0.08)
	var h_bar := BoxMesh.new()
	h_bar.size = Vector3(0.86, 0.24, 0.08)

	for side_i: int in range(4):
		var cross_holder := Node3D.new()
		cross_holder.rotation.y = float(side_i) * PI * 0.5
		_visual_root.add_child(cross_holder)

		var cv := MeshInstance3D.new()
		cv.mesh = v_bar
		cv.material_override = cross_mat
		cv.position = Vector3(0.0, 0.0, 0.66)
		cv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cross_holder.add_child(cv)

		var ch := MeshInstance3D.new()
		ch.mesh = h_bar
		ch.material_override = cross_mat
		ch.position = Vector3(0.0, 0.0, 0.66)
		ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cross_holder.add_child(ch)

	# Sleek rotating emerald holographic beacon ring + subtle soft outer aura!
	_ring_node = Node3D.new()
	add_child(_ring_node)

	var ring_mi := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.24
	tor.outer_radius = 1.33
	tor.rings = 28
	tor.ring_segments = 8
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ring_mat.albedo_color = Color(0.16, 1.75, 0.62, 0.62)
	ring_mi.mesh = tor
	ring_mi.material_override = ring_mat
	ring_mi.rotation_degrees = Vector3(68.0, 0.0, 22.0)
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_node.add_child(ring_mi)

	var aura_mi := MeshInstance3D.new()
	var aura_sph := SphereMesh.new()
	aura_sph.radius = 1.48
	aura_sph.height = 2.96
	aura_sph.radial_segments = 16
	aura_sph.rings = 10
	aura_mi.mesh = aura_sph
	aura_mi.material_override = VfxMatHelper._make_halo_mat(Color(0.10, 0.92, 0.38), 1.35, 3.8, 0.24)
	aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aura_mi)

	# Emerald beacon light (casts green glint on nearby hull without washing out the pod; skipped on WebGL2)
	if not OS.has_feature("web"):
		var glow_light := OmniLight3D.new()
		glow_light.light_color = Color(0.18, 1.0, 0.46)
		glow_light.light_energy = 3.2
		glow_light.omni_range = 10.0
		add_child(glow_light)

	# Area3D trigger backup
	var area := Area3D.new()
	area.name = "HealthPodArea"
	area.monitoring = true
	area.monitorable = false
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.4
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

	# Approach steadily along +Z toward player at a catchable speed
	position.z += approach_speed * delta

	# Spin capsule & counter-rotate holo ring with lively bobbing
	if _visual_root != null:
		_visual_root.rotation.y += delta * 2.6
		_visual_root.rotation.z = sin(_age * 3.2) * 0.16
		_visual_root.position.y = sin(_age * 4.5) * 0.22
	if _ring_node != null:
		_ring_node.rotation.y -= delta * 3.8
		_ring_node.rotation.x += delta * 1.4

	# Gentle magnetic tractor pull + crisp proximity pickup when near player's starfighter
	if is_instance_valid(_player_ref):
		var p_pos: Vector3 = _player_ref.global_position
		var dist: float = global_position.distance_to(p_pos)
		if dist <= collect_radius:
			_collect()
			return
		elif dist <= magnet_radius:
			var pull_t: float = clampf(1.0 - (dist / magnet_radius), 0.0, 1.0)
			position = position.lerp(p_pos, clampf(delta * (4.5 + pull_t * 10.0), 0.0, 1.0))

	if position.z >= despawn_z:
		queue_free()

func _collect() -> void:
	if _collected:
		return
	_collected = true
	collected.emit(global_position)
	queue_free()
