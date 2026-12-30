shader_type sky;

// High-FPS WebGL2-optimized deep-space warp sky (same cosmic look, ~10x fewer fragment ALU ops)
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

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 fwd = normalize(vec3(aim_offset.x * 0.14, aim_offset.y * 0.10, -1.0));
	vec3 right_v = normalize(cross(vec3(0.0, 1.0, 0.0), -fwd));
	vec3 up_v = cross(-fwd, right_v);

	float z_dot = dot(dir, fwd);
	vec2 proj = vec2(dot(dir, right_v), dot(dir, up_v));
	float rad = length(proj);
	float ang = atan(proj.y, proj.x);

	// Fast analytical cosmic nebula clouds (zero FBM loops!)
	vec3 col = vec3(0.003, 0.006, 0.015);
	float neb1 = 0.5 + 0.25 * sin(ang * 2.0 + rad * 3.1 - anim_time * 0.06)
	                 + 0.25 * cos(ang * 3.0 - rad * 2.4 + 1.4);
	float neb2 = 0.5 + 0.25 * sin(ang * 4.0 - rad * 4.2 + anim_time * 0.05 + 2.1)
	                 + 0.25 * cos(ang * 2.0 + rad * 3.6 - 0.8);
	col += sector_tint_a * smoothstep(0.34, 0.88, neb1) * 0.68;
	col += sector_tint_b * smoothstep(0.42, 0.90, neb2) * 0.48;

	// Crisp radial lightspeed rays around outer field (fast x^4 instead of pow)
	float forward_mask = smoothstep(-0.15, 0.35, z_dot);
	if (warp_intensity > 0.01 && forward_mask > 0.01) {
		float log_r = log(max(rad, 0.02));
		float sector_coord = (ang + 3.14159265) * 10.822536; // 68 / 2pi
		float id1 = floor(sector_coord);
		float frac1 = fract(sector_coord);
		float h1 = hash21(vec2(id1, 1.7));
		if (h1 >= 0.87) {
			float h1b = hash21(vec2(id1, 9.3));
			float bw = smoothstep(0.18, 0.0, abs(frac1 - 0.5));
			float bw2 = bw * bw;
			float flow1 = fract(log_r * 0.48 - anim_time * warp_speed * (0.65 + h1 * 0.65) + h1b * 10.0);
			float pulse1 = smoothstep(0.0, 0.22, flow1) * smoothstep(1.0, 0.40, flow1);
			float ray1 = (bw2 * bw2) * pulse1 * smoothstep(0.20, 0.52, rad);
			vec3 c1 = mix(vec3(0.24, 0.56, 1.0), vec3(0.88, 0.94, 1.0), h1b);
			c1 = mix(c1, streak_accent, step(0.72, h1b) * 0.78);
			col += c1 * ray1 * 0.56 * forward_mask * warp_intensity;
		}
	}

	// Subtle cool blue core horizon glow
	float center_glow = exp(-rad * 6.5) * forward_mask;
	col += vec3(0.05, 0.12, 0.28) * center_glow * (0.28 + 0.27 * warp_intensity);

	// Crisp distant starfield pinpricks
	vec2 star_uv = vec2(ang * 44.0, dir.y * 88.0);
	float s_cell = hash21(floor(star_uv));
	if (s_cell >= 0.972) {
		vec2 s_f = fract(star_uv) - 0.5;
		float star = smoothstep(0.12, 0.0, length(s_f));
		col += vec3(0.78, 0.88, 1.0) * star * 0.95;
	}

	COLOR = col;
}
