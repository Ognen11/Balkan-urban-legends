shader_type canvas_item;
render_mode unshaded;
// What the scream does to the eyes of someone who stands in it: the picture is blown outward from his mouth
// and goes soft, a second picture slides over the first, rings run through it and the edges darken.
// The middle, where he is, stays clearest, so that the player can still run.

uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear;
uniform float power : hint_range(0.0, 1.0) = 0.0;
uniform vec2 mouth = vec2(0.5, 0.5);
uniform float clock = 0.0;
// The shake, in heights of the picture, and how far the picture is drawn in so that its edges stay hidden.
uniform vec2 thrown = vec2(0.0);
uniform float margin = 0.0;

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 seen = (SCREEN_UV - 0.5) * (1.0 - 2.0 * margin) + 0.5 + vec2(thrown.x / aspect, thrown.y);
	vec2 from_mouth = seen - mouth;
	vec2 square = vec2(from_mouth.x * aspect, from_mouth.y);
	float r = length(square);
	vec2 outward = square / max(r, 0.0001);
	float clear = smoothstep(0.03, 0.42, r);
	// Rings through the picture, and a slow twist.
	float wave = sin(r * 30.0 - clock * 21.0) * exp(-r * 1.1);
	vec2 bend = outward * wave * 0.0065 + vec2(-outward.y, outward.x) * sin(r * 9.0 - clock * 6.0) * 0.0035;
	vec2 uv = seen + vec2(bend.x / aspect, bend.y) * power * clear;
	vec2 pull = from_mouth * power * clear * 0.062;
	vec2 soft = vec2(1.0 / aspect, 1.0) * power * mix(0.0008, 0.0030, clear);
	vec3 sum = vec3(0.0);
	vec3 total = vec3(0.0);
	for (int i = 0; i < 9; i++) {
		float t = float(i) / 8.0;
		// Red lags behind, blue runs ahead.
		vec3 share = vec3(1.25 - t * 0.9, 1.0 - t * 0.45, 0.75 + t * 0.10);
		float side = (i % 2 == 0) ? 1.0 : -1.0;
		vec2 across = vec2(side, (i % 4 < 2) ? 1.0 : -1.0) * soft;
		sum += texture(view, uv - pull * t + across).rgb * share;
		total += share;
	}
	vec3 colour = sum / total;
	vec2 slip = vec2(sin(clock * 3.1), 0.6 * cos(clock * 2.3)) * 0.013 * power * clear;
	colour = mix(colour, texture(view, uv + slip).rgb, 0.30 * smoothstep(0.0, 0.3, power));
	colour *= 1.0 - power * 0.38 * smoothstep(0.35, 1.05, length((SCREEN_UV - 0.5) * vec2(1.25, 1.35)));
	COLOR = vec4(colour, 1.0);
}
