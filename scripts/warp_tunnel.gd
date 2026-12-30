class_name WarpTunnel
extends Node3D

@export var streak_count: int = 48
@export var tunnel_length: float = 240.0
@export var z_near: float = 20.0
@export var min_radius: float = 24.0
@export var max_radius: float = 82.0
@export var base_speed: float = 205.0

var _mmi: MultiMeshInstance3D
var _streak_mat: StandardMaterial3D
var _positions: PackedVector3Array
var _speeds: PackedFloat32Array
var _lengths: PackedFloat32Array
var _thicknesses: PackedFloat32Array
var _parallax_offset := Vector2.ZERO
var _warp_factor: float = 1.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 20261227
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "WarpStreaksMultiMesh"
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mmi)

	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)

	_streak_mat = StandardMaterial3D.new()
	_streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_streak_mat.vertex_color_use_as_albedo = true
	_streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_streak_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_streak_mat.albedo_color = Color(0.90, 1.08, 1.35, 0.38)
	box.material = _streak_mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = streak_count
	mm.mesh = box
	_mmi.multimesh = mm

	_positions.resize(streak_count)
	_speeds.resize(streak_count)
	_lengths.resize(streak_count)
	_thicknesses.resize(streak_count)

	for i in range(streak_count):
		_init_streak(i, true)
		_apply_instance(i)

func _init_streak(i: int, random_z: bool) -> void:
	var ang := _rng.randf_range(0.0, TAU)
	var rad := lerpf(min_radius, max_radius, pow(_rng.randf(), 0.72))
	var z := _rng.randf_range(z_near - tunnel_length, z_near) if random_z else (z_near - tunnel_length - _rng.randf_range(0.0, 40.0))
	_positions[i] = Vector3(cos(ang) * rad, sin(ang) * rad, z)
	_speeds[i] = base_speed * _rng.randf_range(0.65, 1.45)
	_lengths[i] = _rng.randf_range(4.5, 12.5)
	_thicknesses[i] = _rng.randf_range(0.012, 0.036)

	# Palette matching reference screenshot: subtle blue-white, cyan, and soft violet peripheral streaks
	var pick := _rng.randf()
	var col: Color
	if pick < 0.48:
		col = Color(0.55, 0.82, 1.0, _rng.randf_range(0.35, 0.68))
	elif pick < 0.78:
		col = Color(0.92, 0.96, 1.0, _rng.randf_range(0.42, 0.72))
	else:
		col = Color(0.62, 0.45, 1.0, _rng.randf_range(0.30, 0.62))
	_mmi.multimesh.set_instance_color(i, col)

func _apply_instance(i: int) -> void:
	var p := _positions[i]
	var t := _thicknesses[i]
	var l := _lengths[i] * maxf(0.05, _warp_factor)
	var xform := Transform3D(Basis.from_scale(Vector3(t, t, l)), Vector3(p.x + _parallax_offset.x, p.y + _parallax_offset.y, p.z))
	_mmi.multimesh.set_instance_transform(i, xform)

func set_parallax(offset_xy: Vector2) -> void:
	_parallax_offset = offset_xy

func set_warp_factor(factor: float) -> void:
	_warp_factor = clampf(factor, 0.0, 1.0)
	if _streak_mat != null:
		_streak_mat.albedo_color = Color(0.90, 1.08, 1.35, 0.38 * _warp_factor)
	if _mmi != null:
		_mmi.visible = _warp_factor > 0.005

func _process(delta: float) -> void:
	if _mmi == null or _mmi.multimesh == null or _warp_factor <= 0.005:
		return
	for i in range(streak_count):
		var p := _positions[i]
		p.z += _speeds[i] * _warp_factor * delta
		if p.z > z_near:
			_init_streak(i, false)
		else:
			_positions[i] = p
		_apply_instance(i)
