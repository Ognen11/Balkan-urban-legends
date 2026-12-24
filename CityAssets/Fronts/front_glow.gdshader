shader_type spatial;
render_mode unshaded, blend_add, fog_disabled, depth_draw_never;
// Light of a lit room, laid over its pane. Added on top so it thins out into the fog instead of cutting a hole in it.
uniform float glow = 0.8;
varying float far;
void vertex() { far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz); }
void fragment() {
	float folds = 0.75 + 0.25 * sin(UV.x * 46.0 + sin(UV.y * 5.0 + COLOR.r * 20.0) * 1.2);
	float bars = step(0.03, abs(UV.x - 0.5)) * step(0.02, abs(UV.y - 0.32));
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * folds * (0.5 + 0.5 * UV.y) * mix(0.25, 1.0, bars) * COLOR.a * glow * exp(-far / 45.0);
}
