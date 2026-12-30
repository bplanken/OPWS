class_name CannonPod
extends Node3D

signal collected(cannon_id: String, world_pos: Vector3)

@export var approach_speed: float = 21.0
@export var collect_radius: float = 4.1
@export var magnet_radius: float = 8.6
@export var despawn_z: float = 20.0

var cannon_id: String = "pink_beam"
var _player_ref: Node3D
var _visual_root: Node3D
var _ring_a: Node3D
var _ring_b: Node3D
var _label: Label3D
var _age: float = 0.0
var _collected: bool = false

func setup(spawn_pos: Vector3, player: Node3D, c_id: String = "pink_beam") -> void:
	cannon_id = c_id
	position = Vector3(
		clampf(spawn_pos.x, -8.5, 8.5),
		clampf(spawn_pos.y, -2.6, 3.8),
		spawn_pos.z
	)
	_player_ref = player
	_build_visuals()

func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "CannonPodVisual"
	add_child(_visual_root)

	var is_minigun: bool = (cannon_id == "minigun")
	var is_photon: bool = (cannon_id == "photon_mkv")
	var accent_bright: Color = Color(1.0, 0.64, 0.14) if is_minigun else (Color(0.20, 0.82, 1.0) if is_photon else Color(1.0, 0.42, 0.80))
	var accent_core: Color = Color(1.0, 0.88, 0.56) if is_minigun else (Color(0.76, 0.96, 1.0) if is_photon else Color(1.0, 0.78, 0.94))

	# Sleek armored titanium weapon module breech & emitter housing
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.24, 0.27, 0.34) if is_minigun else (Color(0.24, 0.30, 0.38) if is_photon else Color(0.28, 0.32, 0.40))
	metal_mat.metallic = 0.88
	metal_mat.roughness = 0.24

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.76, 0.66, 0.48) if is_minigun else Color(0.68, 0.76, 0.86)
	trim_mat.metallic = 0.90
	trim_mat.roughness = 0.21

	if is_minigun:
		# Miniature sculpted 6-barrel Vulcan Rotary Minigun rotating inside the bonus pod!
		var breech_mi := MeshInstance3D.new()
		var breech_box := BoxMesh.new()
		breech_box.size = Vector3(0.76, 0.62, 0.92)
		breech_mi.mesh = breech_box
		breech_mi.material_override = metal_mat
		breech_mi.position = Vector3(0.0, 0.0, 0.42)
		_visual_root.add_child(breech_mi)

		# Rotary Gatling drive collar glowing amber-gold
		var collar_mi := MeshInstance3D.new()
		var collar_cyl := CylinderMesh.new()
		collar_cyl.top_radius = 0.36
		collar_cyl.bottom_radius = 0.36
		collar_cyl.height = 0.26
		collar_cyl.radial_segments = 12
		var collar_mat := StandardMaterial3D.new()
		collar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		collar_mat.albedo_color = Color(2.8, 1.55, 0.28, 1.0)
		collar_mi.mesh = collar_cyl
		collar_mi.material_override = collar_mat
		collar_mi.rotation_degrees.x = 90.0
		collar_mi.position = Vector3(0.0, 0.0, -0.05)
		collar_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(collar_mi)

		# 6 individual Gatling rotary barrels arranged in a ring!
		var barrel_cyl := CylinderMesh.new()
		barrel_cyl.top_radius = 0.068
		barrel_cyl.bottom_radius = 0.068
		barrel_cyl.height = 1.48
		barrel_cyl.radial_segments = 8
		for bi: int in range(6):
			var bang: float = (float(bi) / 6.0) * TAU
			var b_mi := MeshInstance3D.new()
			b_mi.mesh = barrel_cyl
			b_mi.material_override = trim_mat
			b_mi.rotation_degrees.x = 90.0
			b_mi.position = Vector3(cos(bang) * 0.22, sin(bang) * 0.22, -0.68)
			_visual_root.add_child(b_mi)

		# Barrel stabilizer clamp ring + heated glowing amber muzzle crown
		var clamp_mi := MeshInstance3D.new()
		var clamp_tor := TorusMesh.new()
		clamp_tor.inner_radius = 0.24
		clamp_tor.outer_radius = 0.34
		clamp_tor.rings = 18
		clamp_tor.ring_segments = 8
		clamp_mi.mesh = clamp_tor
		clamp_mi.material_override = metal_mat
		clamp_mi.rotation_degrees.x = 90.0
		clamp_mi.position = Vector3(0.0, 0.0, -0.82)
		_visual_root.add_child(clamp_mi)

		var muz_mi := MeshInstance3D.new()
		var muz_tor := TorusMesh.new()
		muz_tor.inner_radius = 0.20
		muz_tor.outer_radius = 0.33
		muz_tor.rings = 20
		muz_tor.ring_segments = 8
		var muz_mat := StandardMaterial3D.new()
		muz_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		muz_mat.albedo_color = Color(3.2, 1.85, 0.35, 1.0)
		muz_mi.mesh = muz_tor
		muz_mi.material_override = muz_mat
		muz_mi.rotation_degrees.x = 90.0
		muz_mi.position = Vector3(0.0, 0.0, -1.36)
		muz_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(muz_mi)
	elif is_photon:
		# Miniature Heavy Photon Pulse Cannon [MK-V] with glowing electric-cyan plasma core & accelerator coils!
		var breech_mi := MeshInstance3D.new()
		var breech_box := BoxMesh.new()
		breech_box.size = Vector3(0.74, 0.62, 0.96)
		breech_mi.mesh = breech_box
		breech_mi.material_override = metal_mat
		breech_mi.position = Vector3(0.0, 0.0, 0.42)
		_visual_root.add_child(breech_mi)

		var core_mi := MeshInstance3D.new()
		var core_cyl := CylinderMesh.new()
		core_cyl.top_radius = 0.26
		core_cyl.bottom_radius = 0.28
		core_cyl.height = 1.44
		core_cyl.radial_segments = 12
		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color = Color(0.55, 2.25, 3.25, 1.0)
		core_mi.mesh = core_cyl
		core_mi.material_override = core_mat
		core_mi.rotation_degrees.x = 90.0
		core_mi.position = Vector3(0.0, 0.0, -0.34)
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(core_mi)

		# Heavy silver-titanium accelerator clamp rings + side guide rails matching cannon_mkv.png!
		var ring_tor := TorusMesh.new()
		ring_tor.inner_radius = 0.26
		ring_tor.outer_radius = 0.36
		ring_tor.rings = 18
		ring_tor.ring_segments = 8
		for rz: float in [-0.02, -0.52, -0.96]:
			var rr_mi := MeshInstance3D.new()
			rr_mi.mesh = ring_tor
			rr_mi.material_override = trim_mat
			rr_mi.rotation_degrees.x = 90.0
			rr_mi.position = Vector3(0.0, 0.0, rz)
			_visual_root.add_child(rr_mi)

		for sx: float in [-0.34, 0.34]:
			var rail_mi := MeshInstance3D.new()
			var rail_box := BoxMesh.new()
			rail_box.size = Vector3(0.14, 0.20, 1.32)
			rail_mi.mesh = rail_box
			rail_mi.material_override = trim_mat
			rail_mi.position = Vector3(sx, 0.0, -0.36)
			_visual_root.add_child(rail_mi)

		# Glowing cyan photon muzzle orb at barrel tip
		var orb_mi := MeshInstance3D.new()
		var orb_sph := SphereMesh.new()
		orb_sph.radius = 0.24
		orb_sph.height = 0.48
		orb_sph.radial_segments = 12
		orb_sph.rings = 8
		var orb_mat := StandardMaterial3D.new()
		orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		orb_mat.albedo_color = Color(1.1, 2.8, 3.6, 1.0)
		orb_mi.mesh = orb_sph
		orb_mi.material_override = orb_mat
		orb_mi.position = Vector3(0.0, 0.0, -1.12)
		orb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(orb_mi)
	else:
		# Miniature sculpted twin-rail beam cannon silhouette rotating inside the pod!
		var breech_mi := MeshInstance3D.new()
		var breech_box := BoxMesh.new()
		breech_box.size = Vector3(0.68, 0.56, 0.95)
		breech_mi.mesh = breech_box
		breech_mi.material_override = metal_mat
		breech_mi.position = Vector3(0.0, 0.0, 0.38)
		_visual_root.add_child(breech_mi)

		# Glowing light-beam pink crystalline prism core barrel
		var core_mi := MeshInstance3D.new()
		var core_cyl := CylinderMesh.new()
		core_cyl.top_radius = 0.24
		core_cyl.bottom_radius = 0.28
		core_cyl.height = 1.45
		core_cyl.radial_segments = 10
		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color = Color(accent_core.r * 2.4, accent_core.g * 1.4, accent_core.b * 2.1, 1.0)
		core_mi.mesh = core_cyl
		core_mi.material_override = core_mat
		core_mi.rotation_degrees.x = 90.0
		core_mi.position = Vector3(0.0, 0.0, -0.35)
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(core_mi)

		# Twin focusing silver-chrome rails flanking the glowing pink prism core
		for sx: float in [-0.34, 0.34]:
			var rail_mi := MeshInstance3D.new()
			var rail_box := BoxMesh.new()
			rail_box.size = Vector3(0.14, 0.22, 1.38)
			rail_mi.mesh = rail_box
			rail_mi.material_override = trim_mat
			rail_mi.position = Vector3(sx, 0.0, -0.32)
			_visual_root.add_child(rail_mi)

		# Muzzle projector ring glowing vivid light-beam pink
		var muz_mi := MeshInstance3D.new()
		var muz_tor := TorusMesh.new()
		muz_tor.inner_radius = 0.24
		muz_tor.outer_radius = 0.36
		muz_tor.rings = 20
		muz_tor.ring_segments = 8
		var muz_mat := StandardMaterial3D.new()
		muz_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		muz_mat.albedo_color = Color(3.0, 0.85, 2.25, 1.0)
		muz_mi.mesh = muz_tor
		muz_mi.material_override = muz_mat
		muz_mi.rotation_degrees.x = 90.0
		muz_mi.position = Vector3(0.0, 0.0, -1.06)
		muz_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(muz_mi)

	# Crisp floating billboard badge
	_label = Label3D.new()
	if is_minigun:
		_label.text = "VULCAN MINIGUN"
		_label.modulate = Color(1.0, 0.84, 0.36, 1.0)
		_label.outline_modulate = Color(0.20, 0.08, 0.02, 1.0)
	elif is_photon:
		_label.text = "PHOTON CANNON"
		_label.modulate = Color(0.54, 0.94, 1.0, 1.0)
		_label.outline_modulate = Color(0.02, 0.12, 0.22, 1.0)
	else:
		_label.text = "PINK BEAM CANNON"
		_label.modulate = Color(1.0, 0.64, 0.90, 1.0)
		_label.outline_modulate = Color(0.16, 0.02, 0.12, 1.0)
	_label.font_size = 56
	_label.pixel_size = 0.014
	_label.outline_size = 18
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.shaded = false
	_label.position = Vector3(0.0, 1.65, 0.0)
	add_child(_label)

	# Dual counter-rotating holographic beacon rings
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if is_minigun:
		ring_mat.albedo_color = Color(2.8, 1.55, 0.24, 0.76)
	elif is_photon:
		ring_mat.albedo_color = Color(0.32, 1.95, 2.85, 0.76)
	else:
		ring_mat.albedo_color = Color(2.6, 0.62, 1.95, 0.72)

	_ring_a = Node3D.new()
	add_child(_ring_a)
	var r1_mi := MeshInstance3D.new()
	var tor1 := TorusMesh.new()
	tor1.inner_radius = 1.32
	tor1.outer_radius = 1.44
	tor1.rings = 32
	tor1.ring_segments = 8
	r1_mi.mesh = tor1
	r1_mi.material_override = ring_mat
	r1_mi.rotation_degrees = Vector3(62.0, 0.0, -22.0)
	r1_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_a.add_child(r1_mi)

	_ring_b = Node3D.new()
	add_child(_ring_b)
	var r2_mi := MeshInstance3D.new()
	var tor2 := TorusMesh.new()
	tor2.inner_radius = 1.54
	tor2.outer_radius = 1.62
	tor2.rings = 32
	tor2.ring_segments = 8
	r2_mi.mesh = tor2
	r2_mi.material_override = ring_mat
	r2_mi.rotation_degrees = Vector3(-52.0, 28.0, 18.0)
	r2_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_b.add_child(r2_mi)

	# Luminous outer halo + beacon light
	var aura_mi := MeshInstance3D.new()
	var aura_sph := SphereMesh.new()
	aura_sph.radius = 1.65
	aura_sph.height = 3.30
	aura_sph.radial_segments = 16
	aura_sph.rings = 10
	aura_mi.mesh = aura_sph
	aura_mi.material_override = VfxMatHelper._make_halo_mat(accent_bright, 1.65, 3.6, 0.28)
	aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aura_mi)

	if not OS.has_feature("web"):
		var glow_light := OmniLight3D.new()
		glow_light.light_color = accent_bright
		glow_light.light_energy = 4.2
		glow_light.omni_range = 12.0
		add_child(glow_light)

	var area := Area3D.new()
	area.name = "CannonPodArea"
	area.monitoring = true
	area.monitorable = false
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.8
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
		_visual_root.rotation.y += delta * 2.5
		_visual_root.rotation.x = sin(_age * 3.2) * 0.22
		_visual_root.position.y = sin(_age * 4.2) * 0.22
	if _ring_a != null:
		_ring_a.rotation.y -= delta * 3.6
		_ring_a.rotation.x += delta * 1.4
	if _ring_b != null:
		_ring_b.rotation.y += delta * 2.9
		_ring_b.rotation.z -= delta * 1.8
	if _label != null:
		_label.position.y = 1.65 + sin(_age * 4.2) * 0.16

	if is_instance_valid(_player_ref):
		var p_pos: Vector3 = _player_ref.global_position
		var dist: float = global_position.distance_to(p_pos)
		if dist <= collect_radius:
			_collect()
			return
		elif dist <= magnet_radius:
			var pull_t: float = clampf(1.0 - (dist / magnet_radius), 0.0, 1.0)
			position = position.lerp(p_pos, clampf(delta * (5.2 + pull_t * 11.0), 0.0, 1.0))

	if position.z >= despawn_z:
		queue_free()

func _collect() -> void:
	if _collected:
		return
	_collected = true
	collected.emit(cannon_id, global_position)
	queue_free()
