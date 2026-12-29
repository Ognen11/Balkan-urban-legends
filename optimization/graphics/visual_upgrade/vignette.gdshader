// Darkens the screen edges. It only draws black with a varying alpha and never reads the screen
// back, so it costs a single blended pass (no screen copy). The noise hides banding in the dark.
shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float strength : hint_range(0.0, 1.0) = 0.3;
uniform float inner : hint_range(0.0, 1.0) = 0.34;
uniform float outer : hint_range(0.0, 1.5) = 0.92;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.12, 1.0);
	float edge = smoothstep(inner, outer, length(p) * 1.35);
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
	COLOR = vec4(0.0, 0.0, 0.0, clamp(edge * strength + grain / 255.0, 0.0, 1.0));
}
