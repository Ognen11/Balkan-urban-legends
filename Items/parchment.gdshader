shader_type canvas_item;

uniform bool ink_portrait = false;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV;
	float blot = grain(p * 5.0 + 2.0) * 0.48 + grain(p * 17.0) * 0.22;
	float tooth = (hash(floor(p * 620.0)) - 0.5) * 0.068;
	if (ink_portrait) {
		vec3 photo = texture(TEXTURE, p).rgb;
		float lightness = dot(photo, vec3(0.2126, 0.7152, 0.0722));
		float hatch = 0.93 + 0.07 * cos((p.x * 1.07 + p.y) * 590.0);
		float detail = pow(smoothstep(0.17, 0.86, lightness), 0.80) * hatch;
		vec3 pigment = mix(vec3(0.23, 0.135, 0.079), vec3(0.88, 0.72, 0.49), detail);
		float border = min(min(p.x, 1.0 - p.x), min(p.y, 1.0 - p.y));
		pigment = mix(vec3(0.28, 0.16, 0.087), pigment, smoothstep(0.005, 0.020, border));
		COLOR = vec4(pigment + tooth * 0.5, 1.0);
	} else {
		vec2 border = min(p, 1.0 - p);
		float wear = 0.007 + grain(vec2(p.x * 57.0, p.y * 45.0)) * 0.016 + grain(p * 175.0) * 0.006;
		float edge = min(border.x, border.y) - wear;
		float scorch = smoothstep(-0.003, 0.072, edge);
		float fold = exp(-abs(p.y - 0.56) * 150.0) * 0.028;
		vec3 paper = vec3(0.83, 0.66, 0.42) + vec3(0.15, 0.16, 0.13) * blot + tooth - fold;
		vec3 crust = vec3(0.28, 0.16, 0.089) + blot * 0.13;
		COLOR = vec4(mix(crust, paper, scorch), smoothstep(-0.002, 0.003, edge));
	}
}
