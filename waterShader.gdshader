// Water adapted from StandardMaterial3D, with flow following the river mesh's UVs.

shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color;
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform ivec2 albedo_texture_size;
uniform float point_size : hint_range(0.1, 128.0, 0.1);

uniform float roughness : hint_range(0.0, 1.0);
uniform sampler2D texture_metallic : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 metallic_texture_channel;
uniform sampler2D texture_roughness : hint_roughness_r, filter_linear_mipmap, repeat_enable;

uniform float specular : hint_range(0.0, 1.0, 0.01);
uniform float metallic : hint_range(0.0, 1.0, 0.01);

uniform sampler2D texture_refraction : filter_linear_mipmap, repeat_enable;
uniform float refraction : hint_range(-1.0, 1.0, 0.001);
uniform vec4 refraction_texture_channel;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

uniform sampler2D texture_normal : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_scale : hint_range(-16.0, 16.0);
varying vec3 uv1_triplanar_pos;

uniform float uv1_blend_sharpness : hint_range(0.0, 150.0, 0.001);
varying vec3 uv1_power_normal;

uniform vec3 uv1_scale;
uniform vec3 uv1_offset;
uniform vec3 uv2_scale;
uniform vec3 uv2_offset;
uniform float shore_fade_distance : hint_range(0.05, 2.0, 0.05) = 0.4;
uniform float stream_length : hint_range(1.0, 5000.0) = 1498.535;
uniform float stream_width : hint_range(1.0, 100.0) = 32.0;
uniform float bank_blend_distance : hint_range(0.1, 5.0, 0.1) = 1.5;
uniform bool full_refraction = true;
varying vec3 water_world_position;

void vertex() {
	water_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// U stays between the banks; V follows the curved channel downstream.
	// Only V scrolls, so the pattern never travels sideways across a bank.
	uv1_triplanar_pos = vec3(UV.x * stream_width * uv1_scale.x + uv1_offset.x,
		0.0, UV.y * stream_length * uv1_scale.z + uv1_offset.z - TIME * 0.05);
	uv1_power_normal = vec3(0.0, 1.0, 0.0);
}

vec4 triplanar_texture(sampler2D p_sampler, vec3 p_weights, vec3 p_triplanar_pos) {
	return texture(p_sampler, p_triplanar_pos.xz);
}

