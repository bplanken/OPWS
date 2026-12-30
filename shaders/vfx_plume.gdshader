shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform vec3 col_hot : source_color = vec3(1.0, 0.95, 0.72);
uniform vec3 col_mid : source_color = vec3(1.0, 0.55, 0.12);
uniform vec3 col_tip : source_color = vec3(0.15, 0.58, 1.0);
uniform float emission_strength : hint_range(0.1, 40.0) = 6.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.75;
uniform float axis_min = -14.2;
uniform float axis_max = -4.2;
uniform int axis_mode = 2; // 0=X, 1=Y, 2=Z (glTF converts Blender Y to -Z!)
uniform bool flip_axis = false;
uniform float edge_min : hint_range(0.0, 1.0) = 0.28;
uniform float scroll_speed = 8.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float coord = (axis_mode == 0) ? local_pos.x : ((axis_mode == 1) ? local_pos.y : local_pos.z);
	float t = clamp((coord - axis_min) / max(0.0001, (axis_max - axis_min)), 0.0, 1.0);
	if (flip_axis) {
		t = 1.0 - t;
	}

	// Smooth 3-stop fiery/plasma color gradient (0 = far tip, 1 = nozzle/base)
	vec3 col = (t < 0.55)
		? mix(col_tip, col_mid, t / 0.55)
		: mix(col_mid, col_hot, (t - 0.55) / 0.45);

	// Subtle high-speed plasma shimmer
	float shimmer = 0.88 + 0.12 * sin(coord * 3.8 + TIME * scroll_speed);
	float axial_fade = smoothstep(0.0, 0.62, t);
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge_fade = mix(edge_min, 1.0, pow(ndv, 1.25));

	float alpha = clamp(axial_fade * edge_fade * opacity * shimmer, 0.0, 1.0);
	ALBEDO = col * emission_strength * alpha;
	ALPHA = alpha;
}
