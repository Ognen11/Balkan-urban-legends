shader_type spatial;

varying vec3 globe;

void vertex() {
	globe = normalize(VERTEX);
}

void fragment() {
	vec3 point = normalize(globe);
	float radius = length(point.xy);
	float angle = atan(point.y, point.x);
	float blue_fibers = 0.50 + 0.24 * sin(angle * 37.0 + radius * 8.0)
		+ 0.15 * sin(angle * 63.0 - radius * 19.0)
		+ 0.11 * sin(angle * 102.0 + radius * 24.0);
	float band = sin(29.0 * radius + sin(angle * 13.0) * 0.9);
	float iris = (1.0 - smoothstep(0.66, 0.707, radius)) * step(0.0, point.z);
	float pupil = (1.0 - smoothstep(0.205, 0.245, radius)) * iris;
	float dark_rim = smoothstep(0.57, 0.69, radius);
	vec3 gray = mix(vec3(0.49, 0.52, 0.53), vec3(0.81, 0.74, 0.64), smoothstep(-0.8, 0.9, point.z));
	vec3 blue = mix(vec3(0.025, 0.15, 0.31), vec3(0.24, 0.64, 0.96), blue_fibers);
	blue *= (1.0 - dark_rim * 0.82) * (0.87 + 0.11 * band);
	ALBEDO = mix(mix(gray, blue, iris), vec3(0.010, 0.018, 0.032), pupil);
	ROUGHNESS = 0.26 - iris * 0.10;
	SPECULAR = 0.53;
	EMISSION = blue * iris * (1.0 - pupil) * 0.16;
}
