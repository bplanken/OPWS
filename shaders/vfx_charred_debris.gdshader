shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Procedural battle-damage shader: blends original starfighter hull paint with
// carbonized black burn damage, soot streaks, blistered char, and glowing molten edges!
uniform vec3 base_color : source_color = vec3(0.76, 0.71, 0.62);
uniform float base_metallic : hint_range(0.0, 1.0) = 0.30;
uniform float base_roughness : hint_range(0.0, 1.0) = 0.40;
uniform float burn_amount : hint_range(0.0, 1.0) = 0.62;
uniform float ember_intensity : hint_range(0.0, 8.0) = 2.6;
uniform float seed_offset : hint_range(0.0, 100.0) = 0.0;

varying vec3 v_obj_pos;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(
			mix(hash31(i + vec3(0,0,0)), hash31(i + vec3(1,0,0)), f.x),
			mix(hash31(i + vec3(0,1,0)), hash31(i + vec3(1,1,0)), f.x),
			f.y
		),
		mix(
			mix(hash31(i + vec3(0,0,1)), hash31(i + vec3(1,0,1)), f.x),
			mix(hash31(i + vec3(0,1,1)), hash31(i + vec3(1,1,1)), f.x),
			f.y
		),
		f.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.13 + vec3(11.7, 5.3, 17.9);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	v_obj_pos = VERTEX;
}

void fragment() {
	vec3 p = v_obj_pos * 2.1 + vec3(seed_offset, seed_offset * 0.73, seed_offset * 1.31);
	float n_broad = fbm(p);
	float n_detail = fbm(p * 2.8 + vec3(7.1, 13.4, 3.2));

	// Bias scorching heavily toward torn outer edges & corners of broken ship plates
	float edge_bias = clamp(length(v_obj_pos) * 0.24, 0.0, 0.34);
	float scorch_field = mix(n_broad, n_detail, 0.38) + edge_bias;

	float thresh = 1.02 - burn_amount * 0.85;
	// Smoky dark-brown heat halo around the black carbonized scorch zones
	float soot_ring = smoothstep(thresh - 0.22, thresh + 0.04, scorch_field);
	// Matte pitch-black burned metal & carbonized hull plating
	float deep_char = smoothstep(thresh - 0.02, thresh + 0.14, scorch_field);
	// Blistering hot molten orange-red slag glowing inside the deepest burned cracks
	float ember_zone = smoothstep(thresh + 0.12, thresh + 0.28, scorch_field);
	float crack_mask = smoothstep(0.44, 0.70, n_detail);
	float ember_mask = ember_zone * crack_mask;

	vec3 soot_col = base_color * vec3(0.22, 0.17, 0.14);
	vec3 char_black = vec3(0.024, 0.022, 0.025);

	vec3 col = mix(base_color, soot_col, soot_ring);
	col = mix(col, char_black, deep_char);

	// Subtle live pulse on hot glowing molten fractures
	float pulse = 0.82 + 0.18 * sin(TIME * 7.5 + seed_offset * 3.1 + n_broad * 6.0);
	vec3 ember_col = mix(vec3(0.95, 0.14, 0.01), vec3(1.0, 0.56, 0.08), clamp(n_detail * 1.35, 0.0, 1.0));

	ALBEDO = col;
	METALLIC = mix(base_metallic, 0.06, deep_char);
	ROUGHNESS = mix(base_roughness, 0.92, deep_char);
	EMISSION = ember_col * ember_mask * ember_intensity * pulse;
}
