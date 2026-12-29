// Hand-cut guardian stone (frame and carved slabs), with a red glow in the carved grooves.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
// R = occlusion, G = roughness
uniform sampler2D stone_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform float relief : hint_range(0.0, 2.0) = 1.0;

group_uniforms close_up;
// Fine grain that only fades in when you stand close, so the stone stays sharp at arm's length.
uniform sampler2D grain_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 grain_scale = vec2(4.0);
uniform float grain_strength : hint_range(0.0, 1.0) = 0.5;

group_uniforms glow;
// Red glow in the carved grooves. The guardian script raises `glow` while the stone is pressed in.
uniform sampler2D symbol_mask : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 glow_color : source_color = vec4(1.0, 0.06, 0.03, 1.0);
uniform float glow_energy = 1.5;
uniform float halo_energy = 0.8;
// The project uses physical light units, so EMISSION is in nits. This many nits read as 1.0 on screen
// with the default camera sensitivity (ISO 100).
const float NITS = 30720.0;
instance uniform float glow : hint_range(0.0, 1.5) = 0.0;

varying float front;

void vertex() {
	front = smoothstep(0.5, 0.9, NORMAL.z); // only the carved face glows, not the sides of the block
}

void fragment() {
	vec3 orm = texture(stone_orm, UV).rgb;
	vec3 base = texture(stone_albedo, UV).rgb * albedo_tint.rgb;
	vec3 n = texture(stone_normal, UV).rgb * 2.0 - 1.0;
	n.z = sqrt(max(0.0, 1.0 - dot(n.xy, n.xy)));
	n.xy *= relief;

	float near = grain_strength * (1.0 - smoothstep(1.2, 4.0, length(VERTEX)));
	if (near > 0.001) {
		vec2 guv = UV * grain_scale;
		float g = dot(texture(grain_albedo, guv).rgb, vec3(0.333));
		float g_soft = dot(textureLod(grain_albedo, guv, 4.0).rgb, vec3(0.333));
		base *= clamp(1.0 + (g / max(g_soft, 0.02) - 1.0) * near, 0.5, 1.6);
		n.xy += (texture(grain_normal, guv).rg * 2.0 - 1.0) * near * 0.8;
	}

	ALBEDO = base;
	ROUGHNESS = clamp(orm.g, 0.4, 1.0);
	SPECULAR = 0.3;
	NORMAL_MAP = normalize(n) * 0.5 + 0.5;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.35;
	if (glow > 0.001) {
		float groove = texture(symbol_mask, UV).r;
		// the small mip levels are a cheap blur: light bleeding out over the stone
		float halo = (textureLod(symbol_mask, UV, 4.0).r + textureLod(symbol_mask, UV, 5.0).r
			+ textureLod(symbol_mask, UV, 6.0).r) / 3.0;
		float ember = 0.9 + 0.07 * sin(TIME * 1.9 + UV.y * 5.0) + 0.03 * sin(TIME * 5.3 + UV.x * 9.0);
		float heat = mix(0.45, 1.0, textureLod(symbol_mask, UV, 3.0).r); // cooler towards the groove edges
		EMISSION = glow_color.rgb * (groove * heat * glow_energy + halo * halo_energy) * ember * glow * front * NITS;
	}
}
