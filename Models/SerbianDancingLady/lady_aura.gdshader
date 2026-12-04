shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled;

void fragment() {
	float distance_from_feet = length(UV - vec2(0.5));
	float falloff = 1.0 - smoothstep(0.06, 0.49, distance_from_feet);
	ALBEDO = vec3(0.90, 0.94, 1.0);
	ALPHA = 0.19 * falloff * falloff;
}
