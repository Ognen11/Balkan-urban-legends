shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// One lick of flame, a particle that plays a piece of a simulated fire.

#include "res://KarakundzulaVillage/fire_frames.gdshaderinc"

varying float life;
varying float kind;

void vertex() {
	life = INSTANCE_CUSTOM.y;
	kind = INSTANCE_CUSTOM.x + float(INSTANCE_ID) * 1.37;
	// upright, turned to the camera
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 to_camera = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 right = normalize(vec3(to_camera.z, 0.0, -to_camera.x) + vec3(0.0001, 0.0, 0.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * size, 0.0), vec4(0.0, size, 0.0, 0.0), vec4(cross(right, vec3(0.0, 1.0, 0.0)) * size, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float heat = fire_heat(UV, floor(kind * 41.0) + life * 24.0);
	// soft all round: neither the bed of the fire nor the rim of the card may show
	heat *= smoothstep(0.95, 0.72, UV.y) * smoothstep(0.0, 0.2, UV.y);
	ALBEDO = fire_color(heat);
	ALPHA = smoothstep(0.0, 0.7, heat) * 0.42 * smoothstep(0.0, 0.2, life) * smoothstep(1.0, 0.45, life);
}
