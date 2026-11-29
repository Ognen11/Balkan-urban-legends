shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D ripple_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 shallow_color : source_color = vec4(0.10,0.30,0.27,1.0);
uniform vec4 deep_color : source_color = vec4(0.025,0.14,0.18,1.0);
uniform float shore_blend_distance : hint_range(0.1,3.0) = 1.2;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 riverbed_position(vec2 screen_uv, float depth, mat4 inverse_projection, mat4 inverse_view) {
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(screen_uv, depth) * 2.0 - 1.0;
	#else
		vec3 ndc = vec3(screen_uv * 2.0 - 1.0, depth);
	#endif
	vec4 view_position = inverse_projection * vec4(ndc, 1.0);
	return (inverse_view * vec4(view_position.xyz / view_position.w, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	vec2 flow = vec2(0.012,-0.028) * TIME;
	vec2 broad_ripples = texture(ripple_normal,p*0.075+flow).rg*2.0-1.0;
	vec2 fine_ripples = texture(ripple_normal,p*0.19-flow*0.7).rg*2.0-1.0;
	vec2 slope = broad_ripples*0.19+fine_ripples*0.085;
	vec3 surface_normal = normalize(vec3(-slope.x,1.0,-slope.y));
	NORMAL = mat3(VIEW_MATRIX) * (FRONT_FACING ? surface_normal : -surface_normal);

	float depth_sample = texture(scene_depth, SCREEN_UV).r;
	float water_depth = 7.65;
	if (depth_sample > 0.0) {
		vec3 bed = riverbed_position(SCREEN_UV, depth_sample, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		water_depth = max(0.0, world_position.y - bed.y);
	}
	float depth_tint = 1.0-exp(-water_depth*0.38);
	float grazing = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	float shoreline = smoothstep(0.0, shore_blend_distance, water_depth);

	ALBEDO = mix(shallow_color.rgb,deep_color.rgb,depth_tint);
	EMISSION = ALBEDO*0.2;
	ROUGHNESS = mix(0.25,0.16,depth_tint);
	SPECULAR = 0.65;
	ALPHA = shoreline*mix(mix(0.25,0.78,depth_tint),0.91,grazing);
}
