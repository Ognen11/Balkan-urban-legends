shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 frame_bounds = vec4(0.14, 0.15, 0.86, 0.85);

float noise(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float row = floor(uv.y * 360.0);
	float tick = floor(TIME * 18.0);
	float flutter = (noise(vec2(row, tick)) - 0.5) * 0.0015;
	float tracking = smoothstep(0.975, 1.0, uv.y);
	vec2 sample_uv = uv + vec2(flutter + tracking * 0.011, 0.0);
	vec2 bleed = vec2(0.0025, 0.0);
	vec3 tape = texture(screen, sample_uv).rgb;
	tape.r = mix(tape.r, texture(screen, sample_uv + bleed).r, 0.55);
	tape.b = mix(tape.b, texture(screen, sample_uv - bleed).b, 0.55);
	float gray = dot(tape, vec3(0.2126, 0.7152, 0.0722));
	tape = mix(vec3(gray), tape, 0.68) * vec3(1.00, 1.05, 1.12);
	tape += (noise(vec2(floor(FRAGCOORD.x * 0.75), row + tick * 257.0)) - 0.5) * (0.033 + tracking * 0.05);
	tape *= 0.97 + 0.03 * sin(uv.y * 1131.0);
	vec2 inside = min(uv - frame_bounds.xy, frame_bounds.zw - uv);
	vec2 edge = abs(inside);
	float bracket = max((1.0 - smoothstep(0.0006, 0.0020, edge.x)) * step(0.0, inside.y) * step(inside.y, 0.035),
		(1.0 - smoothstep(0.0010, 0.0030, edge.y)) * step(0.0, inside.x) * step(inside.x, 0.021));
	tape *= mix(0.72, 1.0, step(0.0, min(inside.x, inside.y)));
	COLOR = vec4(mix(max(tape, vec3(0.0)), vec3(0.88, 0.95, 0.91), bracket * 0.85), 1.0);
}
