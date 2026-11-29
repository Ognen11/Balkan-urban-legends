shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec2 opening;

void vertex() {
	opening = VERTEX.xz;
}

void fragment() {
	float radius = length(opening) / 0.59;
	float angle = atan(opening.y, opening.x);
	float curl = sin(radius * 27.0 - TIME * 2.8 + sin(angle * 5.0 + TIME * 0.8) * 0.85);
	float filaments = pow(max(0.0, curl), 4.0) * (0.31 + 0.69 * sin(angle * 7.0 + radius * 15.0) * sin(angle * 7.0 + radius * 15.0));
	float wall = smoothstep(0.72, 0.97, radius);
	float hollow = smoothstep(0.10, 0.64, radius);
	vec3 ink = mix(vec3(0.006, 0.015, 0.037), vec3(0.016, 0.13, 0.29), hollow);
	ALBEDO = mix(ink + vec3(0.04, 0.34, 0.72) * filaments * hollow, vec3(0.014, 0.30, 0.57), wall * 0.72);
	EMISSION = vec3(0.022, 0.19, 0.43) * (0.13 + filaments + wall * 0.38);
}
