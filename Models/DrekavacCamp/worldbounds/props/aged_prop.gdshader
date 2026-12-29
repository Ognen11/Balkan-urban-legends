shader_type spatial;
// Aged look for small decoration props whose own textures are almost plain (white porcelain,
// clean enamel). Keeps the prop's own normal/ARM maps and UV detail, and lays tileable surface,
// glaze, rust and grime layers over it in object space (so it works on any UV layout).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float base_mix : hint_range(0.0, 1.0) = 1.0;
uniform vec4 base_tint : source_color = vec4(1.0);
uniform float normal_depth = 1.0;
uniform float metallic_scale : hint_range(0.0, 1.0) = 1.0;
uniform float roughness_scale = 1.0;

// Body: tileable surface (e.g. earthenware clay) projected in object space.
uniform sampler2D surface_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float surface_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 surface_tint : source_color = vec4(1.0);
uniform float surface_scale = 4.0;       // repeats per metre
uniform float surface_roughness = 0.85;

// Glaze over the upper part (0 disables). Height is 0 at the base, 1 at the top.
uniform float glaze_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 glaze_color : source_color = vec4(0.18, 0.2, 0.08, 1.0);
uniform float glaze_line = 0.3;
uniform float glaze_roughness = 0.22;

// Rust / grime patches and dirt at the base.
uniform sampler2D grime_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.0;
uniform float grime_scale = 3.0;
uniform vec4 grime_tint : source_color = vec4(1.0);
uniform float grime_metallic = 0.0;
uniform float base_dirt : hint_range(0.0, 1.0) = 0.5;
uniform float base_dirt_height = 0.25;
uniform sampler2D breakup_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float noise_scale = 2.5;
uniform float object_height = 0.4;       // metres, for the glaze line and base dirt

varying vec3 obj_pos;
varying vec3 obj_nrm;

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
}

vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z + 1e-5);
}

// Godot needs one helper per sampler kind (colour, data, normal).
vec4 tri_color(sampler2D tex, vec3 p, vec3 n, float scale) {
	vec3 w = tri_weights(n);
	return texture(tex, p.zy * scale) * w.x + texture(tex, p.xz * scale) * w.y + texture(tex, p.xy * scale) * w.z;
}

float tri_noise(vec3 p, vec3 n, float scale) {
	vec3 w = tri_weights(n);
	return texture(breakup_noise, p.zy * scale).r * w.x + texture(breakup_noise, p.xz * scale).r * w.y + texture(breakup_noise, p.xy * scale).r * w.z;
}

vec3 tri_normal(vec3 p, vec3 n, float scale) {
	vec3 w = tri_weights(n);
	return texture(surface_normal, p.zy * scale).rgb * w.x + texture(surface_normal, p.xz * scale).rgb * w.y + texture(surface_normal, p.xy * scale).rgb * w.z;
}

void fragment() {
	vec4 base = texture(albedo_tex, UV);
	vec3 arm = texture(arm_tex, UV).rgb;
	vec3 col = mix(vec3(0.5), base.rgb, base_mix) * base_tint.rgb;
	float rough = clamp(arm.g * roughness_scale, 0.04, 1.0);
	float metal = arm.b * metallic_scale;

	float h = clamp(obj_pos.y / max(object_height, 0.01), 0.0, 1.0);
	float n1 = tri_noise(obj_pos, obj_nrm, noise_scale);
	float n2 = tri_noise(obj_pos + vec3(0.37, 0.11, 0.73), obj_nrm, noise_scale * 3.1);

	if (surface_amount > 0.0) {
		vec3 s = tri_color(surface_tex, obj_pos, obj_nrm, surface_scale).rgb * surface_tint.rgb;
		col = mix(col, s, surface_amount);
		rough = mix(rough, surface_roughness, surface_amount);
		metal = mix(metal, 0.0, surface_amount);
	}
	if (glaze_amount > 0.0) {
		// Uneven glaze edge with drips running down.
		float edge = glaze_line + (n1 - 0.5) * 0.12 - smoothstep(0.55, 0.9, n2) * 0.12;
		float g = smoothstep(edge - 0.02, edge + 0.02, h) * glaze_amount;
		vec3 gc = glaze_color.rgb * (0.75 + 0.5 * n2);
		col = mix(col, gc, g);
		rough = mix(rough, glaze_roughness + n2 * 0.15, g);
	}
	if (grime_amount > 0.0) {
		float m = smoothstep(0.62 - grime_amount * 0.45, 0.78 - grime_amount * 0.4, n1 * 0.7 + n2 * 0.3);
		vec3 gr = tri_color(grime_tex, obj_pos, obj_nrm, grime_scale).rgb * grime_tint.rgb;
		col = mix(col, gr, m);
		rough = mix(rough, 0.9, m);
		metal = mix(metal, grime_metallic, m);
	}
	// Dirt creeping up from where the prop stands.
	float dirt = (1.0 - smoothstep(0.0, base_dirt_height, h + (n2 - 0.5) * 0.08)) * base_dirt;
	col = mix(col, col * vec3(0.32, 0.27, 0.2), dirt);
	rough = mix(rough, 1.0, dirt);

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.6;
	vec3 nm = texture(normal_tex, UV).rgb;
	if (surface_amount > 0.0) {
		vec3 sn = tri_normal(obj_pos, obj_nrm, surface_scale);
		nm = normalize(mix(nm, sn, surface_amount * 0.6) * 2.0 - 1.0) * 0.5 + 0.5;
	}
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_depth;
}
