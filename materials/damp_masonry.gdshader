shader_type spatial;

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 stone_position;

void vertex() {
	stone_position = VERTEX;
}

void fragment() {
	vec3 stone = texture(stone_albedo, UV).rgb;
	float variation = sin(stone_position.z * 2.1 + stone_position.x * 1.7)
		* sin(stone_position.y * 2.3 + stone_position.z * 1.05);
	float damp = (1.0 - smoothstep(0.05, 1.52, stone_position.y + variation * 0.38))
		* (0.58 + variation * 0.27);
	ALBEDO = stone * mix(vec3(1.04, 1.0, 0.95), vec3(0.51, 0.65, 0.49), damp);
	ROUGHNESS = mix(texture(stone_roughness, UV).g, 0.52, damp);
	NORMAL_MAP = texture(stone_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 1.12;
	SPECULAR = mix(0.22, 0.38, damp);
}
