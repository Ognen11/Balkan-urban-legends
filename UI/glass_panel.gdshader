// Frosted-glass card: blurs what is behind it, tints it, and adds a thin lit rim.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 rect_size = vec2(320.0, 90.0);
uniform float corner_radius = 14.0;
uniform float blur_lod = 3.6;
uniform float blur_spread = 5.0;
uniform vec4 tint : source_color = vec4(0.06, 0.065, 0.075, 0.34);
uniform vec4 rim : source_color = vec4(1.0, 1.0, 1.0, 0.20);
uniform float rim_width = 1.0;
uniform float gloss = 0.10;
uniform float grain = 0.025;

float rounded_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 px = UV * rect_size;
	float dist = rounded_box(px - rect_size * 0.5, rect_size * 0.5, corner_radius);
	float inside = 1.0 - smoothstep(-0.75, 0.75, dist);

	// Thirteen taps on a blurred mip give a soft frost without a separate blur pass.
	vec2 step_uv = SCREEN_PIXEL_SIZE * blur_spread;
	vec3 frosted = textureLod(screen_tex, SCREEN_UV, blur_lod).rgb * 0.2;
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 0.5235988;
		float ring = i % 2 == 0 ? 1.0 : 2.2;
		frosted += textureLod(screen_tex, SCREEN_UV + vec2(cos(a), sin(a)) * step_uv * ring, blur_lod).rgb * (0.8 / 12.0);
	}
	// Lift the frost slightly so dark scenes still read as glass, then tint.
	frosted = mix(frosted, vec3(dot(frosted, vec3(0.299, 0.587, 0.114))), 0.35) * 1.08 + 0.02;
	vec3 colour = mix(frosted, tint.rgb, tint.a);

	// Light falls from the top: a gentle sheen over the upper half and a brighter top rim.
	colour += gloss * smoothstep(0.65, 0.0, UV.y) * (1.0 - UV.y);
	float edge = 1.0 - smoothstep(rim_width - 0.5, rim_width + 0.75, -dist);
	float rim_light = mix(1.0, 0.35, UV.y);
	colour = mix(colour, rim.rgb, edge * rim.a * rim_light);
	colour += (hash(px + fract(TIME) * 0.0) - 0.5) * grain;

	COLOR = vec4(colour, inside);
}
