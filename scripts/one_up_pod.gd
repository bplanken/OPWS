class_name OneUpPod
extends Node3D

signal collected(world_pos: Vector3)

@export var approach_speed: float = 21.5
@export var collect_radius: float = 4.2
@export var magnet_radius: float = 11.5
@export var despawn_z: float = 18.0

var _player_ref: Node3D
var _visual_root: Node3D
var _ring_outer: Node3D
var _ring_inner: Node3D
var _label_1up: Label3D
var _age: float = 0.0
var _collected: bool = false

func setup(spawn_pos: Vector3, player: Node3D) -> void:
	# Always keep 1UP bonus inside the player's reachable flight envelope!
	position = Vector3(
		clampf(spawn_pos.x, -9.0, 9.0),
		clampf(spawn_pos.y, -3.0, 4.0),
		spawn_pos.z
	)
	_player_ref = player
	_build_visuals()

func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "OneUpVisual"
	add_child(_visual_root)

	# Miniature gleaming golden-trimmed player starfighter inside the 1UP beacon!
	var glb_res: PackedScene = load("res://starfighter.glb")
	if glb_res != null:
		var mini_ship: Node3D = glb_res.instantiate() as Node3D
		mini_ship.name = "MiniStarfighter1UP"
		mini_ship.scale = Vector3(0.165, 0.165, 0.165)
		# Pitch nose slightly upward so the sleek top-down silhouette reads clearly from chase cam
		mini_ship.rotation_degrees = Vector3(48.0, 0.0, 0.0)
		_visual_root.add_child(mini_ship)

		var gold_mat := StandardMaterial3D.new()
		gold_mat.albedo_color = Color(1.0, 0.80, 0.24)
		gold_mat.metallic = 0.86
		gold_mat.roughness = 0.22
		gold_mat.emission_enabled = true
		gold_mat.emission = Color(1.0, 0.72, 0.16)
		gold_mat.emission_energy_multiplier = 0.65

		for child in mini_ship.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			var nm: String = mi.name.to_lower()
			if "beam" in nm or "laser" in nm or "flame" in nm or "plume" in nm or "exhaust" in nm or "muzzle" in nm or "glow" in nm:
				mi.visible = false
			else:
				mi.material_override = gold_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Bold crisp billboarded "1UP" floating badge above the mini starfighter
	_label_1up = Label3D.new()
	_label_1up.name = "OneUpLabel"
	_label_1up.text = "1UP"
	_label_1up.font_size = 78
	_label_1up.pixel_size = 0.0145
	_label_1up.modulate = Color(1.0, 0.92, 0.34, 1.0)
	_label_1up.outline_modulate = Color(0.05, 0.14, 0.26, 1.0)
	_label_1up.outline_size = 20
	_label_1up.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_1up.shaded = false
	_label_1up.position = Vector3(0.0, 1.55, 0.0)
	add_child(_label_1up)

	# Dual counter-rotating gold & cyan holographic rings
	_ring_outer = Node3D.new()
	add_child(_ring_outer)
	var r1_mi := MeshInstance3D.new()
	var tor1 := TorusMesh.new()
	tor1.inner_radius = 1.38
	tor1.outer_radius = 1.48
	tor1.rings = 32
	tor1.ring_segments = 8
	var r1_mat := StandardMaterial3D.new()
	r1_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	r1_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r1_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	r1_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	r1_mat.albedo_color = Color(1.95, 1.48, 0.22, 0.72)
	r1_mi.mesh = tor1
	r1_mi.material_override = r1_mat
	r1_mi.rotation_degrees = Vector3(68.0, 0.0, 20.0)
	r1_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_outer.add_child(r1_mi)

	_ring_inner = Node3D.new()
	add_child(_ring_inner)
	var r2_mi := MeshInstance3D.new()
	var tor2 := TorusMesh.new()
	tor2.inner_radius = 1.14
	tor2.outer_radius = 1.21
	tor2.rings = 28
	tor2.ring_segments = 8
	var r2_mat := StandardMaterial3D.new()
	r2_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	r2_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r2_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	r2_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	r2_mat.albedo_color = Color(0.28, 1.65, 2.20, 0.65)
	r2_mi.mesh = tor2
	r2_mi.material_override = r2_mat
	r2_mi.rotation_degrees = Vector3(-52.0, 0.0, -28.0)
	r2_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_inner.add_child(r2_mi)

	# Subtle warm golden aura sphere (kept low so the mini ship & 1UP label stay razor sharp!)
	var aura_mi := MeshInstance3D.new()
	var aura_sph := SphereMesh.new()
	aura_sph.radius = 1.60
	aura_sph.height = 3.20
	aura_sph.radial_segments = 16
	aura_sph.rings = 10
	aura_mi.mesh = aura_sph
	aura_mi.material_override = VfxMatHelper._make_halo_mat(Color(1.0, 0.78, 0.22), 1.25, 3.8, 0.22)
	aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aura_mi)

	# Warm golden beacon light (skipped on WebGL2)
	if not OS.has_feature("web"):
		var glow_light := OmniLight3D.new()
		glow_light.light_color = Color(1.0, 0.82, 0.30)
		glow_light.light_energy = 3.6
		glow_light.omni_range = 11.0
		add_child(glow_light)

	# Area3D trigger backup
	var area := Area3D.new()
	area.name = "OneUpPodArea"
	area.monitoring = true
	area.monitorable = false
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.6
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
		_visual_root.rotation.y += delta * 2.4
		_visual_root.position.y = sin(_age * 4.2) * 0.20
	if _ring_outer != null:
		_ring_outer.rotation.y -= delta * 3.4
		_ring_outer.rotation.x += delta * 1.1
	if _ring_inner != null:
		_ring_inner.rotation.y += delta * 4.2
		_ring_inner.rotation.z -= delta * 1.6
	if _label_1up != null:
		_label_1up.position.y = 1.55 + sin(_age * 4.2) * 0.16
		var pulse: float = 1.0 + sin(_age * 7.5) * 0.06
		_label_1up.scale = Vector3(pulse, pulse, pulse)

	if is_instance_valid(_player_ref):
		var p_pos: Vector3 = _player_ref.global_position
		var dist: float = global_position.distance_to(p_pos)
		if dist <= collect_radius:
			_collect()
			return
		elif dist <= magnet_radius:
			var pull_t: float = clampf(1.0 - (dist / magnet_radius), 0.0, 1.0)
			position = position.lerp(p_pos, clampf(delta * (5.0 + pull_t * 11.0), 0.0, 1.0))

	if position.z >= despawn_z:
		queue_free()

func _collect() -> void:
	if _collected:
		return
	_collected = true
	collected.emit(global_position)
	queue_free()
