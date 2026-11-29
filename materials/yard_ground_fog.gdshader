shader_type fog;

uniform float density : hint_range(0.0, 1.0) = 0.042;
uniform vec3 albedo : source_color = vec3(0.47, 0.57, 0.70);

void fog() {
	float drift = sin(WORLD_POSITION.x * 0.19 + TIME * 0.21 + sin(WORLD_POSITION.z * 0.13));
	drift *= sin(WORLD_POSITION.z * 0.19 - TIME * 0.09);
	float floor_weight = pow(max(1.0 - UVW.y, 0.0), 1.65);
	float edges = smoothstep(0.0, 0.15, UVW.x) * (1.0 - smoothstep(0.83, 1.0, UVW.x))
		* smoothstep(0.0, 0.15, UVW.z) * (1.0 - smoothstep(0.83, 1.0, UVW.z));
	DENSITY = density * (0.66 + drift * 0.26) * floor_weight * edges;
	ALBEDO = albedo;
}
