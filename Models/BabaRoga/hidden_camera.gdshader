shader_type canvas_item;
// A cheap hidden camera: bulging lens, washed colour, scanlines, noise and tearing on a cut.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float interference : hint_range(0.0, 1.0) = 0.0;
uniform float bulge = 0.09;
uniform float blood : hint_range(0.0, 1.0) = 0.0;
uniform float drop_seed = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float smooth_hash(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// A few smears of blood on the glass, soft because they are far too close to be in focus.
// xy bends the picture behind them, z is how thick they are.
vec3 blood_drops(vec2 p) {
	vec3 result = vec3(0.0);
	vec2 wobble = vec2(smooth_hash(p * 9.0 + drop_seed), smooth_hash(p * 9.0 - drop_seed + 5.0)) - 0.5;
	for (int layer = 0; layer < 2; layer++) {
		vec2 grid = (p + wobble * 0.05) * (2.4 + float(layer) * 4.6) + drop_seed + float(layer) * 31.7;
		vec2 cell = floor(grid);
		if (hash(cell + 2.3) > blood * (layer == 0 ? 0.24 : 0.17)) {
			continue;
		}
		vec2 away = fract(grid) - (vec2(hash(cell), hash(cell + 7.9)) * 0.3 + 0.35);
		float size = 0.08 + 0.17 * hash(cell + 4.1);
		// A run of blood under the bigger ones.
		float run = smoothstep(size * 0.30, 0.0, abs(away.x)) * smoothstep(size * 2.1, 0.0, away.y) * step(0.0, away.y);
		float thick = max(smoothstep(size, size * 0.45, length(away)), run * 0.8);
		result = mix(result, vec3(away * 0.35, thick), step(result.z, thick));
	}
	return result;
}

void fragment() {
	vec2 centered = SCREEN_UV - 0.5;
	float reach = dot(centered, centered);
	vec2 uv = 0.5 + centered * (1.0 + bulge * (reach - 0.5));
	float frame = floor(TIME * 24.0);

	float band = floor(uv.y * 46.0);
	uv.x += (hash(vec2(band, frame)) - 0.5) * 0.11 * interference;
	uv = clamp(uv, vec2(0.0), vec2(1.0));

	vec3 glass = blood_drops(vec2(SCREEN_UV.x * SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, SCREEN_UV.y));
	uv = clamp(uv - glass.xy * glass.z, vec2(0.0), vec2(1.0));
	vec2 fringe = centered * reach * 0.012;
	vec3 color = vec3(texture(screen, uv + fringe).r, texture(screen, uv).g, texture(screen, uv - fringe).b);
	float grey = dot(color, vec3(0.30, 0.59, 0.11));
	color = mix(color, vec3(grey) * vec3(0.90, 1.04, 0.92), 0.42 * (1.0 - smoothstep(0.02, 0.12, color.r - max(color.g, color.b) * 1.6)));
	color = mix(color, color * vec3(0.50, 0.03, 0.02) + vec3(0.030, 0.0, 0.0), glass.z * 0.82);
	color = pow(max(color * 1.55, vec3(0.0)), vec3(0.76)) + vec3(0.006, 0.010, 0.007);

	float noise = hash(floor(SCREEN_UV / SCREEN_PIXEL_SIZE * 0.5) + frame * 1.7) - 0.5;
	color += noise * (0.055 + 0.55 * interference);
	color *= 0.94 + 0.06 * sin(SCREEN_UV.y / SCREEN_PIXEL_SIZE.y * 1.57);
	color *= 1.0 - smoothstep(0.18, 0.62, reach) * 0.65;
	COLOR = vec4(color, 1.0);
}
