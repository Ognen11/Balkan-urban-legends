shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
// Wet blood laid over whatever a mesh already wears.
// On the player it soaks out from each wound, using the colours painted on him in Blender
// (red: how close the wound is, green: which one). With `splashed` it is spatter anywhere.

uniform bool splashed = false;
uniform float amount = 0.0;
uniform float reveal[8];

varying vec3 place;
varying vec4 wound;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	// Skinned vertices would swim through the pattern, so bounds of the noise come from the UV as well.
	place = vec3(UV * 9.0, UV.x * 4.0 - UV.y * 3.0);
	wound = COLOR;
}

void fragment() {
	float cover;
	if (splashed) {
		// Specks first, then blotches where most of it landed: she holds him in front of her.
		float specks = noise(place * 26.0) * 0.6 + noise(place * 61.0) * 0.4;
		float blotches = noise(place * 7.0) * 0.6 + noise(place * 23.0) * 0.4;
		cover = max(smoothstep(0.86 - amount * 0.22, 0.90 - amount * 0.22, specks),
				smoothstep(0.88 - amount * 0.36, 0.95 - amount * 0.36, blotches)) * step(0.01, amount);
	} else {
		float soaked = reveal[clamp(int(wound.g * 8.0), 0, 7)];
		float ragged = noise(place * 5.0) * 0.26 + noise(place * 19.0) * 0.16 + noise(place * 70.0) * 0.08;
		cover = smoothstep(0.24, 0.31, wound.r * (0.35 + 1.05 * soaked) - ragged + 0.14) * step(0.001, soaked);
		// Spatter over the rest of him, more with every limb.
		float all = (reveal[0] + reveal[1] + reveal[2] + reveal[3] + reveal[4]) * 0.2;
		float specks = noise(place * 22.0) * 0.6 + noise(place * 53.0) * 0.4;
		cover = max(cover, smoothstep(0.0, 0.03, specks - 0.99 + all * 0.16 + noise(place * 3.0) * 0.22) * step(0.01, all));
	}
	ALBEDO = mix(vec3(0.27, 0.004, 0.005), vec3(0.09, 0.001, 0.002), noise(place * 11.0));
	ROUGHNESS = splashed ? 0.42 : 0.28;
	SPECULAR = 0.5;
	ALPHA = cover * 0.97;
}
