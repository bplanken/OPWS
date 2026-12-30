class_name VfxMatHelper
extends RefCounted

static var _plume_shader: Shader = null
static var _fireball_shader: Shader = null
static var _halo_shader: Shader = null

static func _ensure_shaders() -> void:
	if _plume_shader == null:
		_plume_shader = load("res://shaders/vfx_plume.gdshader")
	if _fireball_shader == null:
		_fireball_shader = load("res://shaders/vfx_fireball_web.gdshader" if OS.has_feature("web") else "res://shaders/vfx_fireball.gdshader")
	if _halo_shader == null:
		_halo_shader = load("res://shaders/vfx_halo.gdshader")

static func _make_plume_mat(mesh: Mesh, col_hot: Color, col_mid: Color, col_tip: Color, strength: float, opacity: float, hot_at_max: bool, edge_min: float = 0.25, scroll: float = 10.0) -> ShaderMaterial:
	_ensure_shaders()
	var mat := ShaderMaterial.new()
	mat.shader = _plume_shader
	var aabb := mesh.get_aabb()
	var sz := aabb.size
	var axis_mode := 2
	var a_min := aabb.position.z
	var a_max := aabb.end.z
	if sz.y >= sz.x and sz.y >= sz.z:
		axis_mode = 1
		a_min = aabb.position.y
		a_max = aabb.end.y
	elif sz.x >= sz.y and sz.x >= sz.z:
		axis_mode = 0
		a_min = aabb.position.x
		a_max = aabb.end.x
	mat.set_shader_parameter("col_hot", Vector3(col_hot.r, col_hot.g, col_hot.b))
	mat.set_shader_parameter("col_mid", Vector3(col_mid.r, col_mid.g, col_mid.b))
	mat.set_shader_parameter("col_tip", Vector3(col_tip.r, col_tip.g, col_tip.b))
	mat.set_shader_parameter("emission_strength", strength)
	mat.set_shader_parameter("opacity", opacity)
	mat.set_shader_parameter("axis_mode", axis_mode)
	mat.set_shader_parameter("axis_min", a_min)
	mat.set_shader_parameter("axis_max", a_max)
	mat.set_shader_parameter("flip_axis", not hot_at_max)
	mat.set_shader_parameter("edge_min", edge_min)
	mat.set_shader_parameter("scroll_speed", scroll)
	return mat

static func _make_halo_mat(col: Color, strength: float, falloff: float, max_alpha: float) -> ShaderMaterial:
	_ensure_shaders()
	var mat := ShaderMaterial.new()
	mat.shader = _halo_shader
	mat.set_shader_parameter("glow_color", Vector3(col.r, col.g, col.b))
	mat.set_shader_parameter("emission_strength", strength)
	mat.set_shader_parameter("falloff_power", falloff)
	mat.set_shader_parameter("max_alpha", max_alpha)
	return mat

static func _make_fireball_mat(hot_strength: float, smoke_amt: float, disp_amt: float = 0.36) -> ShaderMaterial:
	_ensure_shaders()
	var mat := ShaderMaterial.new()
	mat.shader = _fireball_shader
	mat.set_shader_parameter("progress", 0.28)
	mat.set_shader_parameter("hot_strength", hot_strength)
	mat.set_shader_parameter("smoke_density", clampf(smoke_amt + 0.35, 0.25, 0.95))
	mat.set_shader_parameter("displace_amount", clampf(disp_amt, 0.15, 0.55))
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 50.0))
	return mat

