shader_type spatial;
render_mode cull_disabled;

uniform sampler2D mud : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D leaves : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D packed_map : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 terrain_coordinates;

void vertex() {
	terrain_coordinates = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 coordinates = terrain_coordinates * 0.62;
	float edge = smoothstep(0.60, 1.0, abs(UV.x * 2.0 - 1.0));
	float grain = fract(sin(dot(floor(terrain_coordinates * 29.0), vec2(12.9898, 78.233))) * 43758.5453);
	if (edge > 0.93 || edge * 0.87 > grain) {
		discard;
	}
	vec3 orm = texture(packed_map, coordinates).rgb;
	float variation = sin(terrain_coordinates.x * 0.38 + sin(terrain_coordinates.y * 0.24));
	float foliage = clamp(edge * 0.83 + variation * 0.12, 0.0, 0.85);
	ALBEDO = mix(texture(mud, coordinates).rgb, texture(leaves, coordinates * 0.69).rgb, foliage) * vec3(0.58, 0.62, 0.57) * (0.90 + variation * 0.10);
	AO = orm.r;
	ROUGHNESS = mix(0.27, orm.g, smoothstep(-0.75, 0.7, variation));
	NORMAL_MAP = texture(relief, coordinates).rgb;
	NORMAL_MAP_DEPTH = 0.76;
}
