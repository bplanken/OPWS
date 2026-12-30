shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// Feathered high-energy plasma blast shockwave disc (replaces rigid solid torus rings!)
uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform vec3 ring_color : source_color = vec3(1.0, 0.55, 0.16);
uniform vec3 hot_color : source_color = vec3(1.0, 0.92, 0.68);
uniform float intensity : hint_range(0.5, 12.0) = 4.2;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(uv.y, uv.x);
	// Subtle organic plasma ripple around the shockwave front
	float ripple = (n2(vec2(cos(ang) * 3.5 + 4.0, sin(ang) * 3.5 + progress * 3.0)) - 0.5) * 0.08;
	float rr = r + ripple;

	// Razor-sharp outer blast front + softer feathered inner wake
	float front_pos = mix(0.22, 0.92, pow(progress, 0.65));
	float outer_edge = 1.0 - smoothstep(front_pos, front_pos + 0.07, rr);
	float inner_tail = smoothstep(max(0.0, front_pos - 0.28), front_pos - 0.02, rr);
	float band = outer_edge * inner_tail;

	// Hot leading rim highlight
	float leading = exp(-pow((rr - (front_pos - 0.025)) * 22.0, 2.0));
	float fade = pow(1.0 - progress, 1.45) * smoothstep(0.0, 0.06, progress);
	float a = clamp((band * 0.65 + leading * 0.85) * fade, 0.0, 1.0);
	if (a < 0.01) {
		discard;
	}

	vec3 col = mix(ring_color, hot_color, clamp(leading * 0.85, 0.0, 1.0));
	ALBEDO = col * intensity;
	ALPHA = a;
}
