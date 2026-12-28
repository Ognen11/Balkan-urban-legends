shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
// Flames on one upright card that turns to the camera and plays a simulated fire.

#include "fire_frames.gdshaderinc"

void vertex() {
	vec3 to_camera = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 right = normalize(vec3(to_camera.z, 0.0, -to_camera.x) + vec3(0.0001, 0.0, 0.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(cross(right, vec3(0.0, 1.0, 0.0)), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	// every hearth is at another moment of the film
	float heat = fire_heat(UV, mod(TIME * 30.0, 128.0) + floor(fract(NODE_POSITION_WORLD.x * 7.31) * 128.0));
	ALBEDO = fire_color(heat);
	ALPHA = smoothstep(0.0, 0.55, heat);
}
