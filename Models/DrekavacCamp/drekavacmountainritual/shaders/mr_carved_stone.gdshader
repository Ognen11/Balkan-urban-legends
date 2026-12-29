// Mountain sanctuary carved stone (altar, pillars, binding circle, stelae).
// Object-space triplanar sampling (sculpted meshes have no UVs to stretch) with the same
// baked vertex masks as the palace ruins: R = moss, G = damp / old ritual stains, B = occlusion,
// A = 1 - lime infill (chalk-whitened carvings that stay readable under a flashlight).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 stone_tint : source_color = vec4(0.78, 0.77, 0.73, 1.0);
uniform float desaturate = 0.45;
uniform float tile_meters = 1.6;
uniform float normal_depth = 1.0;
uniform float blend_sharpness = 6.0;

group_uniforms moss;
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 moss_tint : source_color = vec4(0.55, 0.62, 0.42, 1.0);
uniform float moss_meters = 1.4;
uniform float moss_strength = 1.0;
uniform float moss_from_up = 0.3;
uniform sampler2D breakup_noise : hint_default_white, filter_linear_mipmap, repeat_enable;

group_uniforms stains;
uniform vec4 stain_color : source_color = vec4(0.16, 0.06, 0.045, 1.0);
uniform float stain_strength = 0.0;
uniform float damp_darkening = 0.4;
uniform float occlusion_strength = 0.9;
uniform vec4 chalk_color : source_color = vec4(0.82, 0.8, 0.74, 1.0);

varying vec3 obj_pos;
varying vec3 obj_nrm;
varying vec3 world_nrm;

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 triw(vec3 n) {
	vec3 w = pow(abs(n), vec3(blend_sharpness));
	return w / max(dot(w, vec3(1.0)), 1e-4);
}

vec4 tri(sampler2D tex, vec3 p, vec3 w, float scale) {
	return texture(tex, p.zy / scale) * w.x + texture(tex, p.xz / scale) * w.y + texture(tex, p.xy / scale) * w.z;
}

void fragment() {
	vec3 w = triw(obj_nrm);
	vec3 base = tri(stone_albedo, obj_pos, w, tile_meters).rgb;
	float g = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(base, vec3(g), desaturate) * stone_tint.rgb;
	vec3 arm = tri(stone_arm, obj_pos, w, tile_meters).rgb;
	vec3 nm = tri(stone_normal, obj_pos, w, tile_meters).rgb;

	float breakup = texture(breakup_noise, obj_pos.xz * 0.35 + vec2(obj_pos.y * 0.21)).r;
	float moss_mask = COLOR.r * moss_strength + smoothstep(0.55, 0.95, world_nrm.y) * moss_from_up;
	moss_mask = smoothstep(0.3, 0.75, moss_mask * (0.5 + breakup));
	vec3 moss = tri(moss_albedo, obj_pos, w, moss_meters).rgb * moss_tint.rgb;
	vec3 moss_n = tri(moss_normal, obj_pos, w, moss_meters).rgb;

	float damp = COLOR.g;
	base *= mix(1.0, 1.0 - damp_darkening, damp);
	base = mix(base, stain_color.rgb, clamp(damp * stain_strength * (0.6 + 0.6 * breakup), 0.0, 1.0));
	float chalk = 1.0 - COLOR.a;
	base = mix(base, chalk_color.rgb, chalk * 0.85);
	base = mix(base, moss, moss_mask);
	ALBEDO = base;
	ROUGHNESS = clamp(mix(mix(arm.g, arm.g * 0.7, damp), 0.95, moss_mask), 0.2, 1.0);
	NORMAL_MAP = mix(nm, moss_n, moss_mask * 0.7);
	NORMAL_MAP_DEPTH = normal_depth;
	AO = mix(1.0, COLOR.b, occlusion_strength) * arm.r;
	AO_LIGHT_AFFECT = 0.25;
	SPECULAR = 0.45 - 0.2 * moss_mask;
}
