class_name PlayerShip
extends Node3D

signal health_changed(hp: int, max_hp: int, shield: float)
signal player_healed(heal_amount: int, new_hp: int, max_hp: int)
signal lives_changed(lives: int)
signal life_gained(new_lives: int)
signal life_lost(remaining_lives: int, ship_pos: Vector3)
signal weapon_changed(charge: float, heat: float, overheated: bool)
signal cannon_changed(cannon_id: String, show_popup: bool)
signal overdrive_changed(charge: float)
signal powerup_activated(powerup_type: String, duration: float)
signal barrel_roll_started(dir_sign: float)
signal missile_salvo_fired()
signal player_shot_hit(target: Node, hit_pos: Vector3, is_missile: bool)
signal player_hit(damage: int, remaining_hp: int)
signal player_died()
signal fired_salvo()

@export var max_hp: int = 4000
@export var max_shield: float = 100.0
@export var starting_lives: int = 2
@export var respawn_invuln_duration: float = 2.6
@export var move_speed_x: float = 16.5
@export var move_speed_y: float = 11.5
@export var bounds_x: float = 11.5
@export var bounds_y_min: float = -4.2
@export var bounds_y_max: float = 5.4
@export var fire_interval: float = 0.14
@export var bolt_damage: int = 45
@export var bolt_speed: float = 185.0
@export var roll_duration: float = 0.38
@export var roll_cooldown: float = 2.0
@export var roll_boost_speed: float = 34.0

var hp: int = 4000
var shield: float = 100.0
var lives: int = 2
var equipped_cannon: String = "photon_mkv" # "photon_mkv" | "pink_beam" | "minigun"
var weapon_charge: float = 100.0
var weapon_heat: float = 0.0
var overheated: bool = false
var overdrive_charge: float = 0.0
var rapid_fire_timer: float = 0.0
var shield_boost_timer: float = 0.0
var roll_cd_timer: float = 0.0
var shots_fired: int = 0
var shots_hit: int = 0
var alive: bool = true
var cutscene_invuln: bool = false

var _velocity := Vector2.ZERO
var _fire_cd: float = 0.0
var _heat_warn_cd: float = 0.0
var _beam_vis_timer: float = 0.0
var _recoil_z: float = 0.0
var _time_since_hit: float = 99.0
var _hit_flash_timer: float = 0.0
var _invuln_timer: float = 0.0
var _rolling: bool = false
var _roll_elapsed: float = 0.0
var _roll_dir: float = 1.0
var _last_tap_dir: float = 0.0
var _last_tap_time: float = -10.0
var _aim_world_target := Vector3(0.0, 0.0, -70.0)

var _model_pivot: Node3D
var _model_root: Node3D
var _pink_beam_l: Node3D
var _pink_beam_r: Node3D
var _pink_dna_root: Node3D
var _pink_dna_core_mesh: ImmediateMesh
var _pink_dna_body_mesh: ImmediateMesh
var _pink_dna_aura_mesh: ImmediateMesh
var _pink_fusion_node: Node3D
var _pink_fusion_ring: MeshInstance3D
var _pink_merged_beam: Node3D
var _pink_impact_flare: Node3D
var _pink_impact_light: OmniLight3D
var _pink_beam_tick_cd: float = 0.0
var _pink_beam_sfx_cd: float = 0.0
var _pink_beam_active: bool = false
var _pink_beam_hold_time: float = 0.0
var _dna_spin_phase: float = 0.0
var _minigun_toggle: bool = false
var _minigun_flash_timer: float = 0.0
var _minigun_flash_l: Node3D
var _minigun_flash_r: Node3D
var _force_beam_fire: bool = false
var _muzzle_light: OmniLight3D
var _engine_light: OmniLight3D
var _hit_light: OmniLight3D
var _projectiles_parent: Node3D
var _enemies_parent: Node3D
var _sfx: SfxManager

func _ready() -> void:
	add_to_group("player")
	hp = max_hp
	shield = max_shield
	lives = starting_lives

	_model_pivot = Node3D.new()
	_model_pivot.name = "ModelPivot"
	add_child(_model_pivot)

	# Instantiate user's starfighter.glb!
	var glb_res: PackedScene = load("res://starfighter.glb")
	if glb_res != null:
		_model_root = glb_res.instantiate()
		_model_root.name = "StarfighterModel"
		_model_root.scale = Vector3(0.42, 0.42, 0.42)
		_model_pivot.add_child(_model_root)
		var vfx_dict := VfxMatHelper.upgrade_starfighter_vfx(_model_root)
		# Completely remove the built-in static blue beam meshes baked inside starfighter.glb!
		var static_beams: Array = vfx_dict.get("beams", [])
		for bn in static_beams:
			if is_instance_valid(bn):
				if bn is Node3D:
					(bn as Node3D).visible = false
				(bn as Node).queue_free()

	# Player hitbox Area3D
	var hit_area := Area3D.new()
	hit_area.name = "PlayerHitbox"
	hit_area.add_to_group("player")
	hit_area.monitoring = false
	hit_area.monitorable = true
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.2, 1.3, 4.2)
	col.shape = box
	hit_area.add_child(col)
	add_child(hit_area)

	var is_web: bool = OS.has_feature("web")
	# Warm fiery engine glow behind thrusters (balanced so hull armor detail stays crisp!)
	_engine_light = OmniLight3D.new()
	_engine_light.light_color = Color(1.0, 0.58, 0.18)
	_engine_light.light_energy = 1.8
	_engine_light.omni_range = 6.0
	_engine_light.position = Vector3(0.0, -0.1, 2.5)
	_model_pivot.add_child(_engine_light)

	if not is_web:
		# Dynamic cyan photon cannon flash light
		_muzzle_light = OmniLight3D.new()
		_muzzle_light.light_color = Color(0.22, 0.78, 1.0)
		_muzzle_light.light_energy = 0.0
		_muzzle_light.omni_range = 10.0
		_muzzle_light.position = Vector3(0.0, 0.4, -2.0)
		_muzzle_light.visible = false
		_model_pivot.add_child(_muzzle_light)

		# Red impact hit light
		_hit_light = OmniLight3D.new()
		_hit_light.light_color = Color(1.0, 0.25, 0.08)
		_hit_light.light_energy = 0.0
		_hit_light.omni_range = 9.0
		_hit_light.visible = false
		_model_pivot.add_child(_hit_light)

	_build_pink_beam_nodes()
	_build_minigun_muzzle_flashes()

	health_changed.emit(hp, max_hp, shield)
	lives_changed.emit(lives)
	weapon_changed.emit(weapon_charge, weapon_heat, overheated)
	cannon_changed.emit(equipped_cannon, false)

