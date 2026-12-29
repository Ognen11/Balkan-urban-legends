shader_type spatial;
// Stone for older building pieces whose stored normals or UVs are wrong (church and house arches, the church altar).
// Position comes from the object in metres and direction from the real surface, so nothing can stretch.
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_meters = 1.6;
uniform float normal_strength = 1.0;
uniform float roughness_floor = 0.6;

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	opos = VERTEX * size;
	onrm = NORMAL / size;
}

void fragment() {
	vec3 face = normalize(cross(dFdx(opos), dFdy(opos)));
	vec3 smooth_n = normalize(onrm);
	face *= sign(dot(face, smooth_n) + 1e-5);
	// keep the stored normal where it is close to the surface (rounded edges), drop it where it is wrong
	vec3 n = normalize(mix(face, smooth_n, smoothstep(0.75, 0.92, dot(face, smooth_n))));
	vec3 w = pow(abs(face), vec3(8.0));
	w /= w.x + w.y + w.z;
	vec2 ux = vec2(opos.z, -opos.y) / tile_meters;
	vec2 uy = opos.xz / tile_meters;
	vec2 uz = vec2(opos.x, -opos.y) / tile_meters;
	ALBEDO = (texture(stone_albedo, ux).rgb * w.x + texture(stone_albedo, uy).rgb * w.y + texture(stone_albedo, uz).rgb * w.z) * albedo_tint.rgb;
	vec3 arm = texture(stone_arm, ux).rgb * w.x + texture(stone_arm, uy).rgb * w.y + texture(stone_arm, uz).rgb * w.z;
	vec2 tx = texture(stone_normal, ux).xy * 2.0 - 1.0;
	vec2 ty = texture(stone_normal, uy).xy * 2.0 - 1.0;
	vec2 tz = texture(stone_normal, uz).xy * 2.0 - 1.0;
	vec3 bump = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, -ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
	n = normalize(n + bump * normal_strength);
	// back to view space (inverse transpose, so non-uniform scale stays correct; opos already holds the size)
	mat3 rot = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	NORMAL = normalize((VIEW_MATRIX * vec4(rot * n, 0.0)).xyz);
	ROUGHNESS = mix(roughness_floor, 1.0, arm.g);
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.2;
	SPECULAR = 0.4;
}
