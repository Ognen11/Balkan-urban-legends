// Old laboratory glass: transparent with Fresnel reflections and a layer of settled dust.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 glass_tint : source_color = vec4(0.78, 0.82, 0.78, 0.12);
uniform float roughness = 0.08;
uniform sampler2D dust_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float dust_amount = 0.55;
uniform vec4 dust_color : source_color = vec4(0.52, 0.49, 0.44, 1.0);

varying vec3 local_pos;
varying vec3 local_nrm;

void vertex() {
	local_pos = VERTEX;
	local_nrm = NORMAL;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec2 duv = vec2(atan(local_pos.z, local_pos.x) * 0.5, local_pos.y * 6.0);
	float d = texture(dust_noise, duv).r;
	float settled = clamp(local_nrm.y * 0.8 + 0.35, 0.0, 1.0);
	float dust = clamp((d * 1.3 - 0.25) * dust_amount * settled + dust_amount * 0.18, 0.0, 0.85);
	// clear glass has almost no diffuse response; colour comes from what is behind it, reflections and dust
	ALBEDO = mix(glass_tint.rgb * 0.04, dust_color.rgb, dust);
	ALPHA = clamp(glass_tint.a + fres * 0.5 + dust * 0.7, 0.0, 0.95);
	ROUGHNESS = mix(roughness, 0.9, dust);
	METALLIC = 0.0;
	SPECULAR = mix(0.75, 0.2, dust);
}