func _create_single_pink_beam(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.visible = false

	# Dedicated stretchable shaft child (z = 0.0 to -1.0) so ONLY the forward beam column scales by distance!
	var shaft := Node3D.new()
	shaft.name = "BeamShaft"
	root.add_child(shaft)

	# Solid incandescent white-pink center laser core (strictly along -Z ahead of muzzle)
	var core_mi := MeshInstance3D.new()
	var core_cyl := CylinderMesh.new()
	core_cyl.top_radius = 0.052
	core_cyl.bottom_radius = 0.052
	core_cyl.height = 1.0
	core_cyl.radial_segments = 12
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(3.2, 2.25, 2.95, 1.0)
	core_cyl.material = core_mat
	core_mi.mesh = core_cyl
	core_mi.rotation_degrees.x = 90.0
	core_mi.position = Vector3(0.0, 0.0, -0.5)
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shaft.add_child(core_mi)

	# Solid vivid light-beam pink body column
	var body_mi := MeshInstance3D.new()
	var body_cyl := CylinderMesh.new()
	body_cyl.top_radius = 0.118
	body_cyl.bottom_radius = 0.118
	body_cyl.height = 1.0
	body_cyl.radial_segments = 14
	var body_mat := StandardMaterial3D.new()
	body_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	body_mat.albedo_color = Color(2.75, 0.76, 2.02, 0.90)
	body_cyl.material = body_mat
	body_mi.mesh = body_cyl
	body_mi.rotation_degrees.x = 90.0
	body_mi.position = Vector3(0.0, 0.0, -0.5)
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shaft.add_child(body_mi)

	# Soft luminous light-pink outer glow aura sheath
	var aura_mi := MeshInstance3D.new()
	var aura_cyl := CylinderMesh.new()
	aura_cyl.top_radius = 0.24
	aura_cyl.bottom_radius = 0.24
	aura_cyl.height = 1.0
	aura_cyl.radial_segments = 12
	var aura_mat := StandardMaterial3D.new()
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	aura_mat.albedo_color = Color(2.1, 0.46, 1.50, 0.34)
	aura_cyl.material = aura_mat
	aura_mi.mesh = aura_cyl
	aura_mi.rotation_degrees.x = 90.0
	aura_mi.position = Vector3(0.0, 0.0, -0.5)
	aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shaft.add_child(aura_mi)

	# Unscaled glowing rose-pink muzzle orb placed strictly ahead of barrel tip (never stretched along Z!)
	var muz_mi := MeshInstance3D.new()
	muz_mi.name = "MuzzleOrb"
	var muz_sph := SphereMesh.new()
	muz_sph.radius = 0.21
	muz_sph.height = 0.42
	muz_sph.radial_segments = 12
	muz_sph.rings = 8
	var muz_mat := StandardMaterial3D.new()
	muz_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	muz_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	muz_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	muz_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	muz_mat.albedo_color = Color(3.0, 1.25, 2.45, 0.85)
	muz_sph.material = muz_mat
	muz_mi.mesh = muz_sph
	muz_mi.position = Vector3(0.0, 0.0, -0.21)
	muz_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(muz_mi)

	return root

func _build_pink_beam_nodes() -> void:
	_pink_beam_l = _create_single_pink_beam("SolidPinkBeam_L")
	_pink_beam_r = _create_single_pink_beam("SolidPinkBeam_R")
	_pink_beam_l.top_level = true
	_pink_beam_r.top_level = true
	add_child(_pink_beam_l)
	add_child(_pink_beam_r)

	# Procedural 3D DNA double-helix twirl strands + base-pair rungs (strictly ahead of wing cannon tips!)
	_pink_dna_root = Node3D.new()
	_pink_dna_root.name = "SolidPinkDnaHelix"
	_pink_dna_root.top_level = true
	_pink_dna_root.visible = false
	add_child(_pink_dna_root)

	_pink_dna_core_mesh = ImmediateMesh.new()
	var dna_core_mi := MeshInstance3D.new()
	dna_core_mi.mesh = _pink_dna_core_mesh
	var dna_core_mat := StandardMaterial3D.new()
	dna_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dna_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dna_core_mat.albedo_color = Color(2.8, 2.05, 2.65, 1.0)
	dna_core_mi.material_override = dna_core_mat
	dna_core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pink_dna_root.add_child(dna_core_mi)

	_pink_dna_body_mesh = ImmediateMesh.new()
	var dna_body_mi := MeshInstance3D.new()
	dna_body_mi.mesh = _pink_dna_body_mesh
	var dna_body_mat := StandardMaterial3D.new()
	dna_body_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dna_body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dna_body_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dna_body_mat.albedo_color = Color(2.35, 0.56, 1.78, 0.84)
	dna_body_mi.material_override = dna_body_mat
	dna_body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pink_dna_root.add_child(dna_body_mi)

	_pink_dna_aura_mesh = ImmediateMesh.new()
	var dna_aura_mi := MeshInstance3D.new()
	dna_aura_mi.mesh = _pink_dna_aura_mesh
	var dna_aura_mat := StandardMaterial3D.new()
	dna_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dna_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dna_aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dna_aura_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dna_aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dna_aura_mat.albedo_color = Color(1.85, 0.36, 1.35, 0.22)
	dna_aura_mi.material_override = dna_aura_mat
	dna_aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pink_dna_root.add_child(dna_aura_mi)

	# Sleek glowing rose-white DNA fusion nexus orb + spinning energy ring where the 2 beams lock into 1!
	_pink_fusion_node = Node3D.new()
	_pink_fusion_node.name = "SolidPinkFusionNexus"
	_pink_fusion_node.top_level = true
	_pink_fusion_node.visible = false
	var fus_mi := MeshInstance3D.new()
	var fus_sph := SphereMesh.new()
	fus_sph.radius = 0.28
	fus_sph.height = 0.56
	fus_sph.radial_segments = 14
	fus_sph.rings = 10
	var fus_mat := StandardMaterial3D.new()
	fus_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fus_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fus_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fus_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fus_mat.albedo_color = Color(3.0, 1.55, 2.65, 0.85)
	fus_sph.material = fus_mat
	fus_mi.mesh = fus_sph
	fus_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pink_fusion_node.add_child(fus_mi)

	_pink_fusion_ring = MeshInstance3D.new()
	var fus_tor := TorusMesh.new()
	fus_tor.inner_radius = 0.30
	fus_tor.outer_radius = 0.40
	fus_tor.rings = 24
	fus_tor.ring_segments = 8
	var fr_mat := StandardMaterial3D.new()
	fr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fr_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fr_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fr_mat.albedo_color = Color(2.6, 0.72, 2.05, 0.76)
	fus_tor.material = fr_mat
	_pink_fusion_ring.mesh = fus_tor
	_pink_fusion_ring.rotation_degrees.x = 90.0
	_pink_fusion_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pink_fusion_node.add_child(_pink_fusion_ring)
	add_child(_pink_fusion_node)

	# Extra-powerful single merged solid light-beam pink hyper-column (strictly forward from fusion nexus!)
	_pink_merged_beam = Node3D.new()
	_pink_merged_beam.name = "SolidPinkMergedSuperBeam"
	_pink_merged_beam.top_level = true
	_pink_merged_beam.visible = false
	var mshaft := Node3D.new()
	mshaft.name = "BeamShaft"
	_pink_merged_beam.add_child(mshaft)

	var m_core := MeshInstance3D.new()
	var mc_cyl := CylinderMesh.new()
	mc_cyl.top_radius = 0.115
	mc_cyl.bottom_radius = 0.115
	mc_cyl.height = 1.0
	mc_cyl.radial_segments = 14
	var mc_mat := StandardMaterial3D.new()
	mc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mc_mat.albedo_color = Color(3.4, 2.35, 3.10, 1.0)
	mc_cyl.material = mc_mat
	m_core.mesh = mc_cyl
	m_core.rotation_degrees.x = 90.0
	m_core.position = Vector3(0.0, 0.0, -0.5)
	m_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mshaft.add_child(m_core)

	var m_body := MeshInstance3D.new()
	var mb_cyl := CylinderMesh.new()
	mb_cyl.top_radius = 0.24
	mb_cyl.bottom_radius = 0.24
	mb_cyl.height = 1.0
	mb_cyl.radial_segments = 16
	var mb_mat := StandardMaterial3D.new()
	mb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mb_mat.albedo_color = Color(2.85, 0.68, 2.12, 0.90)
	mb_cyl.material = mb_mat
	m_body.mesh = mb_cyl
	m_body.rotation_degrees.x = 90.0
	m_body.position = Vector3(0.0, 0.0, -0.5)
	m_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mshaft.add_child(m_body)

	var m_aura := MeshInstance3D.new()
	var ma_cyl := CylinderMesh.new()
	ma_cyl.top_radius = 0.42
	ma_cyl.bottom_radius = 0.42
	ma_cyl.height = 1.0
	ma_cyl.radial_segments = 14
	var ma_mat := StandardMaterial3D.new()
	ma_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ma_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ma_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ma_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ma_mat.albedo_color = Color(2.2, 0.42, 1.58, 0.34)
	ma_cyl.material = ma_mat
	m_aura.mesh = ma_cyl
	m_aura.rotation_degrees.x = 90.0
	m_aura.position = Vector3(0.0, 0.0, -0.5)
	m_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mshaft.add_child(m_aura)
	add_child(_pink_merged_beam)

	# Sizzling light-pink impact flare orb where the solid beam slices an enemy or boss!
	_pink_impact_flare = Node3D.new()
	_pink_impact_flare.name = "SolidPinkBeamImpact"
	_pink_impact_flare.top_level = true
	_pink_impact_flare.visible = false
	var imp_mi := MeshInstance3D.new()
	var imp_sph := SphereMesh.new()
	imp_sph.radius = 0.68
	imp_sph.height = 1.36
	imp_sph.radial_segments = 14
	imp_sph.rings = 10
	var imp_mat := StandardMaterial3D.new()
	imp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	imp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	imp_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	imp_mat.albedo_color = Color(3.2, 1.35, 2.65, 0.82)
	imp_sph.material = imp_mat
	imp_mi.mesh = imp_sph
	imp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pink_impact_flare.add_child(imp_mi)

	if not OS.has_feature("web"):
		_pink_impact_light = OmniLight3D.new()
		_pink_impact_light.light_color = Color(1.0, 0.48, 0.86)
		_pink_impact_light.light_energy = 6.5
		_pink_impact_light.omni_range = 10.0
		_pink_impact_flare.add_child(_pink_impact_light)
	add_child(_pink_impact_flare)

func _create_minigun_fire_burst(node_name: String) -> Node3D:
	# Authentic fiery Vulcan Gatling muzzle fire burst (strictly ahead of barrel tip, z <= 0.0!)
	var root := Node3D.new()
	root.name = node_name
	root.visible = false

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	core_mat.albedo_color = Color(3.4, 2.85, 1.45, 0.95)

	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	flame_mat.albedo_color = Color(3.1, 1.38, 0.22, 0.88)

	var outer_mat := StandardMaterial3D.new()
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	outer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	outer_mat.albedo_color = Color(2.4, 0.55, 0.08, 0.56)

	# 1. White-hot muzzle ignition core right at barrel front
	var core_mi := MeshInstance3D.new()
	var core_sph := SphereMesh.new()
	core_sph.radius = 0.13
	core_sph.height = 0.26
	core_sph.radial_segments = 10
	core_sph.rings = 6
	core_sph.material = core_mat
	core_mi.mesh = core_sph
	core_mi.position = Vector3(0.0, 0.0, -0.14)
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core_mi)

	# 2. Primary forward fiery lance jet shooting straight out of the barrel (-Z)
	var lance_mi := MeshInstance3D.new()
	var lance_cyl := CylinderMesh.new()
	lance_cyl.top_radius = 0.015
	lance_cyl.bottom_radius = 0.18
	lance_cyl.height = 1.15
	lance_cyl.radial_segments = 8
	lance_cyl.material = flame_mat
	lance_mi.mesh = lance_cyl
	lance_mi.rotation_degrees.x = -90.0
	lance_mi.position = Vector3(0.0, 0.0, -0.62)
	lance_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lance_mi)

	# Outer fiery red-orange flame envelope around forward jet
	var env_mi := MeshInstance3D.new()
	var env_cyl := CylinderMesh.new()
	env_cyl.top_radius = 0.04
	env_cyl.bottom_radius = 0.26
	env_cyl.height = 1.35
	env_cyl.radial_segments = 8
	env_cyl.material = outer_mat
	env_mi.mesh = env_cyl
	env_mi.rotation_degrees.x = -90.0
	env_mi.position = Vector3(0.0, 0.0, -0.70)
	env_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(env_mi)

	# 3. 4-point star-shaped muzzle-brake side fire petals flaring forward-outward!
	var petal_cyl := CylinderMesh.new()
	petal_cyl.top_radius = 0.012
	petal_cyl.bottom_radius = 0.115
	petal_cyl.height = 0.72
	petal_cyl.radial_segments = 6
	petal_cyl.material = flame_mat
	for pi: int in range(4):
		var pang: float = (float(pi) / 4.0) * TAU + PI * 0.25
		var p_pivot := Node3D.new()
		p_pivot.rotation.z = pang
		p_pivot.position = Vector3(0.0, 0.0, -0.18)
		var p_mi := MeshInstance3D.new()
		p_mi.mesh = petal_cyl
		p_mi.rotation_degrees = Vector3(-42.0, 0.0, 0.0)
		p_mi.position = Vector3(0.0, 0.28, -0.22)
		p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p_pivot.add_child(p_mi)
		root.add_child(p_pivot)

	# 4. Tiny streaking fiery sparks spraying forward from the gun muzzle
	var spark_cyl := CylinderMesh.new()
	spark_cyl.top_radius = 0.010
	spark_cyl.bottom_radius = 0.014
	spark_cyl.height = 0.42
	spark_cyl.radial_segments = 5
	spark_cyl.material = core_mat
	for si: int in range(5):
		var sang: float = (float(si) / 5.0) * TAU + 0.35
		var s_pivot := Node3D.new()
		s_pivot.rotation.z = sang
		s_pivot.position = Vector3(0.0, 0.0, -0.24)
		var s_mi := MeshInstance3D.new()
		s_mi.mesh = spark_cyl
		s_mi.rotation_degrees = Vector3(-68.0, 0.0, 0.0)
		s_mi.position = Vector3(0.0, 0.24 + float(si % 2) * 0.14, -0.42 - float(si) * 0.08)
		s_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s_pivot.add_child(s_mi)
		root.add_child(s_pivot)

	return root

