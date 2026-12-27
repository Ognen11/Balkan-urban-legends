shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
// Flames on one upright card that turns to the camera. Noise climbs through a shape that narrows upwards.

void vertex() {
	vec3 to_camera = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 right = normalize(vec3(to_camera.z, 0.0, -to_camera.x) + vec3(0.0001, 0.0, 0.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(cross(right, vec3(0.0, 1.0, 0.0)), 0.0), MODEL_MATRIX[3]);
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = mod(TIME, 600.0) + NODE_POSITION_WORLD.x;
	float n = noise(vec2(p.x * 3.2, p.y * 2.4 - t * 1.9)) * 0.6 + noise(vec2(p.x * 7.0 + 4.0, p.y * 5.0 - t * 3.3)) * 0.4;
	float tongues = 0.45 + 0.55 * noise(vec2(p.x * 3.0 + 9.0, t * 0.8));  // each part of the fire has its own height
	float edge = 1.0 - p.x * p.x * 1.25;
	float body = edge * tongues * 1.35 - p.y * 1.25 + (n - 0.55) * (0.5 + p.y * 1.5);
	float heat = smoothstep(0.0, 0.75, body) * smoothstep(0.0, 0.07, p.y);
	ALBEDO = mix(vec3(0.75, 0.10, 0.01), mix(vec3(1.5, 0.48, 0.06), vec3(2.2, 1.35, 0.45), smoothstep(0.45, 1.0, heat)), smoothstep(0.05, 0.5, heat));
	ALPHA = heat * smoothstep(1.0, 0.75, abs(p.x));
}
