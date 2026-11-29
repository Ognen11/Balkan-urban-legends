shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float darkness = 0.65;

void fragment() {
	vec3 scene = textureLod(screen_texture, SCREEN_UV, 3.0).rgb;
	float edge = smoothstep(0.15, 0.75, distance(UV, vec2(0.5)));
	float shade = clamp(darkness + (1.0 - UV.x) * 0.25 + edge * 0.18, 0.0, 0.99);
	COLOR = vec4(mix(scene, vec3(0.018, 0.016, 0.014), shade), 1.0);
}
