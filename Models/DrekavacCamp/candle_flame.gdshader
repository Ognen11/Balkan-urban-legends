shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

instance uniform float phase = 0.0;
// 1 = the flame follows the scale of its node. The village flames keep their fixed size.
instance uniform float scaled = 0.0;

void vertex() {
	// Face the camera horizontally so the bottom stays on the wick.
	vec3 to_camera = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	float size = mix(1.0, length(MODEL_MATRIX[1].xyz), scaled);
	vec3 right = normalize(vec3(to_camera.z, 0.0, -to_camera.x) + vec3(0.0001, 0.0, 0.0));
	vec3 up = vec3(0.0, 1.0, 0.0);
	mat4 flame_model = mat4(vec4(right * size, 0.0), vec4(up * size, 0.0),
		vec4(cross(right, up), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * flame_model;
}

void fragment() {
	float t = TIME + phase;
	float height = 0.85 + 0.055 * sin(t * 8.7) + 0.045 * sin(t * 13.4);
	float y = (1.0 - UV.y - 0.055) / height;
	float sway = (sin(t * 5.3 + y * 3.2) * 0.075
		+ sin(t * 9.1 + y * 5.5) * 0.04) * max(y, 0.0);
	float x = abs(UV.x - 0.5 - sway - 0.04 * y * y);
	float taper = pow(max(1.0 - y, 0.0), 0.80);
	float base = smoothstep(-0.02, 0.12, y);
	float width = 0.27 * taper * mix(0.32, 1.0, base) * (0.96 + 0.07 * sin(t * 7.9));
	float silhouette = 1.0 - smoothstep(width * 0.79, max(width, 0.001), x);
	float hot_core = (1.0 - smoothstep(width * 0.24, max(width * 0.87, 0.001), x))
		* smoothstep(0.06, 0.29, y) * (1.0 - smoothstep(0.56, 0.98, y));
	float blue_base = (1.0 - smoothstep(0.025, 0.19, y)) * (1.0 - hot_core);
	vec3 amber = mix(vec3(1.02, 0.18, 0.016), vec3(1.8, 0.82, 0.13), smoothstep(0.07, 0.65, y));
	vec3 flame = mix(amber, vec3(3.2, 2.54, 1.12), hot_core);
	flame = mix(flame, vec3(0.22, 0.38, 0.83), blue_base * 0.68);
	ALBEDO = flame;
	ALPHA = silhouette * smoothstep(-0.013, 0.065, y) * (1.0 - smoothstep(0.91, 1.0, y));
}
