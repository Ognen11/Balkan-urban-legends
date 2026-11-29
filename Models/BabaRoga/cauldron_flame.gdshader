shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float phase = 0.0;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	MODELVIEW_MATRIX = mat4(
		vec4(size.x, 0.0, 0.0, 0.0),
		vec4(0.0, size.y, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		vec4(center, 1.0)
	);
}

void fragment() {
	float y = 1.0 - UV.y;
	float time = TIME * 11.0 + phase;
	float bend = (sin(time * 0.73 + y * 6.0) * 0.07 + sin(time * 1.4 + y * 11.0) * 0.04) * y;
	float brightness = 0.72 + 0.28 * sin(time + y * 10.0);
	float width = (0.41 * pow(max(0.0, 1.0 - y), 1.5) + 0.012) * (0.85 + 0.15 * sin(time * 0.6));
	float body = 1.0 - smoothstep(width * 0.31, width, abs(UV.x - 0.5 - bend));
	float base = smoothstep(0.02, 0.18, y);
	float tip = 1.0 - smoothstep(0.52, 0.86 + 0.06 * sin(time), y);
	ALBEDO = mix(vec3(1.0, 0.31, 0.025), vec3(1.0, 0.82, 0.23), (1.0 - y) * body);
	ALPHA = body * base * tip * brightness * 0.81;
}