static func _make_additive_std(col: Color, strength: float, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(col.r * strength, col.g * strength, col.b * strength, alpha)
	return mat

static func _apply_pbr_by_name(mi: MeshInstance3D, palette: Dictionary, max_energy: float) -> void:
	for s in range(mi.get_surface_override_material_count()):
		var mat := mi.get_active_material(s)
		if mat is StandardMaterial3D:
			var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			var mname := mat.resource_name
			var changed := false
			if sm.emission_enabled and sm.emission_energy_multiplier > max_energy:
				sm.emission_energy_multiplier = max_energy
				changed = true
			if palette.has(mname):
				var spec: Array = palette[mname]
				sm.albedo_color = spec[0]
				sm.metallic = spec[1]
				sm.roughness = spec[2]
				changed = true
			if changed:
				mi.set_surface_override_material(s, sm)

static func _create_mirrored_x_mesh(src_mesh: Mesh) -> ArrayMesh:
	## Creates a true X-mirrored ArrayMesh with properly reversed triangle winding and mirrored normals.
	var dst := ArrayMesh.new()
	for s in range(src_mesh.get_surface_count()):
		var arrays := src_mesh.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in range(verts.size()):
			verts[i].x = -verts[i].x
		arrays[Mesh.ARRAY_VERTEX] = verts

		if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in range(norms.size()):
				norms[i].x = -norms[i].x
			arrays[Mesh.ARRAY_NORMAL] = norms

		if arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
			var tangs: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
			var idx := 0
			while idx + 3 < tangs.size():
				tangs[idx] = -tangs[idx]
				tangs[idx + 3] = -tangs[idx + 3]
				idx += 4
			arrays[Mesh.ARRAY_TANGENT] = tangs

		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
			var inds: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var k := 0
			while k + 2 < inds.size():
				var tmp := inds[k + 1]
				inds[k + 1] = inds[k + 2]
				inds[k + 2] = tmp
				k += 3
			arrays[Mesh.ARRAY_INDEX] = inds

		dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := src_mesh.surface_get_material(s)
		if mat != null:
			dst.surface_set_material(dst.get_surface_count() - 1, mat)
	return dst

static func _ensure_starfighter_symmetry(root: Node) -> void:
	## If starfighter.glb was exported without applying Blender's X-Mirror modifier, synthesize the missing -X wing/engine/pod twins!
	var existing: Array[MeshInstance3D] = []
	for child in root.find_children("*", "MeshInstance3D", true, false):
		if child is MeshInstance3D:
			existing.append(child as MeshInstance3D)
	for mi in existing:
		if mi.mesh == null:
			continue
		var aabb := mi.mesh.get_aabb()
		# Strictly on the +X side (missing its -X mirror partner!)
		if aabb.position.x > 0.05 and aabb.end.x > 0.25:
			var mirror_mi := MeshInstance3D.new()
			mirror_mi.name = mi.name + "_MirrorL"
			mirror_mi.mesh = _create_mirrored_x_mesh(mi.mesh)
			mirror_mi.transform = mi.transform
			mirror_mi.position.x = -mi.position.x
			mi.get_parent().add_child(mirror_mi)

static func upgrade_starfighter_vfx(root: Node) -> Dictionary:
	## Repairs any unapplied X-mirror halves, upgrades Blender glTF VFX, and restores titanium/gunmetal PBR materials on starfighter.glb!
	_ensure_starfighter_symmetry(root)
	var hull_palette := {
		"Mat_Hull_Titanium":   [Color(0.32, 0.36, 0.42), 0.80, 0.34],
		"Mat_Hull_LightArmor": [Color(0.48, 0.53, 0.59), 0.82, 0.28],
		"Mat_Hull_Gunmetal":   [Color(0.16, 0.19, 0.23), 0.86, 0.36],
		"Mat_Hull_DarkMech":   [Color(0.06, 0.07, 0.09), 0.88, 0.44],
		"Mat_Nozzle_Titanium": [Color(0.22, 0.17, 0.13), 0.90, 0.30],
		"Mat_Canopy_Glass":    [Color(0.03, 0.08, 0.15), 0.35, 0.06],
	}
	var beam_nodes: Array[Node3D] = []
	var engine_nodes: Array[Node3D] = []
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := mi.name
		if "VFX_AfterburnerCore" in nm:
			mi.material_override = _make_plume_mat(mi.mesh, Color(1.0, 0.96, 0.72), Color(1.0, 0.65, 0.14), Color(1.0, 0.30, 0.02), 3.4, 0.88, false, 0.38, 16.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			engine_nodes.append(mi)
		elif "VFX_AfterburnerOrange" in nm:
			mi.material_override = _make_plume_mat(mi.mesh, Color(1.0, 0.48, 0.06), Color(1.0, 0.24, 0.02), Color(0.75, 0.08, 0.01), 2.2, 0.45, false, 0.20, 12.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			engine_nodes.append(mi)
		elif "VFX_WarpPlasmaTrail" in nm:
			mi.material_override = _make_plume_mat(mi.mesh, Color(0.24, 0.74, 1.0), Color(0.06, 0.42, 0.96), Color(0.02, 0.14, 0.55), 1.6, 0.28, false, 0.14, 18.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.scale = Vector3(1.0, 1.0, 0.65)
			engine_nodes.append(mi)
		elif "VFX_PhotonBeam_Core" in nm:
			mi.material_override = _make_additive_std(Color(0.84, 0.97, 1.0), 3.2, 0.94)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam_nodes.append(mi)
		elif "VFX_PhotonBeam_Mid" in nm:
			mi.material_override = _make_additive_std(Color(0.10, 0.62, 1.0), 2.2, 0.48)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam_nodes.append(mi)
		elif "VFX_PhotonBeam_Outer" in nm:
			mi.material_override = _make_additive_std(Color(0.04, 0.38, 1.0), 1.4, 0.22)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam_nodes.append(mi)
		elif "VFX_MuzzleHalo" in nm:
			mi.material_override = _make_halo_mat(Color(0.26, 0.82, 1.0), 4.2, 3.2, 0.76)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam_nodes.append(mi)
		else:
			_apply_pbr_by_name(mi, hull_palette, 3.2)
	return {"beams": beam_nodes, "engines": engine_nodes}

static func upgrade_enemy_vfx(root: Node) -> void:
	## Upgrades Blender glTF VFX + restores warm cream/charcoal/cobalt PBR materials on enemy_catamaran_ship.glb!
	var enemy_palette := {
		"Mat_Enemy_CreamArmor":   [Color(0.74, 0.69, 0.60), 0.20, 0.40],
		"Mat_Enemy_LightGrey":    [Color(0.46, 0.44, 0.41), 0.36, 0.38],
		"Mat_Enemy_DarkFrame":    [Color(0.07, 0.08, 0.10), 0.82, 0.44],
		"Mat_Enemy_Gunmetal":     [Color(0.20, 0.22, 0.25), 0.85, 0.35],
		"Mat_Enemy_CobaltAccent": [Color(0.09, 0.26, 0.65), 0.55, 0.32],
		"Mat_Enemy_RedAccent":    [Color(0.60, 0.09, 0.07), 0.35, 0.38],
		"Mat_Enemy_CanopyGlass":  [Color(0.03, 0.07, 0.14), 0.35, 0.06],
	}
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := mi.name
		if "VFX_IonPlume" in nm:
			mi.material_override = _make_plume_mat(mi.mesh, Color(0.86, 0.99, 1.0), Color(0.15, 0.92, 1.0), Color(0.02, 0.48, 0.78), 3.6, 0.85, true, 0.32, 14.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_IonTrail" in nm:
			mi.material_override = _make_plume_mat(mi.mesh, Color(0.20, 0.92, 1.0), Color(0.06, 0.68, 0.95), Color(0.01, 0.26, 0.58), 2.0, 0.38, true, 0.14, 16.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_LaserBeam" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.92, 0.78), 4.2, 0.95)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_LaserMid" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.16, 0.04), 2.8, 0.52)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_LaserOut" in nm:
			mi.material_override = _make_additive_std(Color(0.95, 0.05, 0.01), 1.6, 0.25)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_MuzzleFlash" in nm:
			mi.material_override = _make_halo_mat(Color(1.0, 0.20, 0.04), 4.2, 3.4, 0.72)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_Explo_CoreFlash" in nm:
			mi.material_override = _make_halo_mat(Color(1.0, 0.86, 0.48), 5.5, 3.8, 0.82)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_Explo_Fireball_1" in nm or "VFX_Explo_Fireball_2" in nm:
			mi.material_override = _make_fireball_mat(4.2, 0.22, 0.85)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_Explo_Fireball_3" in nm:
			mi.material_override = _make_fireball_mat(3.0, 0.38, 0.95)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_Explo_Shockwave" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.48, 0.08), 2.8, 0.38)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_Explo_Sparks" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.68, 0.18), 4.0, 0.90)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			_apply_pbr_by_name(mi, enemy_palette, 3.2)

static func upgrade_boss_vfx(root: Node) -> void:
	## Upgrades Blender glTF VFX + brightens dark slate/titanium PBR & glowing violet cloaking materials so Onyx Boss reads crisply in deep space!
	var boss_palette := {
		"Mat_Onyx_StealthHull":    [Color(0.22, 0.26, 0.34), 0.50, 0.34],
		"Mat_Onyx_ArmorDark":      [Color(0.11, 0.14, 0.19), 0.60, 0.38],
		"Mat_Onyx_ArmorHighlight": [Color(0.35, 0.41, 0.52), 0.54, 0.28],
		"Mat_Onyx_CopperConduit":  [Color(0.75, 0.40, 0.18), 0.70, 0.30],
		"Mat_Onyx_BridgeGlass":    [Color(0.05, 0.10, 0.20), 0.28, 0.08],
	}
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := mi.name
		if "VFX_RedOrb_" in nm and "_Core" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.28, 0.10), 4.2, 0.96)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_RedOrb_" in nm and "_Halo" in nm:
			mi.material_override = _make_halo_mat(Color(1.0, 0.08, 0.02), 4.6, 2.2, 0.72)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_GreenBolt_" in nm and "_Core" in nm:
			mi.material_override = _make_additive_std(Color(0.65, 1.0, 0.50), 4.2, 0.96)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_GreenBolt_" in nm and "_Halo" in nm:
			mi.material_override = _make_additive_std(Color(0.08, 1.0, 0.20), 2.8, 0.48)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif ("VFX_HullExplo_" in nm or "VFX_BossMainExplo" in nm) and "_Core" in nm:
			mi.material_override = _make_fireball_mat(4.8, 0.18, 0.82)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif ("VFX_HullExplo_" in nm or "VFX_BossMainExplo" in nm) and "_Cloud" in nm:
			mi.material_override = _make_fireball_mat(3.4, 0.42, 0.96)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "_Ring" in nm or "VFX_BossShockRing2" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.46, 0.08), 3.0, 0.42)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "Onyx_Debris_" in nm:
			var dmat := StandardMaterial3D.new()
			dmat.albedo_color = Color(0.22, 0.24, 0.30)
			dmat.metallic = 0.65
			dmat.roughness = 0.36
			dmat.emission_enabled = true
			dmat.emission = Color(1.0, 0.34, 0.05)
			dmat.emission_energy_multiplier = 1.6
			mi.material_override = dmat
		elif "CloakingEmitterMatrices" in nm:
			var cmat := StandardMaterial3D.new()
			cmat.albedo_color = Color(0.09, 0.16, 0.42)
			cmat.metallic = 0.35
			cmat.roughness = 0.16
			cmat.emission_enabled = true
			cmat.emission = Color(0.22, 0.38, 1.0)
			cmat.emission_energy_multiplier = 1.45
			mi.material_override = cmat
		elif "CloakingEmitterGlowEdges" in nm:
			var emat := StandardMaterial3D.new()
			emat.albedo_color = Color(0.45, 0.72, 1.0)
			emat.emission_enabled = true
			emat.emission = Color(0.38, 0.66, 1.0)
			emat.emission_energy_multiplier = 2.6
			mi.material_override = emat
		elif "ThrusterPlasmaCores" in nm:
			var pmat := StandardMaterial3D.new()
			pmat.albedo_color = Color(0.35, 0.45, 1.0)
			pmat.emission_enabled = true
			pmat.emission = Color(0.38, 0.48, 1.0)
			pmat.emission_energy_multiplier = 3.5
			mi.material_override = pmat
		elif "MultispectralOptics" in nm or "BridgeGlowSlit" in nm:
			var omat := StandardMaterial3D.new()
			omat.albedo_color = Color(0.45, 0.92, 1.0)
			omat.emission_enabled = true
			omat.emission = Color(0.32, 0.85, 1.0)
			omat.emission_energy_multiplier = 3.0
			mi.material_override = omat
		elif "AmberIndicators" in nm:
			var amat := StandardMaterial3D.new()
			amat.albedo_color = Color(1.0, 0.56, 0.14)
			amat.emission_enabled = true
			amat.emission = Color(1.0, 0.46, 0.08)
			amat.emission_energy_multiplier = 2.8
			mi.material_override = amat
		else:
			_apply_pbr_by_name(mi, boss_palette, 3.2)

