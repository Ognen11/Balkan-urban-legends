shader_type canvas_item;
render_mode unshaded;

uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

uniform bool edges_only = false;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 radius = SCREEN_PIXEL_SIZE / max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y) * intensity * 0.013;
	if (edges_only) {
		vec2 edge_distance = abs(uv - 0.5) * 2.0;
		float edge = smoothstep(0.34, 1.10, length(edge_distance));
		radius *= edge * 2.2;
	}
	vec2 x = vec2(radius.x, 0.0);
	vec2 y = vec2(0.0, radius.y);
	vec3 blurred = texture(view, uv).rgb * 4.0;
	blurred += (texture(view, uv + x).rgb + texture(view, uv - x).rgb
		+ texture(view, uv + y).rgb + texture(view, uv - y).rgb) * 2.0;
	blurred += texture(view, uv + x + y).rgb + texture(view, uv + x - y).rgb
		+ texture(view, uv - x + y).rgb + texture(view, uv - x - y).rgb;
	COLOR = vec4(blurred / 16.0, 1.0);
}
