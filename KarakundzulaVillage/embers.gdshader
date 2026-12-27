shader_type spatial;
// Ash with coals glowing in its cracks.

varying vec3 place;

void vertex() {
	place = VERTEX;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 p = place.xz * 26.0;
	vec2 cell = floor(p);
	float near = 9.0;
	float next = 9.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float d = length(c + vec2(hash(c), hash(c + 7.7)) - p);
			if (d < near) { next = near; near = d; id = hash(c + 3.1); } else if (d < next) { next = d; }
		}
	}
	float crack = 1.0 - smoothstep(0.0, 0.35, next - near);
	float middle = 1.0 - smoothstep(0.12, 0.42, length(place.xz * vec2(1.0, 1.5)));
	float beat = 0.65 + 0.35 * sin(TIME * (0.8 + id * 1.7) + id * 30.0);
	ALBEDO = mix(vec3(0.16, 0.15, 0.14), vec3(0.03), id * 0.8);
	ROUGHNESS = 1.0;
	EMISSION = vec3(1.0, 0.21, 0.025) * (crack * 2.6 + step(0.55, id) * 0.9) * middle * beat;
}
