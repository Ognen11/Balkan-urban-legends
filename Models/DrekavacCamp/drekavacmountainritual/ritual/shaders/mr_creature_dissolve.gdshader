// The Drekavac's skin crumbling to ash at the end of the binding. Replaces the creature's own
// materials for the last seconds only, keeping their textures, so it looks unchanged at dissolve 0.
// Burnt edge is charcoal with a dull smouldering rim - no neon.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_texture = false;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal_texture = false;
uniform float normal_scale = 1.0;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 roughness_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform bool use_roughness_texture = false;
uniform float roughness = 0.8;
uniform float metallic = 0.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float char_amount : hint_range(0.0, 1.0) = 0.0;
uniform float edge_width = 0.06;
uniform vec4 char_color : source_color = vec4(0.025, 0.02, 0.018, 1.0);
uniform vec4 ember_color : source_color = vec4(0.45, 0.08, 0.02, 1.0);
uniform float ember_energy = 1.4;
uniform float top_y = 2.6;
uniform float bottom_y = 0.0;

varying vec3 world_pos;

float hash3(vec3 p) { return fract(sin(dot(p, vec3(17.1, 113.7, 271.3))) * 43758.5453); }
float noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i), n100 = hash3(i + vec3(1, 0, 0)), n010 = hash3(i + vec3(0, 1, 0)), n110 = hash3(i + vec3(1, 1, 0));
	float n001 = hash3(i + vec3(0, 0, 1)), n101 = hash3(i + vec3(1, 0, 1)), n011 = hash3(i + vec3(0, 1, 1)), n111 = hash3(i + vec3(1, 1, 1));
	return mix(mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y), mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y), u.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = albedo_color.rgb;
	if (use_albedo_texture) {
		base *= texture(albedo_texture, UV).rgb;
	}
	// crumbling starts at the extremities and the top, then eats inwards
	float n = noise3(world_pos * 3.1) * 0.65 + noise3(world_pos * 9.0) * 0.35;
	float height = clamp((world_pos.y - bottom_y) / max(top_y - bottom_y, 0.01), 0.0, 1.0);
	float threshold = dissolve * 1.25 - 0.12;
	float value = n * 0.75 + height * 0.25;
	if (value < threshold) {
		discard;
	}
	float edge = 1.0 - smoothstep(threshold, threshold + edge_width, value);
	// the skin blackens before it falls apart
	base = mix(base, char_color.rgb, clamp(char_amount * (0.55 + 0.45 * n) + edge, 0.0, 1.0));
	ALBEDO = base;
	ROUGHNESS = use_roughness_texture ? dot(texture(roughness_texture, UV), roughness_channel) * roughness : roughness;
	ROUGHNESS = mix(ROUGHNESS, 1.0, char_amount);
	METALLIC = metallic;
	if (use_normal_texture) {
		NORMAL_MAP = texture(normal_texture, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	float smoulder = edge * step(0.001, dissolve) * (0.6 + 0.4 * sin(TIME * 7.0 + n * 20.0));
	EMISSION = emission_color.rgb + ember_color.rgb * ember_energy * smoulder;
}