static func upgrade_mantis_vfx(root: Node) -> void:
	## Upgrades Blender glTF VFX + crisp cream / matte dark-EW / crimson PBR materials on razor03_mantis_veil.glb!
	var mantis_palette := {
		"Mat_Mantis_CreamArmor":  [Color(0.80, 0.74, 0.62), 0.14, 0.40],
		"Mat_Mantis_CreamTrim":   [Color(0.60, 0.55, 0.47), 0.24, 0.44],
		"Mat_Mantis_DarkEW":      [Color(0.06, 0.07, 0.09), 0.26, 0.54],
		"Mat_Mantis_DarkMech":    [Color(0.05, 0.06, 0.08), 0.80, 0.36],
		"Mat_Mantis_Gunmetal":    [Color(0.18, 0.21, 0.25), 0.84, 0.32],
		"Mat_Mantis_Crimson":     [Color(0.56, 0.08, 0.06), 0.22, 0.36],
		"Mat_Mantis_CanopyGlass": [Color(0.02, 0.06, 0.12), 0.30, 0.06],
	}
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := mi.name
		if "VFX_IonPlume" in nm:
			mi.material_override = _make_plume_mat(mi.mesh, Color(0.84, 0.98, 1.0), Color(0.18, 0.86, 1.0), Color(0.04, 0.38, 0.88), 3.8, 0.86, true, 0.32, 16.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_LaserBeam_" in nm:
			mi.material_override = _make_additive_std(Color(0.96, 0.86, 1.0), 4.4, 0.96)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_LaserMid_" in nm:
			mi.material_override = _make_additive_std(Color(0.74, 0.16, 1.0), 3.0, 0.54)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_MuzzleFlash_" in nm:
			mi.material_override = _make_halo_mat(Color(0.78, 0.22, 1.0), 4.6, 3.0, 0.78)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_Explo_CoreFlash" in nm:
			mi.material_override = _make_halo_mat(Color(1.0, 0.88, 0.52), 5.5, 3.8, 0.84)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_Explo_Fireball_" in nm:
			mi.material_override = _make_fireball_mat(4.2, 0.26, 0.88)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_Explo_Shockwave" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.50, 0.12), 2.8, 0.42)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			_apply_pbr_by_name(mi, mantis_palette, 3.8)

static func upgrade_astraea_vfx(root: Node) -> void:
	## Upgrades metallic jade-teal/gold PBR materials, glowing Quantum Ring, white light beams, pink laser circles & explosion VFX on astraea_boss_cruiser.glb!
	var astraea_palette := {
		"Mat_Astraea_TealHull":    [Color(0.11, 0.34, 0.36), 0.72, 0.28],
		"Mat_Astraea_TealDark":    [Color(0.06, 0.18, 0.21), 0.76, 0.34],
		"Mat_Astraea_GoldTrim":    [Color(0.86, 0.68, 0.34), 0.88, 0.24],
		"Mat_Astraea_BronzeFrame": [Color(0.42, 0.33, 0.20), 0.82, 0.32],
		"Mat_Astraea_EngineSteel": [Color(0.24, 0.30, 0.35), 0.82, 0.28],
		"Mat_Astraea_DarkMech":    [Color(0.12, 0.15, 0.19), 0.72, 0.36],
		"Mat_Astraea_BridgeGlass": [Color(0.05, 0.12, 0.20), 0.30, 0.08],
	}
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := mi.name
		if "VFX_WhiteBeam_" in nm and "_CoreMesh" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 1.0, 1.0), 5.2, 0.98)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_WhiteBeam_" in nm and "_HaloMesh" in nm:
			mi.material_override = _make_additive_std(Color(0.86, 0.95, 1.0), 2.8, 0.38)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_WhiteMuzzle_" in nm:
			mi.material_override = _make_additive_std(Color(0.96, 0.99, 1.0), 4.6, 0.90)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_PinkCircle_" in nm and "_OuterRing" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.06, 0.56), 4.2, 0.96)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_PinkCircle_" in nm and "_CoreRing" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.62, 0.92), 5.0, 0.98)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_PinkCircle_" in nm and "_AuraRing" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.08, 0.58), 2.4, 0.36)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_PinkMuzzle_" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.28, 0.74), 4.6, 0.90)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif ("VFX_HullExplo_" in nm or "VFX_MainReactor_" in nm) and "_CoreMesh" in nm:
			mi.material_override = _make_fireball_mat(4.8, 0.18, 0.80)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif ("VFX_HullExplo_" in nm or "VFX_MainReactor_" in nm) and "_CloudMesh" in nm:
			mi.material_override = _make_fireball_mat(3.6, 0.42, 0.95)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif ("VFX_HullExplo_" in nm or "VFX_MainReactor_" in nm) and "_ShockMesh" in nm:
			mi.material_override = _make_additive_std(Color(1.0, 0.42, 0.08), 3.2, 0.46)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif "VFX_HullExplo_" in nm and "_DebrisMesh" in nm:
			var dmat := StandardMaterial3D.new()
			dmat.albedo_color = Color(0.14, 0.18, 0.20)
			dmat.metallic = 0.72
			dmat.roughness = 0.34
			dmat.emission_enabled = true
			dmat.emission = Color(1.0, 0.36, 0.06)
			dmat.emission_energy_multiplier = 2.2
			mi.material_override = dmat
		elif "Astraea_QuantumCore_" in nm:
			var qmat := StandardMaterial3D.new()
			qmat.albedo_color = Color(1.0, 0.86, 0.42)
			qmat.emission_enabled = true
			qmat.emission = Color(1.0, 0.76, 0.22)
			qmat.emission_energy_multiplier = 4.6
			mi.material_override = qmat
		elif "Astraea_Bridge_GoldWindow" in nm or "Astraea_Bridge_GlowTrim" in nm:
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(1.0, 0.84, 0.38)
			bmat.emission_enabled = true
			bmat.emission = Color(1.0, 0.78, 0.28)
			bmat.emission_energy_multiplier = 3.2
			mi.material_override = bmat
		elif "Astraea_EngineCoreGlow_" in nm or "Astraea_EngineIntakeGlow_" in nm or "Astraea_EngineMidGlow_" in nm or "Astraea_ForwardScanner_Glow" in nm or "Astraea_ProngOpticCore_" in nm or "Astraea_AftWingCannonGlow_" in nm or "Astraea_HangarBay_Light" in nm:
			var cmat := StandardMaterial3D.new()
			cmat.albedo_color = Color(0.42, 0.96, 1.0)
			cmat.emission_enabled = true
			cmat.emission = Color(0.24, 0.92, 1.0)
			cmat.emission_energy_multiplier = 3.8
			mi.material_override = cmat
		else:
			_apply_pbr_by_name(mi, astraea_palette, 3.6)