vec3 scene_view_position(vec2 screen_uv, mat4 inverse_projection) {
	float depth = textureLod(depth_texture, screen_uv, 0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec4 ndc = vec4(screen_uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
	#else
		vec4 ndc = vec4(screen_uv * 2.0 - 1.0, depth, 1.0);
	#endif
	vec4 position = inverse_projection * ndc;
	return position.xyz / position.w;
}

void fragment() {
	// Fade against the actual terrain depth, rather than drawing a hard mesh edge.
	vec3 bed_view = scene_view_position(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 bed_world = (INV_VIEW_MATRIX * vec4(bed_view, 1.0)).xyz;
	float depth_gap = max(0.0, VERTEX.z - bed_view.z);
	float water_depth = FRONT_FACING ? max(0.0, water_world_position.y - bed_world.y) : depth_gap;
	float bank_distance = min(UV.x, 1.0 - UV.x) * stream_width;
	float shoreline = FRONT_FACING ? smoothstep(0.0, shore_fade_distance, water_depth)
		: smoothstep(0.0, bank_blend_distance, bank_distance) * smoothstep(0.0, 0.14, depth_gap);
	float stream_strength = smoothstep(0.0, bank_blend_distance, bank_distance)
		* smoothstep(0.0, shore_fade_distance * 1.5, water_depth);
	// Orient normal mapping to the river's curved UVs rather than fixed world axes.
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec2 duvdx = dFdx(UV);
	vec2 duvdy = dFdy(UV);
	float orientation = (duvdx.x * duvdy.y - duvdx.y * duvdy.x) < 0.0 ? -1.0 : 1.0;
	TANGENT = normalize((dpdx * duvdy.y - dpdy * duvdx.y) * orientation);
	BINORMAL = -normalize((dpdy * duvdx.x - dpdx * duvdy.x) * orientation);
	vec4 albedo_tex = triplanar_texture(texture_albedo, uv1_power_normal, uv1_triplanar_pos);
	ALBEDO = albedo.rgb * albedo_tex.rgb;

	float metallic_tex = dot(triplanar_texture(texture_metallic, uv1_power_normal, uv1_triplanar_pos), metallic_texture_channel);
	METALLIC = metallic_tex * metallic;
	SPECULAR = specular * 0.58;

	vec4 roughness_texture_channel = vec4(1.0, 0.0, 0.0, 0.0);
	float roughness_tex = dot(triplanar_texture(texture_roughness, uv1_power_normal, uv1_triplanar_pos), roughness_texture_channel);
	ROUGHNESS = clamp(0.16 + roughness_tex * roughness, 0.16, 1.0);

	// Normal Map: Enabled
	NORMAL_MAP = triplanar_texture(texture_normal, uv1_power_normal, uv1_triplanar_pos).rgb;
	NORMAL_MAP_DEPTH = normal_scale * stream_strength;
	// The shallow band picks up silty bank color while the deeper channel stays cool.
	ALBEDO *= mix(vec3(1.14, 1.06, 0.77), vec3(0.81, 0.96, 1.05),
		smoothstep(0.0, 1.1, water_depth));

	// Reconstruct the water normal for refraction and the underwater edge tint.
	vec3 unpacked_normal = NORMAL_MAP;
	unpacked_normal.xy = unpacked_normal.xy * 2.0 - 1.0;
	unpacked_normal.z = sqrt(max(0.0, 1.0 - dot(unpacked_normal.xy, unpacked_normal.xy)));
	vec3 ref_normal = normalize(TANGENT * unpacked_normal.x * NORMAL_MAP_DEPTH
		+ BINORMAL * unpacked_normal.y * NORMAL_MAP_DEPTH + NORMAL * max(unpacked_normal.z, 0.1));
	ALPHA = shoreline;
	if (!full_refraction) {
		float grazing = pow(1.0 - clamp(abs(dot(ref_normal, VIEW)), 0.0, 1.0), 3.0);
		ALPHA *= mix(0.32, 0.62, grazing);
		if (!FRONT_FACING) {
			EMISSION = ALBEDO * 0.16 * EXPOSURE;
			ALPHA *= 0.85;
		}
	} else {
		float edge_refraction = smoothstep(0.0, shore_fade_distance * 2.0, water_depth);
		vec2 ref_ofs = clamp(SCREEN_UV - ref_normal.xy
			* dot(triplanar_texture(texture_refraction, uv1_power_normal, uv1_triplanar_pos), refraction_texture_channel)
			* refraction * edge_refraction * stream_strength, vec2(0.001), vec2(0.999));

		float ref_amount = 1.0 - albedo.a * albedo_tex.a;

		vec3 refracted_view = scene_view_position(ref_ofs, INV_PROJECTION_MATRIX);
		vec3 refracted_world = (INV_VIEW_MATRIX * vec4(refracted_view, 1.0)).xyz;
		// Reject dry banks and foreground objects instead of stretching them into the river.
		float correct_side = FRONT_FACING ? step(refracted_world.y, water_world_position.y - 0.02)
			: step(water_world_position.y - 0.03, refracted_world.y);
		float valid_refraction = correct_side * smoothstep(0.0, 0.3, VERTEX.z - refracted_view.z);

		// If the depth buffer is lower then the model's Z position, use the refracted UV, otherwise use the normal screen UV.
		// At low depth differences, decrease refraction intensity to avoid sudden discontinuities.
		EMISSION += textureLod(screen_texture, mix(SCREEN_UV, ref_ofs, valid_refraction), ROUGHNESS * 8.0).rgb * ref_amount * EXPOSURE;
		ALBEDO *= 1.0 - ref_amount;
		// Force transparency on the material (required for refraction).
		if (!FRONT_FACING) {
			float grazing = pow(1.0 - clamp(abs(dot(ref_normal, VIEW)), 0.0, 1.0), 3.0);
			vec3 transmitted = textureLod(screen_texture, mix(SCREEN_UV, ref_ofs, valid_refraction), 0.5).rgb;
			vec3 water_tint = mix(vec3(1.0), albedo.rgb, 0.24 + 0.26 * grazing);
			vec3 surface_glint = albedo.rgb * (0.045 + 0.19 * grazing) * stream_strength;
			EMISSION = (transmitted * water_tint + surface_glint) * EXPOSURE;
			ALPHA *= mix(0.67, 0.92, grazing);
		}
	}
}
