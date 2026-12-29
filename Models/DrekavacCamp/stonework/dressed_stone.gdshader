// Dressed stone for single blocks (steps, arch stones, piers, slabs) of the palace and the sanctuary.
// The fort trim sheet is made for long wall bands: one block only covered a 120 px cell of it, so steps and
// arch stones looked blurred. This samples a seamless stone in object space instead, at the same scale on
// every block, so nothing can stretch. UV2 holds a random pair per block (written by the repair tool), so
// neighbouring blocks never continue each other's pattern.
// Vertex masks as in ruin_surface: R = moss, G = damp / grime, B = occlusion.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_meters = 1.5;
uniform float normal_strength = 1.0;
uniform float block_variation = 0.16;
uniform float roughness = 0.96;

group_uniforms moss;
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 moss_tint : source_color = vec4(0.62, 0.68, 0.5, 1.0);
uniform float moss_meters = 1.8;
uniform float moss_strength = 0.8;
uniform float moss_from_world_up = 0.25;
uniform sampler2D breakup_noise : hint_default_white, filter_linear_mipmap, repeat_enable;

group_uniforms grime;
uniform float damp_darkening = 0.42;
uniform float occlusion_strength = 0.85;

varying vec3 obj_pos;
varying vec3 obj_nrm;
varying vec3 world_pos;
varying vec3 world_nrm;
varying flat vec2 block;

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	block = UV2;
}

void fragment() {
	vec3 n = normalize(obj_nrm);
	vec3 w = pow(abs(n), vec3(8.0));
	w /= max(w.x + w.y + w.z, 1e-4);
	vec3 p = obj_pos / tile_meters + vec3(block.x, block.y, fract(block.x * 7.31 + block.y * 3.17)) * 5.0;
	vec2 ux = vec2(p.z, -p.y), uy = p.xz, uz = vec2(p.x, -p.y);

	vec3 base = texture(stone_albedo, ux).rgb * w.x + texture(stone_albedo, uy).rgb * w.y + texture(stone_albedo, uz).rgb * w.z;
	base *= albedo_tint.rgb * (1.0 + block_variation * (block.y * 2.0 - 1.0));
	float rough = (texture(stone_arm, ux).g * w.x + texture(stone_arm, uy).g * w.y + texture(stone_arm, uz).g * w.z) * roughness;

	// Triplanar normal without tangents: tilt the surface normal along each projection's axes.
	vec2 nx = (texture(stone_normal, ux).xy * 2.0 - 1.0) * normal_strength;
	vec2 ny = (texture(stone_normal, uy).xy * 2.0 - 1.0) * normal_strength;
	vec2 nz = (texture(stone_normal, uz).xy * 2.0 - 1.0) * normal_strength;
	vec3 bumped = n + vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, -ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z;

	vec3 an = abs(world_nrm);
	vec2 muv = an.y > max(an.x, an.z) ? world_pos.xz : (an.x > an.z ? world_pos.zy : world_pos.xy);
	float breakup = texture(breakup_noise, world_pos.xz * 0.083 + vec2(world_pos.y * 0.057)).r;
	float moss_mask = COLOR.r * moss_strength + smoothstep(0.6, 0.95, world_nrm.y) * moss_from_world_up;
	moss_mask = smoothstep(0.32, 0.72, moss_mask * (0.55 + 0.9 * breakup));
	vec3 moss = texture(moss_albedo, muv / moss_meters).rgb * moss_tint.rgb;

	float damp = COLOR.g;
	base *= mix(1.0, 1.0 - damp_darkening, damp);
	ALBEDO = mix(base, moss, moss_mask);
	ROUGHNESS = clamp(mix(mix(rough, rough * 0.8, damp), 0.93, moss_mask), 0.35, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * mix(normalize(bumped), n, moss_mask * 0.6), 0.0)).xyz);
	AO = mix(1.0, COLOR.b, occlusion_strength);
	AO_LIGHT_AFFECT = 0.2;
	SPECULAR = 0.35 - 0.15 * moss_mask;
}