func _build_minigun_muzzle_flashes() -> void:
	_minigun_flash_l = _create_minigun_fire_burst("MinigunFireBurst_L")
	_minigun_flash_l.position = Vector3(-1.46, -0.01, -0.94)
	_model_pivot.add_child(_minigun_flash_l)

	_minigun_flash_r = _create_minigun_fire_burst("MinigunFireBurst_R")
	_minigun_flash_r.position = Vector3( 1.46, -0.01, -0.94)
	_model_pivot.add_child(_minigun_flash_r)

func _hide_minigun_flashes() -> void:
	_minigun_flash_timer = 0.0
	if _minigun_flash_l != null:
		_minigun_flash_l.visible = false
	if _minigun_flash_r != null:
		_minigun_flash_r.visible = false

func _stop_minigun_audio(play_spindown: bool = false) -> void:
	if _sfx != null:
		_sfx.set_minigun_firing(false, play_spindown)

func _stop_pink_beam_audio(play_tail: bool = false) -> void:
	if _sfx != null:
		_sfx.set_pink_beam_firing(false, false, play_tail)

func _hide_pink_beams(play_tail: bool = false) -> void:
	_pink_beam_active = false
	_pink_beam_hold_time = 0.0
	_stop_pink_beam_audio(play_tail)
	if _pink_beam_l != null:
		_pink_beam_l.visible = false
	if _pink_beam_r != null:
		_pink_beam_r.visible = false
	if _pink_dna_root != null:
		_pink_dna_root.visible = false
	if _pink_fusion_node != null:
		_pink_fusion_node.visible = false
	if _pink_merged_beam != null:
		_pink_merged_beam.visible = false
	if _pink_impact_flare != null:
		_pink_impact_flare.visible = false

func is_pink_beam_merged() -> bool:
	return _pink_beam_active and _pink_beam_hold_time >= 2.0

func get_pink_beam_hold_ratio() -> float:
	if not _pink_beam_active:
		return 0.0
	return clampf(_pink_beam_hold_time / 2.0, 0.0, 1.0)

