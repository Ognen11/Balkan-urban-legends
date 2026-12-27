shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// One lick of flame, a particle. It is born bright, tears apart as it rises and dies dark red.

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
	float n = noise(vec2(p.x * 2.6 + kind * 7.0, p.y * 2.2 - life * 2.5 + kind)) * 0.65 + noise(vec2(p.x * 6.0 + kind, p.y * 5.0 - life * 5.0)) * 0.35;
	float width = 0.8 * (1.0 - p.y) * smoothstep(0.0, 0.18, p.y);
	float heat = smoothstep(0.0, 0.6, (1.0 - abs(p.x + (n - 0.5) * 0.7 * p.y) / max(width, 0.01)) * (0.4 + n) - life * 0.55);
	ALBEDO = mix(vec3(0.8, 0.09, 0.01), mix(vec3(1.0, 0.27, 0.03), vec3(1.3, 0.55, 0.1), smoothstep(0.5, 1.0, heat)), smoothstep(0.05, 0.5, heat)) * 0.5;
	ALPHA = heat * 0.4 * smoothstep(0.0, 0.12, life) * smoothstep(1.0, 0.5, life);
}
