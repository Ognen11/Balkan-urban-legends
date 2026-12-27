shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// Warm light that is there even without a lamp, stronger along the edges.

uniform float level = 0.0;

void fragment() {
	float edge = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.0);
	ALBEDO = level * vec3(0.05, 0.038, 0.023) * (0.3 + edge);
}