func _append_tube_to_mesh(im: ImmediateMesh, pts: PackedVector3Array, radii: PackedFloat32Array, sides: int = 8) -> void:
	var n: int = pts.size()
	if n < 2:
		return
	var prev_ring: Array[Vector3] = []
	prev_ring.resize(sides)
	var curr_ring: Array[Vector3] = []
	curr_ring.resize(sides)
	for i: int in range(n):
		var t_vec: Vector3
		if i == 0:
			t_vec = (pts[1] - pts[0]).normalized()
		elif i == n - 1:
			t_vec = (pts[n - 1] - pts[n - 2]).normalized()
		else:
			t_vec = (pts[i + 1] - pts[i - 1]).normalized()
		if t_vec.length_squared() < 0.0001:
			t_vec = Vector3.FORWARD
		var ref_up: Vector3 = Vector3.UP if absf(t_vec.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
		var side_a: Vector3 = t_vec.cross(ref_up).normalized()
		var side_b: Vector3 = side_a.cross(t_vec).normalized()
		var r: float = radii[i]
		for k: int in range(sides):
			var ang: float = (float(k) / float(sides)) * TAU
			curr_ring[k] = pts[i] + (side_a * cos(ang) + side_b * sin(ang)) * r
		if i > 0:
			for k: int in range(sides):
				var kn: int = (k + 1) % sides
				var p00: Vector3 = prev_ring[k]
				var p01: Vector3 = prev_ring[kn]
				var p10: Vector3 = curr_ring[k]
				var p11: Vector3 = curr_ring[kn]
				im.surface_add_vertex(p00)
				im.surface_add_vertex(p10)
				im.surface_add_vertex(p11)
				im.surface_add_vertex(p00)
				im.surface_add_vertex(p11)
				im.surface_add_vertex(p01)
		for k: int in range(sides):
			prev_ring[k] = curr_ring[k]

func equip_cannon(cannon_id: String, show_popup: bool = true) -> void:
	if not alive:
		return
	equipped_cannon = cannon_id
	weapon_heat = 0.0
	overheated = false
	weapon_charge = 100.0
	_hide_pink_beams()
	_hide_minigun_flashes()
	_stop_minigun_audio(false)
	if _muzzle_light != null:
		if cannon_id == "pink_beam":
			_muzzle_light.light_color = Color(1.0, 0.46, 0.84)
		elif cannon_id == "minigun":
			_muzzle_light.light_color = Color(1.0, 0.68, 0.18)
		else:
			_muzzle_light.light_color = Color(0.22, 0.78, 1.0)
	if _sfx != null and show_popup:
		_sfx.play_powerup()
	weapon_changed.emit(weapon_charge, weapon_heat, overheated)
	cannon_changed.emit(equipped_cannon, show_popup)
	print("[PlayerShip] Equipped cannon '%s'!" % equipped_cannon)

func setup_refs(projectiles_parent: Node3D, sfx: SfxManager, enemies_parent: Node3D = null) -> void:
	_projectiles_parent = projectiles_parent
	_sfx = sfx
	_enemies_parent = enemies_parent

func get_accuracy_pct() -> float:
	if shots_fired <= 0:
		return 0.0
	return clampf((float(shots_hit) / float(shots_fired)) * 100.0, 0.0, 100.0)

func add_overdrive(amount: float) -> void:
	if not alive:
		return
	var prev: float = overdrive_charge
	overdrive_charge = clampf(overdrive_charge + amount, 0.0, 100.0)
	if absf(overdrive_charge - prev) > 0.01:
		overdrive_changed.emit(overdrive_charge)

func activate_powerup(p_type: String, duration: float = 8.0) -> void:
	if not alive:
		return
	if p_type == "rapid_fire":
		rapid_fire_timer = maxf(rapid_fire_timer, duration)
		weapon_heat = 0.0
		overheated = false
		weapon_charge = 100.0
		weapon_changed.emit(weapon_charge, weapon_heat, overheated)
	elif p_type == "shield_boost":
		shield_boost_timer = maxf(shield_boost_timer, duration)
		shield = max_shield
		health_changed.emit(hp, max_hp, shield)
	if _sfx != null:
		_sfx.play_powerup()
	powerup_activated.emit(p_type, duration)
	print("[PlayerShip] Activated power-up '%s' for %.1fs!" % [p_type, duration])

func is_invulnerable() -> bool:
	return cutscene_invuln or _invuln_timer > 0.0 or _rolling

func prepare_for_next_level() -> void:
	# Preserves ALL remaining & extra lives plus equipped cannon while restoring hull, shield, and weapon!
	alive = true
	hp = max_hp
	shield = max_shield
	weapon_charge = 100.0
	weapon_heat = 0.0
	overheated = false
	_fire_cd = 0.0
	_heat_warn_cd = 0.0
	_beam_vis_timer = 0.0
	_pink_beam_tick_cd = 0.0
	_pink_beam_sfx_cd = 0.0
	_pink_beam_hold_time = 0.0
	_recoil_z = 0.0
	_time_since_hit = 99.0
	_invuln_timer = 0.0
	_rolling = false
	_roll_elapsed = 0.0
	visible = true
	if _model_pivot != null:
		_model_pivot.visible = true
	_hide_pink_beams()
	_hide_minigun_flashes()
	_stop_minigun_audio(false)
	health_changed.emit(hp, max_hp, shield)
	lives_changed.emit(lives)
	weapon_changed.emit(weapon_charge, weapon_heat, overheated)
	cannon_changed.emit(equipped_cannon, false)

func set_aim_target(world_target: Vector3) -> void:
	_aim_world_target = world_target

func reset_state() -> void:
	alive = true
	hp = max_hp
	shield = max_shield
	lives = starting_lives
	equipped_cannon = "photon_mkv"
	weapon_charge = 100.0
	weapon_heat = 0.0
	overheated = false
	overdrive_charge = 0.0
	rapid_fire_timer = 0.0
	shield_boost_timer = 0.0
	roll_cd_timer = 0.0
	shots_fired = 0
	shots_hit = 0
	_velocity = Vector2.ZERO
	_fire_cd = 0.0
	_heat_warn_cd = 0.0
	_beam_vis_timer = 0.0
	_pink_beam_tick_cd = 0.0
	_pink_beam_sfx_cd = 0.0
	_pink_beam_hold_time = 0.0
	_dna_spin_phase = 0.0
	_force_beam_fire = false
	cutscene_invuln = false
	_recoil_z = 0.0
	_time_since_hit = 99.0
	_invuln_timer = 0.0
	_rolling = false
	_roll_elapsed = 0.0
	visible = true
	_model_pivot.visible = true
	position = Vector3(0.0, -1.05, 0.0)
	_model_pivot.rotation = Vector3.ZERO
	_hide_pink_beams()
	_hide_minigun_flashes()
	_stop_minigun_audio(false)
	if _muzzle_light != null:
		_muzzle_light.light_color = Color(0.22, 0.78, 1.0)
	health_changed.emit(hp, max_hp, shield)
	lives_changed.emit(lives)
	weapon_changed.emit(weapon_charge, weapon_heat, overheated)
	cannon_changed.emit(equipped_cannon, false)
	overdrive_changed.emit(overdrive_charge)

func _process(delta: float) -> void:
	if not alive:
		_hide_pink_beams()
		_hide_minigun_flashes()
		_stop_minigun_audio(false)
		if _muzzle_light != null:
			_muzzle_light.light_energy = lerpf(_muzzle_light.light_energy, 0.0, delta * 14.0)
			_muzzle_light.visible = _muzzle_light.light_energy > 0.05
		return

	# Read movement inputs (WASD + Arrow Keys) + Barrel Roll (Shift or Double-Tap Left/Right)
	var ix := Input.get_axis("move_left", "move_right")
	var iy := Input.get_axis("move_down", "move_up")

	roll_cd_timer = maxf(0.0, roll_cd_timer - delta)
	rapid_fire_timer = maxf(0.0, rapid_fire_timer - delta)
	shield_boost_timer = maxf(0.0, shield_boost_timer - delta)
	_heat_warn_cd = maxf(0.0, _heat_warn_cd - delta)

	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	var tap_dir: float = 0.0
	if Input.is_action_just_pressed("move_left"):
		tap_dir = -1.0
	elif Input.is_action_just_pressed("move_right"):
		tap_dir = 1.0
	if tap_dir != 0.0:
		if tap_dir == _last_tap_dir and (now_sec - _last_tap_time) <= 0.28:
			try_barrel_roll(tap_dir)
			_last_tap_dir = 0.0
		else:
			_last_tap_dir = tap_dir
			_last_tap_time = now_sec
	if Input.is_action_just_pressed("dodge_roll"):
		var pref_dir: float = 1.0 if ix >= 0.0 else -1.0
		if absf(ix) < 0.1:
			pref_dir = -1.0 if position.x > 0.0 else 1.0
		try_barrel_roll(pref_dir)

	var input_vec := Vector2(ix, iy)
	if input_vec.length() > 1.0:
		input_vec = input_vec.normalized()

	var target_vel := Vector2(input_vec.x * move_speed_x, input_vec.y * move_speed_y)
	if _rolling:
		_roll_elapsed += delta
		var rt: float = clampf(_roll_elapsed / maxf(0.05, roll_duration), 0.0, 1.0)
		var boost_curve: float = sin(PI * rt)
		target_vel.x = _roll_dir * lerpf(move_speed_x, roll_boost_speed, boost_curve)
		_velocity = _velocity.lerp(target_vel, clampf(delta * 18.0, 0.0, 1.0))
		if _roll_elapsed >= roll_duration:
			_rolling = false
	else:
		_velocity = _velocity.lerp(target_vel, clampf(delta * 9.5, 0.0, 1.0))

	position.x = clampf(position.x + _velocity.x * delta, -bounds_x, bounds_x)
	position.y = clampf(position.y + _velocity.y * delta, bounds_y_min, bounds_y_max)

	# Smooth heroic roll banking (or full 360-deg barrel roll spin!) & pitch/aim tilt
	var aim_delta := (_aim_world_target - global_position)
	var yaw_aim := clampf(-aim_delta.x * 0.0045, -0.18, 0.18)
	var pitch_aim := clampf(aim_delta.y * 0.0045, -0.14, 0.14)
	var target_roll := clampf(-_velocity.x * 0.032, -0.46, 0.46)
	var target_pitch := clampf(_velocity.y * 0.022 + pitch_aim, -0.26, 0.26)
	var hover_bob := sin(Time.get_ticks_msec() * 0.0032) * 0.08

	_recoil_z = lerpf(_recoil_z, 0.0, clampf(delta * 16.0, 0.0, 1.0))
	_model_pivot.position = Vector3(0.0, hover_bob, _recoil_z)
	if _rolling:
		var rt: float = clampf(_roll_elapsed / maxf(0.05, roll_duration), 0.0, 1.0)
		var eased_rt: float = 1.0 - pow(1.0 - rt, 2.2)
		_model_pivot.rotation.z = -_roll_dir * TAU * eased_rt
	else:
		_model_pivot.rotation.z = lerpf(_model_pivot.rotation.z, target_roll, clampf(delta * 10.0, 0.0, 1.0))
	_model_pivot.rotation.x = lerpf(_model_pivot.rotation.x, target_pitch, clampf(delta * 10.0, 0.0, 1.0))
	_model_pivot.rotation.y = lerpf(_model_pivot.rotation.y, yaw_aim, clampf(delta * 10.0, 0.0, 1.0))

	# Shield regeneration (rapid continuous recharge while Shield+ buff is active, or after 4.5s safe)
	_time_since_hit += delta
	if shield_boost_timer > 0.0 and shield < max_shield:
		shield = minf(max_shield, shield + 24.0 * delta)
		health_changed.emit(hp, max_hp, shield)
	elif _time_since_hit > 4.5 and shield < max_shield:
		shield = minf(max_shield, shield + 8.0 * delta)
		health_changed.emit(hp, max_hp, shield)

	# Overdrive Homing Missile Salvo (Right-Click or E when Overdrive is 100%)
	if Input.is_action_just_pressed("fire_missile"):
		try_fire_missile_salvo()

	# Weapon firing (Spacebar or Left Mouse Button)
	_fire_cd = maxf(0.0, _fire_cd - delta)
	_pink_beam_tick_cd = maxf(0.0, _pink_beam_tick_cd - delta)
	_pink_beam_sfx_cd = maxf(0.0, _pink_beam_sfx_cd - delta)
	var wants_fire := Input.is_action_pressed("fire") or _force_beam_fire
	if equipped_cannon == "pink_beam":
		_hide_minigun_flashes()
		_stop_minigun_audio(false)
		if wants_fire and not overheated:
			_process_solid_pink_beam(delta)
		else:
			_hide_pink_beams(true)
			var cool_rate_p := 32.0 if not overheated else 40.0
			weapon_heat = maxf(0.0, weapon_heat - cool_rate_p * delta)
			weapon_charge = minf(100.0, weapon_charge + 26.0 * delta)
			if overheated and weapon_heat <= 20.0:
				overheated = false
			weapon_changed.emit(weapon_charge, weapon_heat, overheated)
	elif equipped_cannon == "minigun":
		_hide_pink_beams()
		if wants_fire and not overheated:
			if _sfx != null:
				_sfx.set_minigun_firing(true)
			if _fire_cd <= 0.0:
				_fire_minigun_round()
		else:
			_stop_minigun_audio(true)
			var cool_rate_m := 34.0 if not overheated else 42.0
			weapon_heat = maxf(0.0, weapon_heat - cool_rate_m * delta)
			weapon_charge = minf(100.0, weapon_charge + 28.0 * delta)
			if overheated and weapon_heat <= 20.0:
				overheated = false
			weapon_changed.emit(weapon_charge, weapon_heat, overheated)
	else:
		_hide_pink_beams()
		_hide_minigun_flashes()
		_stop_minigun_audio(false)
		if wants_fire and not overheated and _fire_cd <= 0.0:
			_fire_photon_cannons()
		else:
			# Cool down heat & recharge capacitor smoothly
			var cool_rate := 30.0 if not overheated else 38.0
			weapon_heat = maxf(0.0, weapon_heat - cool_rate * delta)
			weapon_charge = minf(100.0, weapon_charge + 24.0 * delta)
			if overheated and weapon_heat <= 22.0:
				overheated = false
			weapon_changed.emit(weapon_charge, weapon_heat, overheated)

	# Dynamic cannon muzzle flash light decay (no static ship-mounted blue beam meshes!)
	if _pink_beam_active:
		if _muzzle_light != null:
			_muzzle_light.visible = true
			_muzzle_light.light_color = Color(1.0, 0.48, 0.86)
			_muzzle_light.light_energy = 2.6 + sin(Time.get_ticks_msec() * 0.045) * 0.35
	elif _minigun_flash_timer > 0.0:
		_minigun_flash_timer -= delta
		if _muzzle_light != null:
			_muzzle_light.visible = true
			_muzzle_light.light_color = Color(1.0, 0.68, 0.18)
			_muzzle_light.light_energy = 3.4
		if _minigun_flash_timer <= 0.0:
			_hide_minigun_flashes()
	elif _beam_vis_timer > 0.0:
		_beam_vis_timer -= delta
		if _muzzle_light != null:
			_muzzle_light.visible = true
			_muzzle_light.light_color = Color(0.22, 0.78, 1.0)
			_muzzle_light.light_energy = 2.4
	elif _muzzle_light != null:
		_muzzle_light.light_energy = lerpf(_muzzle_light.light_energy, 0.0, clampf(delta * 18.0, 0.0, 1.0))
		_muzzle_light.visible = _muzzle_light.light_energy > 0.05

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_light != null:
			_hit_light.visible = true
			_hit_light.light_energy = 3.5 * (_hit_flash_timer / 0.22)
	elif _hit_light != null and _hit_light.visible:
		_hit_light.light_energy = 0.0
		_hit_light.visible = false

	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
		_model_pivot.visible = (int(_invuln_timer * 14.0) % 2) == 0 or _invuln_timer <= 0.0
	elif not _model_pivot.visible:
		_model_pivot.visible = true

	# Engine flicker subtly at lightspeed (brightens during barrel roll or Overclock!)
	var roll_boost_e: float = 2.6 if _rolling else 0.0
	_engine_light.light_energy = 1.8 + roll_boost_e + sin(Time.get_ticks_msec() * 0.03) * 0.25

func try_barrel_roll(dir_sign: float = 1.0) -> bool:
	if not alive or _rolling or roll_cd_timer > 0.0:
		return false
	_rolling = true
	_roll_elapsed = 0.0
	_roll_dir = 1.0 if dir_sign >= 0.0 else -1.0
	roll_cd_timer = roll_cooldown
	if _sfx != null:
		_sfx.play_barrel_roll()
	barrel_roll_started.emit(_roll_dir)
	print("[PlayerShip] Barrel roll dodge! dir=%.0f (%.2fs invulnerable)" % [_roll_dir, roll_duration])
	return true

func try_fire_missile_salvo() -> bool:
	if not alive or overdrive_charge < 100.0 or _projectiles_parent == null:
		return false
	overdrive_charge = 0.0
	overdrive_changed.emit(overdrive_charge)

	# Collect available live targets so the 6 missiles spread across formations or converge on the Boss!
	var live_targets: Array[Node3D] = []
	if is_instance_valid(_enemies_parent):
		for child in _enemies_parent.get_children():
			if child is Node3D and child.is_in_group("enemies") and (child as Node3D).global_position.z < 2.0:
				live_targets.append(child as Node3D)

	var fan_dirs: Array[Vector3] = [
		Vector3(-0.62,  0.22, -0.75),
		Vector3( 0.62,  0.22, -0.75),
		Vector3(-0.42,  0.46, -0.78),
		Vector3( 0.42,  0.46, -0.78),
		Vector3(-0.36, -0.24, -0.90),
		Vector3( 0.36, -0.24, -0.90),
	]
	for i: int in range(fan_dirs.size()):
		var side_x: float = -1.65 if (i % 2 == 0) else 1.65
		var spawn_pos: Vector3 = _model_pivot.global_transform * Vector3(side_x, 0.05, -0.65)
		var tgt: Node3D = live_targets[i % live_targets.size()] if not live_targets.is_empty() else null
		var m := HomingMissile.new()
		_projectiles_parent.add_child(m)
		m.setup(spawn_pos, fan_dirs[i], _enemies_parent, tgt)
		m.missile_hit.connect(_on_missile_hit)
		shots_fired += 1

	if _sfx != null:
		_sfx.play_missile_launch()
		_sfx.play_missile_launch()
	missile_salvo_fired.emit()
	print("[PlayerShip] OVERDRIVE! Launched 6 Homing Photon Missiles (targets=%d)!" % live_targets.size())
	return true

func _on_laser_hit_enemy(target: Node, hit_pos: Vector3) -> void:
	shots_hit += 1
	player_shot_hit.emit(target, hit_pos, false)

func _on_missile_hit(target: Node, hit_pos: Vector3, _is_boss: bool) -> void:
	shots_hit += 1
	player_shot_hit.emit(target, hit_pos, true)

func _process_solid_pink_beam(delta: float) -> void:
	_pink_beam_active = true
	_pink_beam_hold_time += delta
	_dna_spin_phase += delta * 12.5
	var helix_t: float = clampf((_pink_beam_hold_time - 2.0) / 0.65, 0.0, 1.0)
	var is_dna_merged: bool = _pink_beam_hold_time >= 2.0
	var is_overclock: bool = rapid_fire_timer > 0.0
	if is_overclock:
		weapon_heat = maxf(0.0, weapon_heat - 18.0 * delta)
		weapon_charge = 100.0
	else:
		# Tuned heat buildup (18.5/s -> ~37% at 2.0s DNA lock-in, ~3.4s of extra-powerful DNA super-beam!)
		weapon_heat = minf(100.0, weapon_heat + 18.5 * delta)
		weapon_charge = maxf(30.0, weapon_charge - 12.0 * delta)
		if weapon_heat >= 100.0:
			overheated = true
			_hide_pink_beams(true)
			if _sfx != null:
				_sfx.play_overheat()
			weapon_changed.emit(weapon_charge, weapon_heat, overheated)
			return
		elif weapon_heat >= 80.0 and _heat_warn_cd <= 0.0:
			_heat_warn_cd = 0.30
			if _sfx != null:
				_sfx.play_heat_warn()
	weapon_changed.emit(weapon_charge, weapon_heat, overheated)

	# Start strictly at the front emitter tips of the left/right wing cannons (Z = -0.94 ahead of barrel rails)
	var muzzle_l: Vector3 = _model_pivot.global_transform * Vector3(-1.46, -0.01, -0.94)
	var muzzle_r: Vector3 = _model_pivot.global_transform * Vector3( 1.46, -0.01, -0.94)
	var center_origin: Vector3 = (muzzle_l + muzzle_r) * 0.5
	# Aim directly at the exact 3D crosshair target (never overshooting past it off-crosshair!)
	var end_point: Vector3 = _aim_world_target
	if end_point.z >= center_origin.z - 2.0:
		end_point = center_origin + Vector3.FORWARD * 125.0
	var aim_vec: Vector3 = end_point - center_origin
	var aim_dist: float = maxf(2.0, aim_vec.length())
	var aim_dir: Vector3 = aim_vec / aim_dist
	var hit_target: Node = null

	# 1. Exact Area3D Physics Raycast along the crosshair-directed beam path
	var space := get_world_3d().direct_space_state
	if space != null:
		var ray_end: Vector3 = center_origin + aim_dir * (aim_dist + 4.0)
		var q := PhysicsRayQueryParameters3D.create(center_origin, ray_end)
		q.collide_with_areas = true
		q.collide_with_bodies = false
		var res := space.intersect_ray(q)
		if not res.is_empty():
			var hit_p: Vector3 = res["position"]
			var col_obj: Object = res.get("collider", null)
			if col_obj is Node and hit_p.z < center_origin.z - 1.0:
				var n: Node = col_obj as Node
				var cand: Node = n
				if not cand.has_method("apply_damage") and cand.get_parent() != null and cand.get_parent().has_method("apply_damage"):
					cand = cand.get_parent()
				if cand.is_in_group("enemies") and cand.has_method("apply_damage"):
					hit_target = cand
					end_point = hit_p

	# 2. Secondary tight hit detection along the exact crosshair-directed beam corridor (never pulling beam off-crosshair!)
	if hit_target == null and is_instance_valid(_enemies_parent):
		var best_t: float = aim_dist + 6.0
		var snap_bonus: float = 0.75 if is_dna_merged else 0.0
		for child in _enemies_parent.get_children():
			if child is Node3D and child.is_in_group("enemies") and child.has_method("apply_damage"):
				var ep: Vector3 = (child as Node3D).global_position
				if ep.z >= center_origin.z - 1.5:
					continue
				var rel: Vector3 = ep - center_origin
				var proj_t: float = rel.dot(aim_dir)
				if proj_t > 2.0 and proj_t < best_t:
					var perp_dist: float = (rel - aim_dir * proj_t).length()
					var snap_r: float = (5.8 + snap_bonus) if child.is_in_group("boss") else (2.45 + snap_bonus)
					if perp_dist <= snap_r:
						best_t = proj_t
						hit_target = child
						end_point = center_origin + aim_dir * proj_t

	var pulse_w: float = 1.0 + 0.10 * sin(Time.get_ticks_msec() * 0.052)

	if not is_dna_merged:
		# PHASE 1 (0.0s .. 2.0s): Twin straight solid light-pink beams strictly ahead of wing cannon tips!
		if _pink_dna_root != null:
			_pink_dna_root.visible = false
		if _pink_fusion_node != null:
			_pink_fusion_node.visible = false
		if _pink_merged_beam != null:
			_pink_merged_beam.visible = false

		var pre_charge: float = clampf((_pink_beam_hold_time - 1.45) / 0.55, 0.0, 1.0)
		var muz_s: float = pulse_w * (1.0 + pre_charge * 0.35)
		for pair in [[_pink_beam_l, muzzle_l], [_pink_beam_r, muzzle_r]]:
			var bnode: Node3D = pair[0] as Node3D
			var mpos: Vector3 = pair[1] as Vector3
			var dist: float = maxf(0.5, mpos.distance_to(end_point))
			bnode.visible = true
			bnode.global_position = mpos
			bnode.scale = Vector3.ONE
			bnode.look_at(end_point, Vector3.UP)
			var shaft := bnode.get_node_or_null("BeamShaft") as Node3D
			if shaft != null:
				shaft.visible = true
				shaft.scale = Vector3(pulse_w, pulse_w, dist)
			var muz := bnode.get_node_or_null("MuzzleOrb") as Node3D
			if muz != null:
				muz.scale = Vector3(muz_s, muz_s, muz_s)
	else:
		# PHASE 2 (>= 2.0s): Beams twirl into a 3D DNA double helix with cross-rungs, joining into ONE extra-powerful super-beam!
		# Keep only the glowing unscaled MuzzleOrbs on the wing cannon tips (hide straight shafts).
		var muz_hi: float = pulse_w * 1.12
		for pair in [[_pink_beam_l, muzzle_l], [_pink_beam_r, muzzle_r]]:
			var bnode: Node3D = pair[0] as Node3D
			var mpos: Vector3 = pair[1] as Vector3
			bnode.visible = true
			bnode.global_position = mpos
			bnode.scale = Vector3.ONE
			bnode.look_at(end_point, Vector3.UP)
			var shaft := bnode.get_node_or_null("BeamShaft") as Node3D
			if shaft != null:
				shaft.visible = false
			var muz := bnode.get_node_or_null("MuzzleOrb") as Node3D
			if muz != null:
				muz.scale = Vector3(muz_hi, muz_hi, muz_hi)

		# Orthonormal forward beam coordinate frame starting strictly at the front cannon plane (Z = -0.94)
		var total_dist: float = maxf(3.0, center_origin.distance_to(end_point))
		var f_axis: Vector3 = (end_point - center_origin).normalized()
		var half_span: float = muzzle_l.distance_to(muzzle_r) * 0.5
		var r_raw: Vector3 = (muzzle_r - muzzle_l).normalized()
		var r_axis: Vector3 = (r_raw - f_axis * r_raw.dot(f_axis)).normalized()
		if r_axis.length_squared() < 0.001:
			r_axis = Vector3.RIGHT
		var u_axis: Vector3 = f_axis.cross(r_axis).normalized()

		# Pull the fusion convergence point cleanly ahead of the starfighter so BOTH the DNA braid AND the thick merged super-beam shine!
		var ease_h: float = smoothstep(0.0, 1.0, helix_t)
		var target_merge_dist: float = clampf(total_dist * 0.42, 5.5, 16.5)
		var merge_dist: float = lerpf(total_dist * 0.85, target_merge_dist, ease_h)
		merge_dist = clampf(merge_dist, 2.8, maxf(2.9, total_dist - 2.0))
		var merge_point: Vector3 = center_origin + f_axis * merge_dist

		# Build Strand A & Strand B spiraling 180-deg opposite in a silky-smooth DNA double helix!
		# Blending straight wingtip anchor -> pure sin/cos DNA helix avoids any phase-winding kinks near u=0!
		var is_web_dna: bool = OS.has_feature("web")
		var segs: int = 24 if is_web_dna else 44
		var dna_sides: int = 5 if is_web_dna else 7
		var coil_sides: int = 4 if is_web_dna else 6
		var pts_a := PackedVector3Array()
		var pts_b := PackedVector3Array()
		var rad_core := PackedFloat32Array()
		var rad_body := PackedFloat32Array()
		var rad_aura := PackedFloat32Array()
		pts_a.resize(segs + 1)
		pts_b.resize(segs + 1)
		rad_core.resize(segs + 1)
		rad_body.resize(segs + 1)
		rad_aura.resize(segs + 1)

		var turns: float = 1.85
		for i: int in range(segs + 1):
			var u: float = float(i) / float(segs)
			var d: float = u * merge_dist
			var blend_h: float = smoothstep(0.0, 0.18, u) * ease_h
			# Smoothly narrow from wingtip span (1.46m) into tight DNA double-helix braid tapering to 0 at fusion point
			var cur_rx: float = half_span * pow(1.0 - u, 0.72)
			var cur_ry: float = cur_rx * 0.38
			var ang_b: float = u * turns * TAU - _dna_spin_phase
			var ang_a: float = ang_b + PI
			var straight_a: Vector3 = -r_axis * cur_rx
			var straight_b: Vector3 =  r_axis * cur_rx
			var helix_a: Vector3 = r_axis * (cos(ang_a) * cur_rx) + u_axis * (sin(ang_a) * cur_ry)
			var helix_b: Vector3 = r_axis * (cos(ang_b) * cur_rx) + u_axis * (sin(ang_b) * cur_ry)
			var center_p: Vector3 = center_origin + f_axis * d
			pts_a[i] = center_p + straight_a.lerp(helix_a, blend_h)
			pts_b[i] = center_p + straight_b.lerp(helix_b, blend_h)
			var swell: float = (1.0 + 0.18 * u) * pulse_w
			rad_core[i] = 0.044 * swell
			rad_body[i] = 0.095 * swell
			rad_aura[i] = 0.165 * swell

		# Sleek crackling outer plasma ribbon spiraling tightly around the merged super-beam!
		var merged_len: float = maxf(0.5, total_dist - merge_dist)
		var coil_segs: int = 14 if is_web_dna else 28
		var coil_pts := PackedVector3Array()
		var coil_rad_c := PackedFloat32Array()
		var coil_rad_b := PackedFloat32Array()
		coil_pts.resize(coil_segs + 1)
		coil_rad_c.resize(coil_segs + 1)
		coil_rad_b.resize(coil_segs + 1)
		var coil_span: float = minf(merged_len, 42.0)
		for i: int in range(coil_segs + 1):
			var cu: float = float(i) / float(coil_segs)
			var cd: float = cu * coil_span
			var c_ang: float = cu * 3.5 * TAU - _dna_spin_phase * 1.45
			var c_rad: float = (0.30 + 0.08 * sin(cu * PI)) * ease_h
			coil_pts[i] = merge_point + f_axis * cd + (r_axis * cos(c_ang) + u_axis * sin(c_ang) * 0.65) * c_rad
			var c_fade: float = (1.0 - cu * 0.45) * ease_h
			coil_rad_c[i] = 0.030 * c_fade
			coil_rad_b[i] = 0.068 * c_fade

		# Rebuild procedural DNA ImmediateMeshes cleanly in world space (all vertices strictly ahead of ship!)
		_pink_dna_root.visible = true
		_pink_dna_core_mesh.clear_surfaces()
		_pink_dna_body_mesh.clear_surfaces()
		_pink_dna_aura_mesh.clear_surfaces()

		_pink_dna_core_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_tube_to_mesh(_pink_dna_core_mesh, pts_a, rad_core, dna_sides)
		_append_tube_to_mesh(_pink_dna_core_mesh, pts_b, rad_core, dna_sides)
		if ease_h > 0.12:
			_append_tube_to_mesh(_pink_dna_core_mesh, coil_pts, coil_rad_c, coil_sides)
		# Crisp delicate DNA base-pair cross-rungs flowing forward between Strand A and Strand B!
		var rung_count: int = 4 if is_web_dna else 5
		var rung_phase_off: float = fmod(_dna_spin_phase / (turns * TAU), 1.0 / float(rung_count))
		var rung_rad_c := PackedFloat32Array([0.022 * ease_h, 0.022 * ease_h])
		var rung_rad_b := PackedFloat32Array([0.048 * ease_h, 0.048 * ease_h])
		var rung_pairs: Array[PackedVector3Array] = []
		if ease_h > 0.15:
			for r_i: int in range(rung_count):
				var ru: float = 0.14 + (float(r_i) / float(rung_count)) * 0.74 + rung_phase_off * 0.74
				if ru > 0.89:
					continue
				var idx_f: float = ru * float(segs)
				var i0: int = clampi(int(floor(idx_f)), 0, segs - 1)
				var frac: float = idx_f - float(i0)
				var pa: Vector3 = pts_a[i0].lerp(pts_a[i0 + 1], frac)
				var pb: Vector3 = pts_b[i0].lerp(pts_b[i0 + 1], frac)
				if pa.distance_to(pb) > 0.28:
					var pair_pts := PackedVector3Array([pa, pb])
					rung_pairs.append(pair_pts)
					_append_tube_to_mesh(_pink_dna_core_mesh, pair_pts, rung_rad_c, 4 if is_web_dna else 5)
		_pink_dna_core_mesh.surface_end()

		_pink_dna_body_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_tube_to_mesh(_pink_dna_body_mesh, pts_a, rad_body, dna_sides)
		_append_tube_to_mesh(_pink_dna_body_mesh, pts_b, rad_body, dna_sides)
		if ease_h > 0.12:
			_append_tube_to_mesh(_pink_dna_body_mesh, coil_pts, coil_rad_b, coil_sides)
		for pair_pts: PackedVector3Array in rung_pairs:
			_append_tube_to_mesh(_pink_dna_body_mesh, pair_pts, rung_rad_b, 4 if is_web_dna else 5)
		_pink_dna_body_mesh.surface_end()

		_pink_dna_aura_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_tube_to_mesh(_pink_dna_aura_mesh, pts_a, rad_aura, dna_sides)
		_append_tube_to_mesh(_pink_dna_aura_mesh, pts_b, rad_aura, dna_sides)
		_pink_dna_aura_mesh.surface_end()

		# Position sleek fusion nexus node right where Strand A & Strand B unite!
		if _pink_fusion_node != null:
			_pink_fusion_node.visible = true
			_pink_fusion_node.global_position = merge_point
			_pink_fusion_node.look_at(end_point, Vector3.UP)
			var f_sc: float = (0.68 + 0.42 * ease_h) * (1.0 + 0.12 * sin(_dna_spin_phase * 1.4))
			_pink_fusion_node.scale = Vector3(f_sc, f_sc, f_sc)
			if _pink_fusion_ring != null:
				_pink_fusion_ring.rotation.z = _dna_spin_phase * 1.8

		# Blast ONE massive extra-powerful merged pink super-beam from merge_point strictly forward to end_point!
		if _pink_merged_beam != null:
			_pink_merged_beam.visible = true
			_pink_merged_beam.global_position = merge_point
			_pink_merged_beam.scale = Vector3.ONE
			_pink_merged_beam.look_at(end_point, Vector3.UP)
			var mshaft := _pink_merged_beam.get_node_or_null("BeamShaft") as Node3D
			if mshaft != null:
				var mw: float = lerpf(0.75, 1.15, ease_h) * pulse_w
				mshaft.scale = Vector3(mw, mw, merged_len)

	# Show sizzling rose-pink impact flare right where the solid beam cuts into the target!
	if hit_target != null and _pink_impact_flare != null:
		_pink_impact_flare.visible = true
		_pink_impact_flare.global_position = end_point
		var base_imp: float = 1.45 if is_dna_merged else 0.85
		var fs: float = base_imp + 0.35 * absf(sin(Time.get_ticks_msec() * 0.06))
		_pink_impact_flare.scale = Vector3(fs, fs, fs)
		if _pink_impact_light != null:
			_pink_impact_light.light_energy = 10.5 if is_dna_merged else 6.5
	elif _pink_impact_flare != null:
		_pink_impact_flare.visible = false

	# Continuous beam damage ticks (extra-powerful 2.25x merged DNA beam!) + resonant hum SFX
	if _pink_beam_sfx_cd <= 0.0:
		_pink_beam_sfx_cd = 0.13 if is_dna_merged else 0.14
		if _sfx != null:
			if is_dna_merged:
				_sfx.play_pink_beam_hyper()
			else:
				_sfx.play_pink_beam_pulse()
		_recoil_z = maxf(_recoil_z, 0.09 if is_dna_merged else 0.05)

	var tick_interval: float
	if is_dna_merged:
		tick_interval = 0.044 if is_overclock else 0.062
	else:
		tick_interval = 0.052 if is_overclock else 0.078
	if _pink_beam_tick_cd <= 0.0:
		_pink_beam_tick_cd = tick_interval
		shots_fired += 1
		if hit_target != null and is_instance_valid(hit_target):
			shots_hit += 1
			player_shot_hit.emit(hit_target, end_point, false)
			if is_dna_merged:
				# Joined DNA super-beam deals 2.25x enemy damage (82) and DOUBLE hits (2) per tick on Bosses!
				hit_target.call("apply_damage", 82, end_point)
				if hit_target.is_in_group("boss") and is_instance_valid(hit_target):
					hit_target.call("apply_damage", 82, end_point)
			else:
				hit_target.call("apply_damage", 36, end_point)
		fired_salvo.emit()

func _fire_minigun_round() -> void:
	# Vulcan Rotary Minigun [MK-IX]: Blistering ~22.7 rounds/s alternating twin Gatling tracers (~658 DPS, matching MK-V!)
	var is_overclock: bool = rapid_fire_timer > 0.0
	_fire_cd = 0.030 if is_overclock else 0.044
	_minigun_flash_timer = 0.038
	_recoil_z = maxf(_recoil_z, 0.055)

	if is_overclock:
		weapon_heat = maxf(0.0, weapon_heat - 4.0)
		weapon_charge = 100.0
	else:
		weapon_heat = minf(100.0, weapon_heat + 1.40)
		weapon_charge = maxf(30.0, weapon_charge - 0.72)
		if weapon_heat >= 100.0:
			overheated = true
			_hide_minigun_flashes()
			_stop_minigun_audio(true)
			if _sfx != null:
				_sfx.play_overheat()
		elif weapon_heat >= 80.0 and _heat_warn_cd <= 0.0:
			_heat_warn_cd = 0.28
			if _sfx != null:
				_sfx.play_heat_warn()
	weapon_changed.emit(weapon_charge, weapon_heat, overheated)

	if _sfx != null:
		_sfx.play_minigun_shot()

	_minigun_toggle = not _minigun_toggle
	var side_x: float = -1.46 if _minigun_toggle else 1.46
	# Show dancing fiery muzzle fire burst right at the active firing barrel (and brief ember trail on the other!)
	if _minigun_flash_l != null:
		_minigun_flash_l.visible = true
		_minigun_flash_l.rotation.z = randf_range(0.0, TAU)
		if _minigun_toggle:
			var sc_l: float = randf_range(0.88, 1.32)
			_minigun_flash_l.scale = Vector3(sc_l, sc_l, sc_l * randf_range(0.95, 1.38))
		else:
			var sc_ld: float = randf_range(0.38, 0.58)
			_minigun_flash_l.scale = Vector3(sc_ld, sc_ld, sc_ld)
	if _minigun_flash_r != null:
		_minigun_flash_r.visible = true
		_minigun_flash_r.rotation.z = randf_range(0.0, TAU)
		if not _minigun_toggle:
			var sc_r: float = randf_range(0.88, 1.32)
			_minigun_flash_r.scale = Vector3(sc_r, sc_r, sc_r * randf_range(0.95, 1.38))
		else:
			var sc_rd: float = randf_range(0.38, 0.58)
			_minigun_flash_r.scale = Vector3(sc_rd, sc_rd, sc_rd)

	if _projectiles_parent != null:
		var muzzle_world: Vector3 = _model_pivot.global_transform * Vector3(side_x, -0.01, -0.96)
		var base_dir: Vector3 = (_aim_world_target - muzzle_world).normalized()
		if base_dir.length_squared() < 0.001 or base_dir.z > -0.15:
			base_dir = Vector3.FORWARD
		# Pinpoint rotary barrel dispersion aimed directly at the crosshair!
		var spread := Vector3(randf_range(-0.003, 0.003), randf_range(-0.003, 0.003), 0.0)
		var dir: Vector3 = (base_dir + spread).normalized()
		var bolt := LaserBolt.new()
		_projectiles_parent.add_child(bolt)
		bolt.setup(muzzle_world, dir, false, 29, 240.0, "minigun_tracer")
		bolt.enemy_hit.connect(_on_laser_hit_enemy)
		shots_fired += 1

	fired_salvo.emit()

func _fire_photon_cannons() -> void:
	var is_overclock: bool = rapid_fire_timer > 0.0
	_fire_cd = fire_interval * (0.60 if is_overclock else 1.0)
	_beam_vis_timer = 0.09
	_recoil_z = 0.15

	if is_overclock:
		weapon_heat = maxf(0.0, weapon_heat - 10.0)
		weapon_charge = 100.0
	else:
		weapon_heat = minf(100.0, weapon_heat + 6.5)
		weapon_charge = maxf(32.0, weapon_charge - 3.2)
		if weapon_heat >= 100.0:
			overheated = true
			if _sfx != null:
				_sfx.play_overheat()
		elif weapon_heat >= 80.0 and _heat_warn_cd <= 0.0:
			_heat_warn_cd = 0.28
			if _sfx != null:
				_sfx.play_heat_warn()
	weapon_changed.emit(weapon_charge, weapon_heat, overheated)

	if _sfx != null:
		_sfx.play_player_laser()

	# Spawn twin converging Heavy Photon Pulse Bolts from Left & Right MK-V wing cannons straight toward the crosshair!
	if _projectiles_parent != null:
		var offsets: Array[Vector3] = [Vector3(-1.46, -0.01, -0.94), Vector3(1.46, -0.01, -0.94)]
		for local_off: Vector3 in offsets:
			var muzzle_world: Vector3 = _model_pivot.global_transform * local_off
			var dir: Vector3 = (_aim_world_target - muzzle_world).normalized()
			if dir.length_squared() < 0.001 or dir.z > -0.15:
				dir = Vector3.FORWARD
			var bolt := LaserBolt.new()
			_projectiles_parent.add_child(bolt)
			bolt.setup(muzzle_world, dir, false, bolt_damage, bolt_speed)
			bolt.enemy_hit.connect(_on_laser_hit_enemy)
			shots_fired += 1

	fired_salvo.emit()

func apply_damage(raw_damage: int, _hit_pos: Vector3) -> void:
	if not alive or cutscene_invuln or _invuln_timer > 0.0 or _rolling:
		return
	_time_since_hit = 0.0
	_hit_flash_timer = 0.22

	# Shield mitigates incoming damage & drains (Shield+ buff cuts damage in half again!)
	var actual_hp_dmg := raw_damage
	if shield > 0.0:
		var shield_drain := minf(shield, 5.0 if shield_boost_timer > 0.0 else 10.0)
		shield = maxf(0.0, shield - shield_drain)
		var dmg_mult: float = 0.30 if shield_boost_timer > 0.0 else 0.55
		actual_hp_dmg = int(round(float(raw_damage) * dmg_mult))
	hp = max(0, hp - actual_hp_dmg)

	if _sfx != null:
		_sfx.play_hit()

	health_changed.emit(hp, max_hp, shield)
	player_hit.emit(actual_hp_dmg, hp)
	print("[PlayerShip] Hit for %d HP! HP=%d/%d Shield=%.0f%%" % [actual_hp_dmg, hp, max_hp, shield])

	if hp <= 0:
		lives = maxi(0, lives - 1)
		lives_changed.emit(lives)
		if lives > 0:
			var lost_pos: Vector3 = global_position
			hp = max_hp
			shield = max_shield
			weapon_heat = 0.0
			overheated = false
			_time_since_hit = 99.0
			_invuln_timer = respawn_invuln_duration
			if _sfx != null:
				_sfx.play_life_lost()
			health_changed.emit(hp, max_hp, shield)
			weapon_changed.emit(weapon_charge, weapon_heat, overheated)
			life_lost.emit(lives, lost_pos)
			print("[PlayerShip] Life lost! Respawning with full HP/Shield (%d lives remaining)." % lives)
		else:
			alive = false
			_hide_pink_beams()
			_hide_minigun_flashes()
			_stop_minigun_audio(false)
			_model_pivot.visible = true
			player_died.emit()
			print("[PlayerShip] MISSION FAILED — 0 lives remaining, Starfighter destroyed!")

func add_life(amount: int = 1) -> void:
	if not alive:
		return
	lives += amount
	if _sfx != null:
		_sfx.play_one_up()
	lives_changed.emit(lives)
	life_gained.emit(lives)
	print("[PlayerShip] Collected 1UP Bonus! +%d life -> Lives=%d" % [amount, lives])

func heal_percent(pct: float = 0.25) -> int:
	if not alive:
		return 0
	var raw_heal: int = int(round(float(max_hp) * pct))
	var old_hp: int = hp
	hp = mini(max_hp, hp + raw_heal)
	var gained: int = hp - old_hp
	if _sfx != null:
		_sfx.play_heal_pickup()
	health_changed.emit(hp, max_hp, shield)
	player_healed.emit(raw_heal, hp, max_hp)
	print("[PlayerShip] Collected Health Booster Pod! +%d HP (+%d%%) -> HP=%d/%d (actual gained=%d)" % [
		raw_heal, int(round(pct * 100.0)), hp, max_hp, gained
	])
	return gained
