shader_type spatial;
render_mode blend_mix, depth_draw_never;
// Blood spreading in a circle: a puddle with spatter on the floor, or swirls in the stew.

uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float swirl : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float spatter(vec2 p, float reach) {
	float drops = 0.0;
	for (int layer = 0; layer < 3; layer++) {
		vec2 grid = p * (7.0 + float(layer) * 6.0) + float(layer) * 17.0;
		vec2 cell = floor(grid);
		vec2 spot = vec2(hash(cell), hash(cell + 9.1)) * 0.6 + 0.2;
		float size = 0.05 + 0.24 * hash(cell + 3.7);
		float there = step(hash(cell + 5.3), reach * 0.85);
		drops = max(drops, there * smoothstep(size, size * 0.7, distance(fract(grid), spot)));
	}
	return drops;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = length(p);
	float cover;
	if (swirl > 0.5) {
		float turn = atan(p.y, p.x) + TIME * 0.10 - edge * 2.4;
		vec2 q = vec2(cos(turn), sin(turn)) * edge;
		float veins = noise(q * 3.2 + 4.0) * 0.6 + noise(q * 9.0) * 0.4;
		cover = smoothstep(1.02 - amount * 0.72, 1.28 - amount * 0.62, veins + 0.35) * smoothstep(1.0, 0.96, edge) * 0.95;
		cover *= smoothstep(0.0, 0.05, amount);
	} else {
		float shore = noise(p * 3.0 + 2.0) * 0.30 + noise(p * 9.0) * 0.12;
		float pool = smoothstep(0.0, 0.03, amount * 0.72 - edge - shore + 0.24 * amount);
		cover = max(pool, spatter(p, clamp(amount * 3.0, 0.0, 1.0) * (1.0 - edge))) * smoothstep(1.0, 0.8, edge) * smoothstep(0.0, 0.02, amount);
	}
	ALBEDO = mix(vec3(0.16, 0.003, 0.004), vec3(0.07, 0.002, 0.002), noise(p * 5.0));
	if (swirl > 0.5) {
		ALBEDO *= 0.55;
	}
	ROUGHNESS = mix(0.07, 0.38, swirl);
	SPECULAR = mix(0.75, 0.35, swirl);
	ALPHA = cover;
}
