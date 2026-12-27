shader_type sky;
// Winter night: a dim horizon that matches the fog, thin cloud lit by the moon, a few stars.

uniform vec3 horizon : source_color = vec3(0.045, 0.054, 0.074);
uniform vec3 zenith : source_color = vec3(0.010, 0.014, 0.024);

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p) + 32768) * uvec2(1597334677u, 3812015801u);
	return float((q.x ^ q.y) * 1597334677u) / 4294967295.0;
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void sky() {
	float high = max(EYEDIR.y, 0.0);
	vec3 color = mix(horizon, zenith, pow(high, 0.45));
	vec2 flat_sky = EYEDIR.xz / (high + 0.22);
	float cloud = noise(flat_sky * 1.6) * 0.55 + noise(flat_sky * 3.7 + 4.0) * 0.28 + noise(flat_sky * 8.3) * 0.17;
	cloud = smoothstep(0.42, 0.80, cloud);
	float moon = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	color += cloud * vec3(0.014, 0.017, 0.023) * (1.0 + 5.0 * pow(moon, 12.0));
	color += vec3(0.06, 0.072, 0.09) * pow(moon, 90.0);
	color = mix(color, vec3(0.86, 0.88, 0.84) * (0.75 + 0.25 * noise(EYEDIR.xy * 90.0)), smoothstep(0.99972, 0.99980, moon) * (1.0 - 0.55 * cloud));
	vec3 grid = floor(EYEDIR * 170.0);
	float star = step(0.9985, hash(grid.xy + grid.z * 17.0)) * smoothstep(0.55, 0.1, length(fract(EYEDIR * 170.0) - 0.5));
	color += star * 0.45 * (1.0 - cloud) * smoothstep(0.08, 0.4, high);
	COLOR = color;
}
