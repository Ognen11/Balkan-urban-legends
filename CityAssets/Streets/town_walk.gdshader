shader_type spatial;
render_mode cull_back;
// Sidewalk of the town. Every block was paved in another decade: the position picks the paving.
uniform sampler2D concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable; // 32 by 32 blotches
uniform sampler2D grit : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool kerb = false;
// 0 patched asphalt, 1 hexagons, 2 small slabs, 3 bricks, 4 poured concrete; rows A to D, columns 1 to 4.
const int PAVING[16] = {3, 1, 4, 0, 2, 4, 0, 1, 0, 2, 3, 4, 1, 3, 2, 0};
varying vec3 ground;
varying vec3 up;
varying float runs_along_x;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(mat3(MODEL_MATRIX) * NORMAL);
	runs_along_x = step(0.5, abs(normalize(MODEL_MATRIX[2].xyz).x));
}

float field(vec2 p) { return texture(noise, p / 32.0).r; }
float chance(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

// xy: which tile, z: metres to its edge.
vec3 rows(vec2 p, vec2 size) {
	float row = floor(p.y / size.y);
	p.x += mod(row, 2.0) * size.x * 0.5;
	vec2 at = fract(p / size);
	vec2 edge = min(at, 1.0 - at) * size;
	return vec3(floor(p.x / size.x), row, min(edge.x, edge.y));
}

vec3 hexagons(vec2 p, float width) {
	vec2 s = vec2(1.0, 1.7320508);
	p /= width;
	vec4 centre = floor(vec4(p, p - vec2(0.5, 0.8660254)) / s.xyxy) + 0.5;
	vec4 off = vec4(p - centre.xy * s, p - (centre.zw + 0.5) * s);
	vec4 best = dot(off.xy, off.xy) < dot(off.zw, off.zw) ? vec4(off.xy, centre.xy) : vec4(off.zw, centre.zw + 0.5);
	vec2 q = abs(best.xy);
	return vec3(best.zw * 2.0, (0.5 - max(q.x, dot(q, s * 0.5))) * width);
}

// Thin wandering line where two readings of the noise cross.
float crack(vec2 p, float width) {
	float line = abs(field(p * 1.1 + 3.0) - 0.5 + (field(p * 6.0) - 0.5) * 0.12);
	return 1.0 - smoothstep(width * 0.4, width, line);
}

void fragment() {
	vec2 p = ground.xz;
	int column = p.x < -62.0 ? 0 : p.x < 0.0 ? 1 : p.x < 43.4 ? 2 : 3;
	int row = p.y < -64.5 ? 0 : p.y < 0.0 ? 1 : p.y < 34.0 ? 2 : 3;
	int kind = PAVING[row * 4 + column];
	if (p.x < -96.0 || p.x > 86.0 || p.y < -96.0 || p.y > 65.0) kind = 0;
	float seen = 1.0 - smoothstep(0.008, 0.05, max(length(dFdx(p)), length(dFdy(p))));
	float cloud = field(p * 0.45);
	float fine = field(p * 5.0);
	vec3 earth = vec3(0.075, 0.062, 0.048) * mix(0.6, 1.4, fine);
	vec3 plant = texture(moss, p * 0.9).rgb ;
	plant = mix(vec3(dot(plant, vec3(0.33))), plant, 0.55) * vec3(0.42, 0.47, 0.4);
	vec3 cast = texture(concrete, p * 0.35).rgb;
	float grain = dot(cast, vec3(0.33));
	vec3 colour;
	float bump = 0.0;
	float rough = 0.92;
	float flat_top = step(0.6, up.y);

	if (kerb) {
		// Stones a metre long, set end to end, chipped and black with tyre dirt low down.
		float along = abs(up.x) > 0.5 ? p.y : abs(up.z) > 0.5 ? p.x : mix(p.y, p.x, runs_along_x);
		float at = fract(along);
		float own = chance(vec2(floor(along), 7.0));
		float joint = smoothstep(0.006, 0.02, min(at, 1.0 - at));
		colour = vec3(0.215, 0.21, 0.20) * mix(0.7, 1.25, own) * mix(0.7, 1.35, texture(asphalt, p * 0.9 + ground.y).g * 1.6);
		colour *= mix(0.45, 1.0, joint * smoothstep(0.02, 0.2, ground.y + (cloud - 0.5) * 0.16));
		bump = joint * flat_top;
	} else if (kind == 0) {
		vec3 tar = texture(asphalt, p * 0.55).rgb;
		float lum = dot(tar, vec3(0.33));
		float speck = dot(texture(grit, p * 1.7).rgb, vec3(0.33));
		colour = vec3(0.12, 0.118, 0.114) * mix(0.55, 1.5, lum * 1.8) * mix(0.45, 1.75, speck * 1.6);
		// Trenches dug for pipes and filled with newer, darker asphalt.
		vec2 cell = floor(p / vec2(4.7, 5.3));
		vec2 local = p - cell * vec2(4.7, 5.3) - vec2(0.6) - 1.4 * vec2(chance(cell), chance(cell + 9.0));
		vec2 size = vec2(0.7) + 1.6 * vec2(chance(cell + 3.0), chance(cell + 5.0));
		vec2 inside = min(local, size - local) + (fine - 0.5) * 0.06;
		float rim = min(inside.x, inside.y);
		float patch_on = step(0.45, chance(cell + 1.0));
		colour = mix(colour, colour * 0.5, smoothstep(0.0, 0.02, rim) * patch_on);
		colour *= 1.0 - 0.6 * patch_on * (1.0 - smoothstep(0.0, 0.035, abs(rim)));
		float split = crack(p * 1.5, 0.011);
		colour = mix(colour, mix(earth, plant, step(0.62, cloud)) * 0.6, split * 0.8);
		bump = speck * 0.7 - split * 0.6;
	} else {
		vec3 tile;
		vec3 tone;
		float joint_width = 0.006;
		if (kind == 1) {
			tile = hexagons(p, 0.4);
			tone = vec3(0.235, 0.228, 0.21);
		} else if (kind == 2) {
			tile = rows(p, vec2(0.4));
			tone = vec3(0.225, 0.222, 0.215);
		} else if (kind == 3) {
			tile = rows(p, vec2(0.24, 0.12));
			tone = vec3(0.2, 0.105, 0.08);
			joint_width = 0.004;
		} else {
			tile = rows(p, vec2(1.25));
			tone = vec3(0.24, 0.236, 0.226);
			joint_width = 0.008;
		}
		float own = chance(tile.xy);
		if (kind == 2 && chance(tile.xy + 31.0) > 0.82) tone = vec3(0.2, 0.125, 0.1); // a few red ones
		colour = tone * mix(kind == 4 ? 0.85 : 0.68, kind == 4 ? 1.12 : 1.25, own) * mix(0.6, 1.4, grain);
		float face = smoothstep(joint_width, joint_width + 0.012, tile.z);
		// Weeds follow the joints where nobody walks; elsewhere they hold dirt.
		float weeds = smoothstep(0.6, 0.78, cloud + (fine - 0.5) * 0.3);
		vec3 gap = mix(earth, plant, weeds);
		float spread = joint_width + weeds * (kind == 3 ? 0.012 : 0.026) * fine;
		face = min(face, smoothstep(spread, spread + 0.01, tile.z));
		colour = mix(gap, colour, mix(0.86, face, seen));
		bump = face * 0.55 + (own - 0.5) * 0.25;
		if (kind == 4) {
			float split = crack(p, 0.009) * step(0.4, own);
			colour = mix(colour, earth * 0.8, split);
			bump -= split * 0.4;
		} else if (chance(tile.xy + 17.0) > (kind == 3 ? 0.985 : 0.97)) {
			// Broken out, and nobody came to mend it.
			colour = mix(earth, plant, weeds * 0.7);
			bump = fine * 0.2;
		}
	}
	// Soot, spilled oil and the paths of many feet.
	colour *= mix(0.62, 1.15, field(p * 0.8 + 40.0)) * mix(0.8, 1.1, fine);
	colour *= 1.0 - 0.3 * smoothstep(0.55, 0.85, field(p * 2.3 + 71.0) * 0.75 + field(p * 9.0) * 0.25);
	float wet = smoothstep(0.7, 0.8, field(p * 0.7 + 23.0) + (fine - 0.5) * 0.12) * flat_top;
	ALBEDO = colour * 1.3 * mix(1.0, 0.5, wet);
	ROUGHNESS = mix(rough, 0.3, wet);
	SPECULAR = 0.35;
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 r1 = cross(py, NORMAL);
	vec3 r2 = cross(NORMAL, px);
	float det = dot(px, r1);
	float depth = 0.012 * (1.0 - wet) * (1.0 - smoothstep(3.0, 11.0, -VERTEX.z));
	NORMAL = normalize(abs(det) * NORMAL - depth * sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2));
}
