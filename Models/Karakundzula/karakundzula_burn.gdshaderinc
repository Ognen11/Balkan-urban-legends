// How far the fire has come. It starts at `fire_from` and spreads over the body as it sits at the table.
uniform vec3 fire_from;
uniform float fire_reach = -1.0; // metres
varying float ahead; // metres until the fire gets here, below zero where it has been

float fire_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float fire_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(fire_hash(i), fire_hash(i + vec3(1, 0, 0)), f.x), mix(fire_hash(i + vec3(0, 1, 0)), fire_hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(fire_hash(i + vec3(0, 0, 1)), fire_hash(i + vec3(1, 0, 1)), f.x), mix(fire_hash(i + vec3(0, 1, 1)), fire_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fire_distance(vec3 point) {
	return distance(point, fire_from) + (fire_noise(point * 9.0) - 0.5) * 0.22 + (fire_noise(point * 31.0) - 0.5) * 0.08 - fire_reach;
}
