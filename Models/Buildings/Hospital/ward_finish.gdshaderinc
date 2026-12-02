float ward_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 fraction = fract(p);
	vec2 blend = fraction * fraction * (3.0 - 2.0 * fraction);
	vec4 corner = fract(sin(vec4(dot(cell, vec2(127.1, 311.7)),
		dot(cell + vec2(1.0, 0.0), vec2(127.1, 311.7)),
		dot(cell + vec2(0.0, 1.0), vec2(127.1, 311.7)),
		dot(cell + vec2(1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(corner.x, corner.y, blend.x), mix(corner.z, corner.w, blend.x), blend.y);
}

vec3 ward_paint(vec3 world_point) {
	vec2 projected = vec2((world_point.x + world_point.z) * 0.86, world_point.y);
	float storey_height = mod(world_point.y, 3.0);
	float broad = ward_noise(projected * vec2(2.7, 1.4));
	float grain = ward_noise(projected * vec2(35.0, 38.0));
	float damp = smoothstep(0.42, 0.83, broad);
	float streak = ward_noise(vec2(projected.x * 10.6, projected.y * 0.72));
	streak = smoothstep(0.63, 0.88, streak) * smoothstep(0.16, 0.74, broad);
	float scuff = (1.0 - smoothstep(0.2, 1.02, storey_height)) * (0.40 + 0.6 * grain);
	float split = abs(fract(projected.x * 6.2 + projected.y * 2.7 + grain * 0.13) - 0.5);
	float chips = (1.0 - smoothstep(0.015, 0.04, split)) * smoothstep(0.71, 0.89, broad);
	float damage = clamp(damp * 0.50 + streak * 0.38 + scuff * 0.59 + chips * 0.31, 0.0, 0.92);
	vec3 enamel = mix(vec3(0.68, 0.73, 0.70), vec3(0.89, 0.88, 0.79), smoothstep(0.94, 0.98, storey_height));
	return mix(enamel, vec3(0.095, 0.076, 0.058), damage);
}
