shader_type spatial;
render_mode cull_back;
// Sidewalk of the town in photo-scanned paving. Every block was paved in another decade: the position picks the paving.
uniform sampler2DArray color_height : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_rough_shade : filter_linear_mipmap_anisotropic, repeat_enable; // normal xy, roughness, ambient occlusion
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable; // 32 by 32 blotches
uniform bool kerb = false;
// Layers: 0 grey behaton, 1 red behaton, 2 small squares, 3 big slabs, 4 asphalt, 5 broken concrete, 6 kerb concrete.
const float METRES[7] = {2.5, 2.0, 1.8, 1.8, 2.2, 2.0, 2.0};
const float GAIN[7] = {1.35, 2.1, 1.1, 1.05, 1.25, 1.15, 0.8};
// Rows A to D, columns 1 to 4.
const int PAVING[16] = {1, 0, 3, 4, 2, 3, 4, 0, 4, 2, 1, 3, 0, 1, 2, 4};
varying vec3 ground;
varying vec3 up;
varying vec3 edges; // metres to the kerb, metres to the far edge, how close to the kerb stone's worn corner
varying flat vec2 stone;

float field(vec2 p) { return texture(noise, p / 32.0).r; }
float field0(vec2 p) { return textureLod(noise, p / 32.0, 0.0).r; }
float chance(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edges = COLOR.rgb;
	if (kerb) {
		// Every stone has settled its own way, and wheels have knocked pieces off its corner.
		vec2 middle = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 1.0)).xz;
		stone = floor(middle * 8.0 + 0.5);
		vec2 off = at.xz - middle;
		vec3 own = vec3(chance(stone), chance(stone + 3.0), chance(stone + 7.0)) - 0.5;
		at.y += own.x * 0.014 + dot(off, vec2(1.0)) * own.y * 0.016;
		at.xz += vec2(-off.y, off.x) * own.z * 0.014;
		float chip = smoothstep(0.56, 0.74, field0(at.xz * 9.0) * 0.7 + field0(at.xz * 31.0) * 0.3);
		at -= normalize(mat3(MODEL_MATRIX) * NORMAL) * COLOR.b * (chip * 0.028 + 0.004 * field0(at.xz * 40.0));
	} else if (NORMAL.y > 0.5) {
		at.y += (field0(at.xz * 1.7) - 0.75) * 0.034;
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	ground = at;
	up = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 p = ground.xz;
	float fine = field(p * 5.0);
	float cloud = field(p * 0.45);
	bool top = up.y > 0.5;
	// The face's own flat axes, so the texture never smears down a side.
	vec3 side = abs(up.x) > abs(up.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 across = top ? vec3(1.0, 0.0, 0.0) : side;
	vec3 down = top ? vec3(0.0, 0.0, 1.0) : vec3(0.0, -1.0, 0.0);
	int layer = 6;
	float seam = 0.0;
	if (!kerb) {
		int column = p.x < -62.0 ? 0 : p.x < 0.0 ? 1 : p.x < 43.4 ? 2 : 3;
		int row = p.y < -64.5 ? 0 : p.y < 0.0 ? 1 : p.y < 34.0 ? 2 : 3;
		layer = PAVING[row * 4 + column];
		if (p.x < -96.0 || p.x > 86.0 || p.y < -96.0 || p.y > 65.0) layer = 4;
		// Trenches dug for pipes and filled with asphalt instead of the old paving.
		vec2 cell = floor(p / vec2(13.0, 11.0));
		vec2 local = p - cell * vec2(13.0, 11.0) - vec2(1.0) - 7.0 * vec2(chance(cell), chance(cell + 9.0));
		vec2 size = vec2(0.9) + 1.7 * vec2(chance(cell + 3.0), chance(cell + 5.0));
		vec2 inside = min(local, size - local) + (fine - 0.5) * 0.07;
		float rim = min(inside.x, inside.y);
		bool dug = chance(cell + 1.0) > 0.45;
		if (dug && rim > 0.0) layer = layer == 4 ? 5 : 4;
		if (dug) seam = max(seam, 1.0 - smoothstep(0.0, 0.03, abs(rim)));
	}
	vec3 eye = CAMERA_POSITION_WORLD - ground;
	float far = length(eye);
	vec2 uv = vec2(dot(ground, across), dot(ground, down)) / METRES[layer];
	if (kerb) uv += vec2(chance(stone + 11.0), chance(stone + 13.0)); // each stone cast on its own
	vec2 dx = dFdx(vec2(dot(ground, across), dot(ground, down))) / METRES[layer];
	vec2 dy = dFdy(vec2(dot(ground, across), dot(ground, down))) / METRES[layer];
	if (!kerb && top && far < 7.0) {
		// Looks down into the joints, close by only.
		vec2 slide = -eye.xz / max(eye.y, 0.35) * 0.016 * (1.0 - smoothstep(4.0, 7.0, far)) / METRES[layer] / 6.0;
		float deep = 0.0;
		for (int i = 0; i < 6; i++) {
			if (1.0 - textureGrad(color_height, vec3(uv, float(layer)), dx, dy).a <= deep) break;
			uv += slide;
			deep += 1.0 / 6.0;
		}
	}
	vec4 cast = textureGrad(color_height, vec3(uv, float(layer)), dx, dy);
	vec4 bump = textureGrad(normal_rough_shade, vec3(uv, float(layer)), dx, dy);
	vec3 colour = cast.rgb * GAIN[layer];
	float grey = dot(colour, vec3(0.33));
	colour = mix(vec3(grey), colour, layer == 1 ? 0.85 : 0.6); // the scans are warm; this town is not
	float low = 1.0 - cast.a;

	// Earth and moss creep in from the edges and settle in the joints where nobody walks.
	float edge = min(edges.r, edges.g);
	float shelter = kerb ? 0.0 : (1.0 - smoothstep(0.02, 0.4, edge)) * 0.55;
	float dirt = smoothstep(0.55, 0.95, low * 0.55 + shelter + (cloud - 0.5) * 0.9 + (fine - 0.5) * 0.35 + 0.12);
	vec3 plant = texture(moss, p * 0.9).rgb;
	plant = mix(vec3(dot(plant, vec3(0.33))), plant, 0.6) * vec3(0.3, 0.32, 0.25);
	vec3 earth = vec3(0.06, 0.05, 0.04) * mix(0.6, 1.5, fine);
	colour = mix(colour, mix(earth, plant, smoothstep(0.5, 0.62, field(p * 0.8 + 11.0))), dirt * (top ? 0.85 : 0.3));
	colour *= 1.0 - 0.65 * seam;
	if (kerb) {
		colour *= mix(0.72, 1.12, chance(stone + 5.0));
		// Tyre dirt and splashed mud low on the face, clean broken concrete on the chipped corner.
		colour *= mix(0.3, 1.0, smoothstep(-0.02, 0.2, ground.y + (field(p * 3.0) - 0.5) * 0.2));
		colour *= mix(1.0, 1.3, edges.b * smoothstep(0.5, 0.7, field(p * 9.0)));
		colour *= mix(0.35, 1.0, smoothstep(0.0, 0.025, edges.r));
	}
	// Soot, spilled oil, and old chewing gum.
	colour *= mix(0.62, 1.15, field(p * 0.8 + 40.0)) * mix(0.85, 1.1, fine);
	colour *= 1.0 - 0.25 * smoothstep(0.55, 0.85, field(p * 2.3 + 71.0) * 0.75 + fine * 0.25);
	// Rain stands where the ground has sunk, first in the joints.
	float wet = top && !kerb ? smoothstep(0.62, 0.72, (1.0 - field(p * 1.7)) + (low - 0.4) * 0.12 + (fine - 0.5) * 0.06) : 0.0;
	ALBEDO = colour * mix(1.0, 0.62, wet);
	ROUGHNESS = mix(clamp(bump.b * 1.05, 0.55, 1.0), 0.12, wet);
	AO = bump.a * mix(1.0, 0.7, seam);
	AO_LIGHT_AFFECT = 0.5;
	SPECULAR = 0.4;
	vec3 lean = vec3(bump.rg * 2.0 - 1.0, 0.0) * mix(1.25, 0.1, wet) * (1.0 - dirt * 0.4);
	vec3 face = kerb ? normalize(cross(dFdy(VERTEX), dFdx(VERTEX))) : NORMAL;
	if (kerb) face = normalize(mix(NORMAL, face * sign(dot(face, NORMAL)), 0.6));
	NORMAL = normalize(face + (VIEW_MATRIX * vec4(across * lean.x - down * lean.y, 0.0)).xyz);
}
