// Carved guardian stone: trim-sheet ashlar block with a chiselled symbol relief.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_roughness : hint_default_white, filter_linear_mipmap_anisotropic;
// Region of the trim sheet used for this block (offset.xy, size.xy) in UV space.
uniform vec4 stone_region = vec4(0.25, 0.42, 0.125, 0.125);
uniform sampler2D symbol_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D symbol_occlusion : hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 albedo_tint : source_color = vec4(0.92, 0.9, 0.86, 1.0);
uniform float symbol_depth = 1.6;
uniform float dust = 0.0;

void fragment() {
	vec2 suv = stone_region.xy + clamp(UV, vec2(0.0), vec2(1.0)) * stone_region.zw;
	float occ = texture(symbol_occlusion, UV).r;
	vec3 base = texture(stone_albedo, suv).rgb * albedo_tint.rgb;
	base *= mix(0.42, 1.0, occ);
	base = mix(base, vec3(0.55, 0.52, 0.47), dust * (1.0 - occ) * 0.6);
	ALBEDO = base;
	ROUGHNESS = clamp(texture(stone_roughness, suv).r * 1.05, 0.4, 1.0);
	vec3 n_stone = texture(stone_normal, suv).rgb * 2.0 - 1.0;
	vec3 n_sym = texture(symbol_normal, UV).rgb * 2.0 - 1.0;
	n_sym.xy *= symbol_depth;
	vec3 n = normalize(vec3(n_stone.xy + n_sym.xy, n_stone.z * n_sym.z));
	NORMAL_MAP = n * 0.5 + 0.5;
	AO = mix(0.55, 1.0, occ);
}
