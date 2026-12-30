shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never;

uniform vec3 glow_color : source_color = vec3(0.25, 0.82, 1.0);
uniform float emission_strength : hint_range(0.5, 40.0) = 12.0;
uniform float falloff_power : hint_range(1.0, 6.0) = 3.2;
uniform float max_alpha : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float alpha = pow(ndv, falloff_power) * max_alpha;
	ALBEDO = glow_color * emission_strength * alpha;
	ALPHA = alpha;
}
