shader_type sky;

uniform float warp_speed : hint_range(0.1, 4.0) = 1.25;
uniform float anim_time = 0.0;
uniform float warp_intensity : hint_range(0.0, 1.0) = 1.0;
uniform vec2 aim_offset = vec2(0.0, 0.0);
uniform vec3 sector_tint_a = vec3(0.014, 0.036, 0.088);
uniform vec3 sector_tint_b = vec3(0.045, 0.020, 0.100);
uniform vec3 streak_accent = vec3(0.62, 0.38, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p *= 2.05;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 fwd = normalize(vec3(aim_offset.x * 0.14, aim_offset.y * 0.10, -1.0));
	vec3 right_v = normalize(cross(vec3(0.0, 1.0, 0.0), -fwd));
	vec3 up_v = cross(-fwd, right_v);

	float z_dot = dot(dir, fwd);
	vec2 proj = vec2(dot(dir, right_v), dot(dir, up_v));
	float rad = length(proj);
	float ang = atan(proj.y, proj.x);

	// Rich deep cosmic black-navy space matching reference screenshot!
	vec3 col = vec3(0.003, 0.006, 0.015);
	float neb1 = fbm(vec2(ang * 2.0, rad * 3.0 - anim_time * 0.05));
	float neb2 = fbm(vec2(ang * 4.0 + 3.1, rad * 4.5 - anim_time * 0.09));
	col += sector_tint_a * smoothstep(0.42, 0.88, neb1) * 0.65;
	col += sector_tint_b * smoothstep(0.50, 0.90, neb2) * 0.45;

	// Sparse, razor-crisp radial lightspeed hyperspace rays (fade out & stop when dropping out of warp for the boss!)
	float forward_mask = smoothstep(-0.15, 0.35, z_dot);
	float log_r = log(max(rad, 0.018));
	vec3 streak_tint = vec3(0.0);

	// Layer 1: Primary subtle blue-white & accent hyperspace rays (sparse & clean around outer edges)
	float sectors1 = 68.0;
	float id1 = floor((ang + 3.14159265) / (6.2831853 / sectors1));
	float frac1 = fract((ang + 3.14159265) / (6.2831853 / sectors1));
	float h1 = hash21(vec2(id1, 1.7));
	float h1b = hash21(vec2(id1, 9.3));
	float beam_w1 = smoothstep(0.18, 0.0, abs(frac1 - 0.5));
	float flow1 = fract(log_r * 0.48 - anim_time * warp_speed * (0.65 + h1 * 0.65) + h1b * 10.0);
	float pulse1 = smoothstep(0.0, 0.22, flow1) * smoothstep(1.0, 0.40, flow1);
	float ray1 = pow(beam_w1, 3.8) * pulse1 * smoothstep(0.20, 0.52, rad) * step(0.87, h1);
	vec3 c1 = mix(vec3(0.24, 0.56, 1.0), vec3(0.88, 0.94, 1.0), h1b);
	c1 = mix(c1, streak_accent, step(0.72, h1b) * 0.78);
	streak_tint += c1 * ray1 * 0.48;

	// Layer 2: Sparse fine starlight speed streaks
	float sectors2 = 160.0;
	float id2 = floor((ang + 3.14159265) / (6.2831853 / sectors2));
	float frac2 = fract((ang + 3.14159265) / (6.2831853 / sectors2));
	float h2 = hash21(vec2(id2, 4.2));
	float h2b = hash21(vec2(id2, 13.7));
	float beam_w2 = smoothstep(0.16, 0.0, abs(frac2 - 0.5));
	float flow2 = fract(log_r * 0.85 - anim_time * warp_speed * (1.0 + h2 * 1.0) + h2b * 20.0);
	float pulse2 = smoothstep(0.0, 0.18, flow2) * smoothstep(1.0, 0.28, flow2);
	float ray2 = pow(beam_w2, 4.2) * pulse2 * smoothstep(0.16, 0.42, rad) * step(0.90, h2);
	vec3 c2 = mix(vec3(0.18, 0.50, 0.98), vec3(0.78, 0.88, 1.0), h2b);
	streak_tint += c2 * ray2 * 0.28;

	// Subtle cool blue core horizon glow around center
	float center_glow = exp(-rad * 6.5) * forward_mask;
	col += vec3(0.05, 0.12, 0.28) * center_glow * (0.28 + 0.27 * warp_intensity);
	col += streak_tint * forward_mask * warp_intensity;

	// Distant crisp starfield pinpricks
	vec2 star_uv = vec2(ang * 44.0, dir.y * 88.0);
	float s_cell = hash21(floor(star_uv));
	vec2 s_f = fract(star_uv) - 0.5;
	float star = smoothstep(0.11, 0.0, length(s_f)) * step(0.972, s_cell);
	col += vec3(0.75, 0.86, 1.0) * star * 0.9;

	COLOR = col;
}
