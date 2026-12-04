shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 turn;
uniform float sprint;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 center = uv - vec2(0.5);
	float edge = smoothstep(0.15, 0.75, length(center));
	vec2 trail = turn * mix(0.35, 1.0, edge) + center * sprint * edge;
	vec3 color = texture(screen, uv).rgb * 0.36;
	color += texture(screen, uv + trail * 0.25).rgb * 0.26;
	color += texture(screen, uv + trail * 0.50).rgb * 0.19;
	color += texture(screen, uv + trail * 0.75).rgb * 0.12;
	color += texture(screen, uv + trail).rgb * 0.07;
	COLOR = vec4(color, 1.0);
}
