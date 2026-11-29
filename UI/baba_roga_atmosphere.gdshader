shader_type canvas_item;
render_mode unshaded;

uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear;
uniform float fear : hint_range(0.0, 1.0) = 0.0;
uniform float heartbeat : hint_range(0.0, 1.0) = 0.0;
uniform float capture : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 centered = SCREEN_UV - 0.5;
	float edge = smoothstep(0.18, 0.69, length(centered));
	vec2 offset = centered * fear * edge * 0.004;
	vec2 uv = SCREEN_UV + centered * fear * heartbeat * edge * 0.006;
	vec3 base = texture(view, uv).rgb;
	if (fear > 0.07) {
		base.r = texture(view, uv + offset).r;
		base.b = texture(view, uv - offset).b;
		float luminance = dot(base, vec3(0.2126, 0.7152, 0.0722));
		base = mix(base, vec3(luminance), fear * 0.4);
	}
	if (capture > 0.04) {
		vec2 blur = centered * capture * edge * 0.016;
		base = mix(base, (texture(view, uv + blur).rgb + texture(view, uv - blur).rgb) * 0.5, capture * edge);
		base *= 1.0 - edge * capture * (0.40 + heartbeat * 0.22);
	}
	float grain = fract(sin(dot(FRAGCOORD.xy + floor(TIME * 17.0), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	base = (base + grain * 0.012) * (1.0 - edge * (0.19 + fear * (0.12 + heartbeat * 0.15)));
	COLOR = vec4(max(base, vec3(0.0)), 1.0);
}
