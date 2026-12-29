// Cliffs, scaled rock formations and the terrain cliff skin: world-space triplanar rock with
// moss on upward / shaded faces. Texture coordinates come from world position, so any scale,
// any slope and any mesh shape keeps the same texel density: nothing can stretch.
// Normal maps are blended per projection in world space (whiteout blend) and written to
// NORMAL, which keeps lighting correct on every face (a tangent-space NORMAL_MAP would be wrong
// for triplanar sampling).
// use_vertex_masks: COLOR.r = moss amount, COLOR.g = cavity/AO (set by the cliff-skin builder).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 rock_tint : source_color = vec4(0.62, 0.62, 0.6, 1.0);
uniform float desaturate = 0.35;
uniform float tile_meters = 3.5;
uniform float detail_meters = 0.9;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 moss_tint : source_color = vec4(0.5, 0.58, 0.38, 1.0);
uniform float moss_amount = 0.55;
uniform float moss_meters = 1.2;
uniform sampler2D breakup_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_vertex_masks = false;
uniform float strata_strength : hint_range(0.0, 0.5) = 0.12;
uniform float macro_strength : hint_range(0.0, 0.6) = 0.22;

varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(6.0));
	return w / max(dot(w, vec3(1.0)), 1e-5);
}

vec4 tri(sampler2D t, vec3 p, vec3 w, float s) {
	return texture(t, p.zy / s) * w.x + texture(t, p.xz / s) * w.y + texture(t, p.xy / s) * w.z;
}

// Whiteout-blended triplanar normal (world space).
vec3 tri_normal(sampler2D t, vec3 p, vec3 n, vec3 w, float s, float strength) {
	vec3 tx = texture(t, p.zy / s).xyz * 2.0 - 1.0;
	vec3 ty = texture(t, p.xz / s).xyz * 2.0 - 1.0;
	vec3 tz = texture(t, p.xy / s).xyz * 2.0 - 1.0;
	tx.xy *= strength; ty.xy *= strength; tz.xy *= strength;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

void fragment() {
	vec3 n = normalize(wnrm);
	// Simplified or steep parts have stored normals far from the real surface; projecting along those smeared the rock.
	vec3 face = normalize(cross(dFdx(wpos), dFdy(wpos)));
	face *= sign(dot(face, n) + 1e-5);
	vec3 w = tri_weights(normalize(mix(face, n, smoothstep(0.7, 0.95, dot(face, n)))));
	vec3 a = tri(rock_albedo, wpos, w, tile_meters).rgb;
	vec3 a2 = tri(rock_albedo, wpos + vec3(7.3, 1.1, 3.7), w, detail_meters).rgb;
	a = mix(a, a * (a2 * 1.6), 0.45);
	float g = dot(a, vec3(0.299, 0.587, 0.114));
	a = mix(a, vec3(g), desaturate) * rock_tint.rgb;
	// large-scale tone variation and faint sedimentary banding break up repetition at distance
	float macro = texture(breakup_noise, wpos.xz * 0.006 + vec2(wpos.y * 0.004)).r;
	float strata = sin(wpos.y * 1.9 + texture(breakup_noise, wpos.xz * 0.02).r * 6.0) * 0.5 + 0.5;
	a *= (1.0 - macro_strength * 0.5) + macro_strength * macro;
	a *= 1.0 - strata_strength * strata * (1.0 - n.y * n.y);
	vec3 arm = tri(rock_arm, wpos, w, tile_meters).rgb;
	vec3 nr = tri_normal(rock_normal, wpos, n, w, tile_meters, normal_strength);
	vec3 nd = tri_normal(rock_normal, wpos + vec3(7.3, 1.1, 3.7), n, w, detail_meters, normal_strength * 0.7);
	vec3 nw = normalize(nr + nd - n);
	float br = texture(breakup_noise, wpos.xz * 0.05 + vec2(wpos.y * 0.03)).r;
	float m = smoothstep(0.45, 0.9, n.y) * moss_amount + smoothstep(-0.2, -0.75, n.z) * 0.25 * moss_amount;
	float cavity = 1.0;
	if (use_vertex_masks) {
		m = max(m, COLOR.r * moss_amount * smoothstep(0.2, 0.7, n.y));
		cavity = COLOR.g;
	}
	m = smoothstep(0.35, 0.7, m * (0.4 + 1.2 * br));
	vec3 moss = tri(moss_albedo, wpos, w, moss_meters).rgb * moss_tint.rgb;
	vec3 mn = tri_normal(moss_normal, wpos, n, w, moss_meters, 1.0);
	ALBEDO = mix(a, moss, m) * mix(1.0, cavity, 0.8);
	ROUGHNESS = mix(clamp(arm.g * 1.05, 0.55, 1.0), 0.95, m);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(nw, mn, m * 0.7)), 0.0)).xyz);
	AO = arm.r * cavity;
	AO_LIGHT_AFFECT = 0.3;
}
