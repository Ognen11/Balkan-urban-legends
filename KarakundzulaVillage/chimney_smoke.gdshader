shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Smoke over a chimney: one card that turns to the camera, leans with the wind and plays a simulated plume.
// 128 frames in a loop, 16 across and 8 down. Red is how thick it is, green how much moonlight reaches it. Made by Source/bake_smoke.py.

uniform sampler2D frames : filter_linear_mipmap, repeat_disable;
uniform vec3 moonlit : source_color = vec3(0.30, 0.33, 0.39);
uniform vec3 shaded : source_color = vec3(0.10, 0.11, 0.135);
uniform vec2 wind = vec2(2.6, 0.9);  // how far the top of the smoke drifts, in metres east and south

varying float along;

void vertex() {
	along = 1.0 - UV.y;
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 to_camera = CAMERA_POSITION_WORLD - base;
	vec3 right = normalize(vec3(to_camera.z, 0.0, -to_camera.x) + vec3(0.0001, 0.0, 0.0));
	vec3 place = base + right * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	place.xz += wind * pow(along, 1.6);
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
}

vec2 plume(vec2 uv, float frame) {
	frame = mod(frame, 128.0);
	return texture(frames, (vec2(mod(frame, 16.0), floor(frame / 16.0)) + clamp(uv, 0.0, 1.0)) / vec2(16.0, 8.0)).rg;
}

void fragment() {
	// every chimney is at another moment of the film
	float frame = mod(TIME * 15.0, 128.0) + floor(fract(NODE_POSITION_WORLD.x * 7.31) * 128.0);
	vec2 smoke = mix(plume(UV, floor(frame)), plume(UV, floor(frame) + 1.0), fract(frame));
	ALBEDO = mix(shaded, moonlit, smoke.g);
	ALPHA = smoke.r * smoke.r * smoothstep(0.0, 0.03, along);
}
