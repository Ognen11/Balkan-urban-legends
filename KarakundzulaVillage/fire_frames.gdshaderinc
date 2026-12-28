// A simulated fire, 128 frames in a loop, 16 across and 8 down. Made by Source/bake_fire.py and Source/pack_fire.py.
uniform sampler2D frames : filter_linear_mipmap, repeat_disable;

float fire_picture(vec2 uv, float frame) {
	frame = mod(frame, 128.0);
	return texture(frames, (vec2(mod(frame, 16.0), floor(frame / 16.0)) + clamp(uv, 0.0, 1.0)) / vec2(16.0, 8.0)).r;
}

// Heat from 0 to 1. Each frame fades into the next.
float fire_heat(vec2 uv, float frame) {
	return smoothstep(0.1, 1.0, 1.12 * mix(fire_picture(uv, floor(frame)), fire_picture(uv, floor(frame) + 1.0), fract(frame)));
}

vec3 fire_color(float heat) {
	vec3 color = mix(vec3(0.75, 0.07, 0.006), vec3(1.2, 0.27, 0.022), smoothstep(0.02, 0.3, heat));
	color = mix(color, vec3(1.7, 0.66, 0.11), smoothstep(0.28, 0.75, heat));
	return mix(color, vec3(2.2, 1.3, 0.42), smoothstep(0.8, 1.0, heat));
}
