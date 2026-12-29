shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The whirlpool in front of the Drekavac's open mouth: the air is wound up around it, and in the middle it
// is dark. Always turned to the camera.

uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float spin = 0.0;
uniform vec3 crest : source_color = vec3(0.16, 0.17, 0.19);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float inside = 1.0 - smoothstep(0.0, 1.0, r);
	float wound = strength * inside * inside * 2.1 * (1.0 + 0.12 * sin(spin * 1.7));
	float s = sin(wound);
	float c = cos(wound);
	vec2 q = mat2(vec2(c, s), vec2(-s, c)) * p * (1.0 + 0.25 * strength * inside);
	// From the card back to the screen: how much of the screen one unit of it covers.
	vec2 span = vec2(1.0 / max(length(vec2(dFdx(p.x), dFdy(p.x))), 0.00001), 1.0 / max(length(vec2(dFdx(p.y), dFdy(p.y))), 0.00001)) / VIEWPORT_SIZE;
	vec2 bend = (q - p) * span;
	vec3 colour = vec3(texture(view, SCREEN_UV + bend * 1.03).r, texture(view, SCREEN_UV + bend).g, texture(view, SCREEN_UV + bend * 0.97).b);
	float turn = atan(p.y, p.x);
	float arms = sin(turn * 3.0 + log(r + 0.07) * 6.5 + spin);
	float rim = smoothstep(0.10, 0.45, r) * inside;
	colour *= 1.0 + strength * rim * arms * 0.75;
	colour += crest * strength * rim * pow(max(arms, 0.0), 2.0) * 0.55;
	colour *= 1.0 - 0.6 * strength * (1.0 - smoothstep(0.02, 0.24, r));
	ALBEDO = colour;
	ALPHA = (1.0 - smoothstep(0.70, 1.0, r)) * smoothstep(0.0, 0.2, strength) * smoothstep(0.3, 1.0, -VERTEX.z);
}
