shader_type canvas_item;
render_mode unshaded;

uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
// Losing one's mind: swaying, doubled and grey, but things must stay recognizable all the way to 1.
uniform float drunk : hint_range(0.0, 1.0) = 0.0;
// Badly hurt: blood and shade at the edges only. The middle of the picture stays clear.
uniform float hurt : hint_range(0.0, 1.0) = 0.0;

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

float hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float blotches(vec2 at) {
	float sum = 0.0;
	float weight = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		vec2 cell = floor(at);
		vec2 f = smoothstep(0.0, 1.0, at - cell);
		sum += weight * mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
		at = at * 2.1 + 7.3;
		weight *= 0.5;
	}
	return sum;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 radius = SCREEN_PIXEL_SIZE / max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y) * max(intensity * mix(0.013, 0.008, drunk), drunk * 0.0015);
	float from_middle = length(uv - 0.5) * 1.414;
	if (edges_only) {
		vec2 edge_distance = abs(uv - 0.5) * 2.0;
		float edge = smoothstep(0.34, 1.10, length(edge_distance));
		radius *= edge * 2.2;
	}
	if (drunk > 0.0) {
		// Zoomed in a little, so the sway never shows past the edge of the picture.
		uv = 0.5 + (uv - 0.5) * (1.0 - 0.03 * drunk);
		uv += vec2(sin(TIME * 0.9 + uv.y * 3.0), sin(TIME * 0.7 + uv.x * 2.5)) * 0.004 * drunk;
	}
	vec3 color = soft(uv, radius);
	if (drunk > 0.0) {
		vec2 apart = vec2(0.007 + 0.004 * sin(TIME * 0.6), 0.002 * sin(TIME * 0.8)) * drunk;
		color = mix(color, soft(uv + apart, radius), 0.28 * smoothstep(0.0, 0.3, drunk));
		color = mix(color, vec3(dot(color, vec3(0.299, 0.587, 0.114))), 0.55 * drunk);
		// The edges close in and open again, like eyes that will not stay open.
		float heavy = 0.5 + 0.5 * sin(TIME * 0.8);
		float shade = smoothstep(0.75 - 0.12 * heavy, 0.1, from_middle);
		color *= mix(1.0, mix(0.82, 1.0, shade), drunk);
	}
	if (hurt > 0.0) {
		float pulse = 0.94 + 0.06 * sin(TIME * 2.2);
		float edge = smoothstep(0.80 - 0.25 * hurt * pulse, 1.05, from_middle);
		float blood = smoothstep(0.42, 0.60, blotches(uv * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0) * 9.0));
		color *= 1.0 - 0.55 * edge * hurt;
		color = mix(color, vec3(0.16, 0.006, 0.004), 0.75 * edge * blood * smoothstep(0.0, 0.5, hurt));
	}
	COLOR = vec4(color, 1.0);
}
