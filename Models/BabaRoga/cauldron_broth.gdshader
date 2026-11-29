shader_type spatial;

uniform vec4 broth : source_color = vec4(0.30, 0.19, 0.065, 1.0);
uniform vec4 foam : source_color = vec4(0.67, 0.49, 0.20, 1.0);
uniform vec2 stir_position;
uniform float stir_strength = 0.0;
varying vec2 surface;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), f.x),
		f.y
	);
}

void vertex() {
	surface = VERTEX.xz;
}

void fragment() {
	float time = TIME * 0.45;
	vec2 drift = vec2(-time * 0.46, time * 0.27);
	float cloud = noise(surface * 5.7 + drift);
	float flecks = noise(surface * 61.0 + drift * 2.0);
	float ring = sin(20.0 * length(surface + vec2(0.22, -0.13)) - time * 5.0 + cloud * 3.5);
	float spoon_distance = length(surface - stir_position);
	float ripples = sin(36.0 * spoon_distance - TIME * 13.0) * exp(-spoon_distance * 3.5) * stir_strength;
	float scum = smoothstep(0.70, 0.90, cloud + 0.09 * flecks);
	float edge = smoothstep(0.735, 0.804, length(surface)) * (0.39 + flecks * 0.6);
	ALBEDO = mix(broth.rgb * (0.72 + 0.36 * cloud + 0.06 * ring + 0.24 * ripples), foam.rgb, max(scum * 0.55, edge));
	ROUGHNESS = mix(0.29, 0.71, max(scum, edge));
	SPECULAR = 0.38;
	EMISSION = ALBEDO * 0.16;
}
