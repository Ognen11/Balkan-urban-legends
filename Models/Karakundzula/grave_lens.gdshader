shader_type canvas_item;

// Earth landing on the eyes: clods cover more and more of the picture until nothing is left.

uniform float cover : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D earth : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D earth_height : filter_linear_mipmap, repeat_enable;

void fragment() {
	vec2 at = vec2(UV.x * 1.78, UV.y);
	float lumps = textureLod(earth_height, at * 0.55 + 0.2, 2.0).r * 0.6 + textureLod(earth_height, at * 1.9, 0.0).r * 0.4;
	// it closes in from the edges, the middle last
	float near = lumps * 0.55 + (1.0 - smoothstep(0.1, 0.95, length(UV - 0.5) * 1.35)) * 0.6;
	float gone = smoothstep(-0.05, 0.03, cover * 1.35 - 0.14 - near);
	COLOR = vec4(texture(earth, at * 0.9).rgb * mix(0.10, 0.0, smoothstep(0.7, 1.0, cover)), gone);
}
