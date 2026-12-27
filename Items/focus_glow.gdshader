shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, fog_disabled;
// Brightens the thing the player looks at by a share of the light on it, so its own colours stay.
// focus_glow_dark.gdshader adds the little that shows in the dark.

uniform float level = 0.0;

void fragment() {
	ALBEDO = 1.0 + level * vec3(0.55, 0.48, 0.38);
}
