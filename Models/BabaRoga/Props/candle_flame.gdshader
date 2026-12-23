shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// Candle flame for CandleFlame.glb: hot core, blue foot, soft outline, a slow sway.
// The mesh is a teardrop whose UV.y runs from 0 at the wick to 1 at the tip.

uniform vec3 core_color : source_color = vec3(1.0, 0.84, 0.5);
uniform vec3 body_color : source_color = vec3(1.0, 0.45, 0.08);
uniform vec3 foot_color : source_color = vec3(0.08, 0.2, 0.9);
uniform float energy = 2.3;
uniform float sway = 0.0035;

void vertex() {
	// every candle burns in its own rhythm
	float t = TIME + dot(MODEL_MATRIX[3].xyz, vec3(3.1, 1.7, 2.3));
	float lift = UV.y * UV.y;
	VERTEX.x += lift * sway * (sin(t * 5.3) + 0.6 * sin(t * 11.7 + 1.0));
	VERTEX.z += lift * sway * (sin(t * 4.1 + 2.0) + 0.5 * sin(t * 9.3));
	VERTEX.y += lift * 0.004 * sin(t * 7.9 + 0.5);
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float h = UV.y;
	float core = smoothstep(0.35, 0.95, facing) * smoothstep(0.10, 0.34, h) * (1.0 - smoothstep(0.55, 0.95, h));
	vec3 tint = mix(body_color, core_color, core);
	tint = mix(foot_color * 0.35, tint, smoothstep(0.04, 0.30, h));
	float outline = smoothstep(0.02, 0.60, facing);
	ALBEDO = tint * energy;
	ALPHA = outline * mix(0.45, 1.0, smoothstep(0.05, 0.35, h)) * (1.0 - 0.45 * smoothstep(0.75, 1.0, h));
}
