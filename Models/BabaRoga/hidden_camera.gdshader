shader_type canvas_item;
// A cheap hidden camera: bulging lens, washed colour, scanlines, noise and tearing on a cut.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float interference : hint_range(0.0, 1.0) = 0.0;
uniform float bulge = 0.09;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 centered = SCREEN_UV - 0.5;
	float reach = dot(centered, centered);
	vec2 uv = 0.5 + centered * (1.0 + bulge * (reach - 0.5));
	float frame = floor(TIME * 24.0);

	float band = floor(uv.y * 46.0);
	uv.x += (hash(vec2(band, frame)) - 0.5) * 0.11 * interference;
	uv = clamp(uv, vec2(0.0), vec2(1.0));

	vec2 fringe = centered * reach * 0.012;
	vec3 color = vec3(texture(screen, uv + fringe).r, texture(screen, uv).g, texture(screen, uv - fringe).b);
	float grey = dot(color, vec3(0.30, 0.59, 0.11));
	color = mix(color, vec3(grey) * vec3(0.90, 1.04, 0.92), 0.42);
	color = pow(max(color * 1.55, vec3(0.0)), vec3(0.76)) + vec3(0.006, 0.010, 0.007);

	float noise = hash(floor(SCREEN_UV / SCREEN_PIXEL_SIZE * 0.5) + frame * 1.7) - 0.5;
	color += noise * (0.055 + 0.55 * interference);
	color *= 0.94 + 0.06 * sin(SCREEN_UV.y / SCREEN_PIXEL_SIZE.y * 1.57);
	color *= 1.0 - smoothstep(0.18, 0.62, reach) * 0.65;
	COLOR = vec4(color, 1.0);
}
