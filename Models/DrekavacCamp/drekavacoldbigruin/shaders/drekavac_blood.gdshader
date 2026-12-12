// Preserved Drekavac blood: deep crimson, slightly translucent at thin edges,
// glossy surface, never emissive. Backlight bleeds through only at grazing angles.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 deep_color : source_color = vec4(0.16, 0.008, 0.012, 1.0);
uniform vec4 edge_color : source_color = vec4(0.42, 0.03, 0.035, 1.0);
uniform float translucency = 0.12;
uniform float roughness = 0.12;

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = pow(1.0 - facing, 2.2);
	ALBEDO = mix(deep_color.rgb, edge_color.rgb, edge * 0.7);
	ALPHA = clamp(1.0 - translucency * edge, 0.0, 1.0);
	ROUGHNESS = roughness;
	SPECULAR = 0.6;
	SSS_STRENGTH = 0.35;
	BACKLIGHT = edge_color.rgb * 0.08;
}
