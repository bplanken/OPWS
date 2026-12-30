shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

// Physically-inspired black-body cooling pyrotechnic fireball & dark smoke shader
// with real-time 3D rolling FBM vertex displacement for organic billowing clouds!
uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float hot_strength : hint_range(0.5, 16.0) = 6.5;
uniform float displace_amount : hint_range(0.0, 0.8) = 0.36;
uniform float noise_scale : hint_range(0.5, 8.0) = 2.4;
uniform float seed_offset : hint_range(0.0, 100.0) = 0.0;
uniform float smoke_density : hint_range(0.0, 1.0) = 0.72;

varying vec3 v_local_pos;
varying vec3 v_normal_w;
varying vec3 v_view_dir_w;
varying float v_disp;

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
		p = p * 2.07 + vec3(13.1, 7.7, 19.3);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	vec3 dir = normalize(VERTEX + vec3(0.0001));
	vec3 flow = vec3(seed_offset, seed_offset * 1.37 + progress * 1.65, seed_offset * 0.73 - progress * 1.15);
	float n = fbm(dir * noise_scale + flow);
	// Boil outward into rolling turbulent cauliflower blast lobes!
	float disp = (n - 0.35) * displace_amount * (0.65 + progress * 0.75);
	VERTEX += NORMAL * disp;
	v_local_pos = dir;
	v_disp = n;
	v_normal_w = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_view_dir_w = normalize(CAMERA_POSITION_WORLD - wp);
}

void fragment() {
	// High-detail turbulent fire/smoke texture rolling across displaced lobes
	vec3 flow = vec3(seed_offset * 1.1, seed_offset * 0.7 + progress * 2.2, -progress * 1.6);
	float n_fine = fbm(v_local_pos * (noise_scale * 1.85) + flow);
	float turb = mix(v_disp, n_fine, 0.62);

	// View-angle soft rim & core heat depth (hottest deep in crevices facing camera, coolest smoky on outer billowing crests!)
	float ndv = clamp(abs(dot(normalize(v_normal_w), normalize(v_view_dir_w))), 0.0, 1.0);

	// Crevices (low turb) stay blazing molten orange-gold inside; billowing outer lobes cool rapidly into rich dark volcanic smoke!
	float core_heat = (1.0 - turb * 1.05) + ndv * 0.24;
	float cool_shift = 0.14 + progress * (0.98 + smoke_density * 0.42);
	float temp = clamp(core_heat - cool_shift + 0.36, 0.0, 1.0);

	// Physically-inspired Black-Body color palette:
	// Deep charred soot smoke -> glowing ember -> volcanic crimson -> fiery orange -> hot amber-gold -> white-hot fissure core
	vec3 col_smoke  = vec3(0.055, 0.048, 0.054);
	vec3 col_char   = vec3(0.18,  0.045, 0.018);
	vec3 col_red    = vec3(0.86,  0.09,  0.01);
	vec3 col_orange = vec3(1.00,  0.32,  0.025);
	vec3 col_gold   = vec3(1.00,  0.74,  0.16);
	vec3 col_white  = vec3(1.00,  0.94,  0.76);

	vec3 col = col_smoke;
	col = mix(col, col_char,   smoothstep(0.16, 0.32, temp));
	col = mix(col, col_red,    smoothstep(0.32, 0.50, temp));
	col = mix(col, col_orange, smoothstep(0.50, 0.68, temp));
	col = mix(col, col_gold,   smoothstep(0.68, 0.84, temp));
	col = mix(col, col_white,  smoothstep(0.84, 0.97, temp));

	// Rich contrast: dark billowing smoke stays smoky/opaque while blazing internal fissures glow cleanly without white washout!
	float fire_mask = smoothstep(0.30, 0.82, temp);
	float flash_boost = mix(1.45, 0.32, smoothstep(0.0, 0.55, progress));
	vec3 final_col = mix(col_smoke * (0.70 + 0.65 * ndv), col * hot_strength * flash_boost, fire_mask);

	// Organic wispy alpha erosion as explosion ages & at silhouette rims!
	float rim_soft = pow(ndv, 0.55);
	float erode_cut = smoothstep(0.45, 1.0, progress);
	float wisp_mask = smoothstep(erode_cut * 0.88, erode_cut * 0.88 + 0.32, turb * 0.85 + 0.25 * (1.0 - progress));
	float fade_out = 1.0 - smoothstep(0.76, 1.0, progress);
	float alpha = clamp(rim_soft * wisp_mask * fade_out * 1.28, 0.0, 1.0);

	if (alpha < 0.015) {
		discard;
	}

	ALBEDO = final_col;
	ALPHA = alpha;
}
