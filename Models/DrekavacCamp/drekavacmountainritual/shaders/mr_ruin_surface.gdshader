// Copy of the palace ruin_surface shader (unchanged maths) so mountain materials never depend on, or affect, palace files.
// Uses the same texture sets and roughness response as the campsite houses, plus
// baked vertex masks from the ruin builder: R = moss, G = damp/grime, B = occlusion.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Which channel holds roughness (R for single-channel maps, G for Poly Haven ARM maps).
uniform vec4 roughness_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float roughness = 1.0;
// Lowest roughness allowed. Raise it for maps that turn into a white mirror under the flashlight.
uniform float roughness_floor = 0.0;
uniform float normal_depth = 1.0;
uniform vec2 uv_scale = vec2(1.0);

group_uniforms moss;
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 moss_tint : source_color = vec4(0.62, 0.68, 0.5, 1.0);
uniform float moss_meters = 1.8;
uniform float moss_strength = 1.0;
uniform float moss_from_world_up = 0.25;
uniform sampler2D breakup_noise : hint_default_white, filter_linear_mipmap, repeat_enable;

group_uniforms grime;
uniform float damp_darkening = 0.42;
uniform float occlusion_strength = 0.85;

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 base = texture(albedo_texture, uv).rgb * albedo_tint.rgb;
	float rough = dot(texture(roughness_texture, uv), roughness_channel) * roughness;
	rough = mix(roughness_floor, 1.0, clamp(rough, 0.0, 1.0));

	vec3 an = abs(world_nrm);
	vec2 muv = an.y > max(an.x, an.z) ? world_pos.xz : (an.x > an.z ? world_pos.zy : world_pos.xy);
	muv /= moss_meters;
	float breakup = texture(breakup_noise, world_pos.xz * 0.083 + vec2(world_pos.y * 0.057)).r;
	float moss_mask = COLOR.r * moss_strength + smoothstep(0.6, 0.95, world_nrm.y) * moss_from_world_up;
	moss_mask = smoothstep(0.32, 0.72, moss_mask * (0.55 + 0.9 * breakup));
	vec3 moss = texture(moss_albedo, muv).rgb * moss_tint.rgb;

	float damp = COLOR.g;
	base *= mix(1.0, 1.0 - damp_darkening, damp);
	base = mix(base, moss, moss_mask);
	ALBEDO = base;
	ROUGHNESS = clamp(mix(mix(rough, rough * 0.72, damp), 0.93, moss_mask), 0.05, 1.0);
	NORMAL_MAP = mix(texture(normal_texture, uv).rgb, texture(moss_normal, muv).rgb, moss_mask * 0.75);
	NORMAL_MAP_DEPTH = normal_depth;
	AO = mix(1.0, COLOR.b, occlusion_strength);
	AO_LIGHT_AFFECT = 0.2;
	SPECULAR = 0.5 - 0.25 * moss_mask;
}
