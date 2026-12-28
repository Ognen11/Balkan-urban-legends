shader_type canvas_item;
render_mode unshaded;

uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
// Blackout drunk: swaying, double vision, washed out and dim, but never black.
uniform float drunk : hint_range(0.0, 1.0) = 0.0;

uniform bool edges_only = false;

vec3 soft(vec2 uv, vec2 radius) {
	vec2 x = vec2(radius.x, 0.0);
	vec2 y = vec2(0.0, radius.y);
	vec3 blurred = texture(view, uv).rgb * 4.0;
	blurred += (texture(view, uv + x).rgb + texture(view, uv - x).rgb
		+ texture(view, uv + y).rgb + texture(view, uv - y).rgb) * 2.0;
	blurred += texture(view, uv + x + y).rgb + texture(view, uv + x - y).rgb
		+ texture(view, uv - x + y).rgb + texture(view, uv - x - y).rgb;
	return blurred / 16.0;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 radius = SCREEN_PIXEL_SIZE / max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y) * max(intensity * mix(0.013, 0.008, drunk), drunk * 0.004);
	float from_middle = length(uv - 0.5) * 1.414;
	if (edges_only) {
		vec2 edge_distance = abs(uv - 0.5) * 2.0;
		float edge = smoothstep(0.34, 1.10, length(edge_distance));
		radius *= edge * 2.2;
	}
	if (drunk > 0.0) {
		// Zoomed in a little, so the sway never shows past the edge of the picture.
		uv = 0.5 + (uv - 0.5) * (1.0 - 0.03 * drunk);
		uv += vec2(sin(TIME * 0.9 + uv.y * 3.0), sin(TIME * 0.7 + uv.x * 2.5)) * 0.007 * drunk;
	}
	vec3 color = soft(uv, radius);
	if (drunk > 0.0) {
		vec2 apart = vec2(0.011 + 0.007 * sin(TIME * 0.6), 0.003 * sin(TIME * 0.8)) * drunk;
		color = mix(color, soft(uv + apart, radius), 0.42 * smoothstep(0.0, 0.3, drunk));
		color = mix(color, vec3(dot(color, vec3(0.299, 0.587, 0.114))), 0.55 * drunk);
		// The edges close in and open again, like eyes that will not stay open.
		float heavy = 0.5 + 0.5 * sin(TIME * 0.8);
		float shade = smoothstep(0.75 - 0.12 * heavy, 0.1, from_middle);
		color *= mix(1.0, mix(0.38, 0.85, shade), drunk);
	}
	COLOR = vec4(color, 1.0);
}
