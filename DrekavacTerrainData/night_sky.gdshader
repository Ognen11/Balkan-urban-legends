shader_type sky;

uniform sampler2D moon_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float moon_azimuth : hint_range(-180.0, 180.0) = -171.0;
uniform float moon_elevation : hint_range(0.0, 80.0) = 26.0;
uniform float moon_radius : hint_range(0.25, 4.0) = 1.35;
uniform float star_brightness : hint_range(0.0, 2.0) = 1.0;

vec2 hash_pair(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xx + p.yz) * p.zy);
}

float stars(vec2 uv, vec2 grid, float density) {
	vec2 coords = uv * grid;
	vec2 cell = mod(floor(coords), grid);
	vec2 center = mix(vec2(0.25), vec2(0.75), hash_pair(cell));
	vec2 properties = hash_pair(cell + vec2(123.0, 91.0));
	float radius = mix(0.045, 0.14, properties.y * properties.y);
	float distance_to_star = length(fract(coords) - center);
	float glow = 1.0 - smoothstep(radius * 0.35, radius + 0.06, distance_to_star);
	return glow * mix(0.13, 0.85, properties.y) * step(1.0 - density, properties.x);
}

void sky() {
	float horizon = exp(-abs(EYEDIR.y) * 7.0);
	vec3 night = mix(vec3(0.003, 0.006, 0.014), vec3(0.017, 0.023, 0.037), horizon);
	float star_field = stars(SKY_COORDS, vec2(400.0, 200.0), 0.18);
	star_field += 0.55 * stars(SKY_COORDS + vec2(0.024, 0.081), vec2(620.0, 310.0), 0.13);
	float stars_above_horizon = smoothstep(0.0, 0.22, EYEDIR.y);
	night += vec3(0.32, 0.42, 0.58) * star_field * star_brightness * stars_above_horizon;

	float azimuth = radians(moon_azimuth);
	float elevation = radians(moon_elevation);
	vec3 moon = vec3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation));
	vec3 moon_right = vec3(cos(azimuth), 0.0, -sin(azimuth));
	vec3 moon_up = cross(moon, moon_right);
	vec2 disc = vec2(dot(EYEDIR, moon_right), dot(EYEDIR, moon_up)) / sin(radians(moon_radius));
	float r = length(disc);
	if (dot(EYEDIR, moon) > 0.0) {
		night += exp(-r * 1.05) * vec3(0.065, 0.095, 0.15);
		if (r < 1.03) {
			vec3 normal = vec3(disc, sqrt(max(1.0 - r * r, 0.0)));
			vec2 uv = vec2(0.5 + atan(normal.x, normal.z) / TAU, acos(normal.y) / PI);
			float light = 0.16 + 0.84 * max(dot(normal, normalize(vec3(-0.34, 0.23, 0.91))), 0.0);
			vec3 surface = textureLod(moon_texture, uv, 3.0).rgb;
			float edge = 1.0 - smoothstep(0.97, 1.02, r);
			night = mix(night, (0.06 + surface * 2.3) * light * vec3(0.86, 0.92, 1.0), edge);
		}
	}
	COLOR = night;
}
