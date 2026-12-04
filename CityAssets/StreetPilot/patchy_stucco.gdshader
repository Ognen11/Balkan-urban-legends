shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 stain : source_color = vec3(0.53, 0.52, 0.42);
varying vec3 stone_point;

void vertex() {
	stone_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = stone_point.xy;
	vec3 detail = texture(plaster, p * 0.72).rgb;
	float edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float crumble = sin(p.x * 14.3 + sin(p.y * 11.0)) * sin(p.y * 19.7 - p.x * 4.1);
	float stain_mask = smoothstep(0.02, 0.13, edge + 0.055 * crumble);
	ALPHA = stain_mask * smoothstep(0.035, 0.24, detail.r + 0.08 * crumble);
	ALPHA_SCISSOR_THRESHOLD = 0.48;
	ALBEDO = detail * stain * mix(0.60, 1.12, smoothstep(0.0, 0.42, UV.y) * (1.0 - UV.y * 0.32));
	NORMAL_MAP = texture(plaster_normal, p * 0.72).rgb;
	NORMAL_MAP_DEPTH = 0.95;
	ROUGHNESS = 0.91;
}
