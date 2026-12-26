shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;

// Every wall, floor, ceiling and stair inside one building. The town's buildings are made of plain
// sheets that two rooms share, so this works out from the place and the side seen which room it is
// in, and gives each flat its own wall paint. All of it is measured in the building's own space.

uniform sampler2D plaster_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plaster_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D blotches : repeat_enable, filter_linear_mipmap;
uniform sampler2D roller : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D hall_floor : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D hall_floor_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D flat_floor : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D flat_floor_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

uniform mat4 to_building;
uniform vec3 hall_wall : source_color = vec3(0.62, 0.58, 0.48);
uniform vec3 hall_paint : source_color = vec3(0.16, 0.24, 0.19);
uniform float hall_floor_size = 0.8;
// Half width of the way in, on the ground floor and above it, and where the hall across begins.
uniform float passage_ground = 1.6;
uniform float passage_upper = 1.6;
uniform float hall_front = -6.0;
// Where the flight starts and ends, and how deep a step is.
uniform vec3 flight = vec3(-8.1, -10.66, 0.32);
uniform vec4 dividers = vec4(-6.4, 0.0, 99.0, 99.0);
uniform float seed = 0.0;
// 0 = every room like the hall (shops), 1 = flats with parquet.
uniform bool flats = true;
uniform bool narrow_house = false;

const float STOREY = 3.0;
const float DADO = 1.36;

// The gramophone flat and the halls can swap the paint for a scanned surface of their own.
uniform vec3 own_low = vec3(0.0);
uniform vec3 own_high = vec3(0.0);
uniform sampler2D own_wall : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D own_wall_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float own_wall_size = 2.0;
uniform float own_wall_amount = 1.0;
uniform vec3 own_wall_tint : source_color = vec3(1.0);
uniform sampler2D own_floor : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D own_floor_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float own_floor_size = 2.0;
uniform vec3 own_floor_tint : source_color = vec3(1.0);
uniform vec3 ring = vec3(0.0);
uniform vec3 ring_color = vec3(0.30, 0.225, 0.145);
uniform sampler2D hall_scan : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D hall_scan_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float hall_scan_size = 2.0;
uniform float hall_scan_from = 9.0;
uniform float hall_scan_amount = 0.0;
uniform vec3 hall_scan_tint : source_color = vec3(1.0);
varying vec3 at;
varying vec3 side;

void vertex() {
	mat4 local = to_building * MODEL_MATRIX;
	at = (local * vec4(VERTEX, 1.0)).xyz;
	side = mat3(local) * NORMAL;
}

// The game packs normal maps into two channels, so the third is worked out here.
vec3 unpack(vec3 packed) {
	vec2 lean = packed.rg * 2.0 - 1.0;
	return vec3(lean, sqrt(max(0.0, 1.0 - dot(lean, lean))));
}

float hash(float n) {
	return fract(sin(n * 91.345 + seed * 17.31) * 4375.85);
}

vec3 flat_colour(float which) {
	int pick = int(hash(which) * 5.99);
	if (pick == 0) return vec3(0.50, 0.42, 0.26);
	if (pick == 1) return vec3(0.33, 0.42, 0.33);
	if (pick == 2) return vec3(0.52, 0.36, 0.29);
	if (pick == 3) return vec3(0.34, 0.40, 0.46);
	if (pick == 4) return vec3(0.55, 0.50, 0.40);
	return vec3(0.46, 0.33, 0.34);
}

void fragment() {
	vec3 face = normalize(side);
	if (!FRONT_FACING) {
		face = -face;
	}
	vec3 room = at + face * 0.06;
	float storey = floor((room.y + 0.12) / STOREY);
	float passage = storey < 0.5 ? passage_ground : passage_upper;
	bool hall = !flats || room.z < hall_front || abs(room.x) < passage;
	float column = step(dividers.x, room.x) + step(dividers.y, room.x) + step(dividers.z, room.x) + step(dividers.w, room.x);
	float home = storey * 7.0 + column + 1.0;

	bool own = !hall && own_high.y > 0.0 && all(greaterThan(room, own_low)) && all(lessThan(room, own_high));
	bool level = abs(face.y) > 0.6;
	vec3 along = level ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), face));
	vec3 up = level ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0);
	vec2 spot = vec2(dot(at, along), dot(at, up));
	vec2 dx = dFdx(spot);
	vec2 dy = dFdy(spot);
	float broad = texture(blotches, spot * 0.11 + seed * 0.13).r;
	float middle = texture(blotches, spot * 0.37 + 0.43).r;
	float fine = texture(blotches, spot * 1.9 + 0.17).r;

	vec3 color;
	vec3 bump = vec3(0.0, 0.0, 1.0);
	float rough = 0.85;
	float shade = 1.0;

	// The stairs climb between two walls, and the painted band climbs with them.
	bool well = hall && flight.z > 0.0 && room.z < flight.x && abs(room.x) < 1.5;
	float climbed = clamp((flight.x - room.z) / (flight.x - flight.y), 0.0, 1.0) * STOREY * 0.5;
	bool step_side = hall && flight.z > 0.0 && at.z < flight.x + 0.01 && !level && at.z > flight.y - 0.01 && abs(at.x) > 0.03 && abs(at.x) < 1.42 && (abs(face.z) > 0.5 || abs(at.x) < 0.1 || abs(abs(at.x) - 1.395) < 0.007) && !(narrow_house && abs(face.x) > 0.5 && abs(at.x) > 0.1);

	if (level && face.y > 0.0) {
		bool parquet = !hall;
		if (own) {
			color = textureGrad(own_floor, spot / own_floor_size, dx / own_floor_size, dy / own_floor_size).rgb * own_floor_tint * mix(0.8, 1.2, middle);
			bump = unpack(textureGrad(own_floor_normal, spot / own_floor_size, dx / own_floor_size, dy / own_floor_size).rgb);
			rough = mix(0.5, 0.9, broad);
			if (ring.z > 0.0) {
				float worn = exp(-pow((distance(room.xz, ring.xy) - ring.z + (broad - 0.5) * 0.5) / 0.20, 2.0)) * smoothstep(0.42, 0.62, middle * 0.5 + fine * 0.5);
				color = mix(color, ring_color * mix(0.7, 1.1, fine), worn * 0.75);
				rough = mix(rough, 0.35, worn);
			}
		} else if (parquet) {
			vec2 uv = spot / 1.4 + hash(home) * vec2(1.0, 0.7);
			color = textureGrad(flat_floor, uv, dx / 1.4, dy / 1.4).rgb;
			color = mix(vec3(dot(color, vec3(0.35, 0.5, 0.15))) * vec3(1.25, 0.98, 0.72), color, 0.45);
			bump = unpack(textureGrad(flat_floor_normal, uv, dx / 1.4, dy / 1.4).rgb);
			rough = mix(0.42, 0.80, smoothstep(0.35, 0.65, broad));
			color *= mix(1.25, 1.90, middle);
		} else if (well && at.z < flight.x + 0.001 && room.z > flight.y) {
			// Terrazzo treads: a dark rounded nose, hollowed and bleached in the middle by feet.
			color = textureGrad(stone, spot / 0.8, dx / 0.8, dy / 0.8).rgb * 1.5;
			float step_at = fract((flight.x - at.z) / flight.z);
			float nose = room.x < 0.0 ? step_at : 1.0 - step_at;
			float lane = 1.0 - smoothstep(0.12, 0.42, abs(abs(room.x) - 0.72));
			color *= mix(0.30, 1.0, smoothstep(0.13, 0.15, nose + (fine - 0.5) * 0.02 - lane * 0.03));
			color = mix(color, vec3(0.50, 0.47, 0.41), lane * 0.28 * (1.0 - smoothstep(0.1, 0.6, nose)));
			color *= mix(1.0, 0.45, smoothstep(0.72, 1.0, nose + (middle - 0.5) * 0.3));
			color *= mix(1.0, 0.55, smoothstep(0.45, 0.66, abs(abs(room.x) - 0.72)));
			rough = mix(0.72, 0.42, lane);
		} else {
			vec2 uv = spot / hall_floor_size;
			color = textureGrad(hall_floor, uv, dx / hall_floor_size, dy / hall_floor_size).rgb;
			bump = unpack(textureGrad(hall_floor_normal, uv, dx / hall_floor_size, dy / hall_floor_size).rgb);
			color *= mix(1.55, 2.05, smoothstep(0.25, 0.7, broad * 0.6 + middle * 0.4));
			rough = mix(0.34, 0.85, smoothstep(0.30, 0.60, middle));
		}
		float dust = smoothstep(0.62, 0.86, fine * 0.4 + broad * 0.6);
		color = mix(color, vec3(0.20, 0.17, 0.13), dust * 0.45);
		rough = mix(rough, 0.95, dust);
	} else if (step_side) {
		color = textureGrad(stone, spot / 0.8, dx / 0.8, dy / 0.8).rgb * mix(0.75, 1.25, broad);
		rough = 0.7;
	} else {
		float height = level ? 2.6 : mod(at.y + 0.0005, STOREY);
		if (well && !level) {
			float ground = room.x < 0.0 ? climbed : STOREY - climbed;
			height = mod(at.y - ground, STOREY);
		}
		vec2 uv = spot * 0.42;
		vec3 raw = textureGrad(plaster_color, uv, dx * 0.42, dy * 0.42).rgb;
		vec3 raw2 = textureGrad(plaster_color, uv.yx * 0.71 + 0.3, dx.yx * 0.30, dy.yx * 0.30).rgb;
		float grain = mix(raw.g, raw2.g, 0.5);
		vec3 lime = vec3(grain) * vec3(1.05, 0.99, 0.88) * 1.15;
		bump = unpack(textureGrad(plaster_normal, uv, dx * 0.42, dy * 0.42).rgb);
		bump.xy *= level ? 0.20 : 0.28;

		vec3 top = hall ? hall_wall : flat_colour(home);
		vec3 under = hall ? mix(hall_wall, vec3(0.30, 0.45, 0.47), 0.6) : flat_colour(home + 31.0);
		if (level) {
			top = vec3(0.60, 0.57, 0.49);
			under = vec3(0.50, 0.50, 0.44);
		}
		vec3 paint = top * mix(0.80, 1.12, broad);
		rough = 0.92;
		bool oil = hall && !level && height < DADO + (middle - 0.5) * 0.012;
		if (!hall && !level) {
			// Rolled ornament: one colour of a second paint, thin and uneven.
			int which = int(hash(home + 7.0) * 2.99);
			float across = 0.86;
			vec3 ink = textureGrad(roller, spot / across, dx / across, dy / across).rgb;
			float print = which == 0 ? ink.r : (which == 1 ? ink.g : ink.b);
			print *= 1.0 - smoothstep(2.60, 2.61, height);
			vec3 second = hash(home + 3.0) > 0.45 ? mix(top, vec3(0.88, 0.84, 0.72), 0.75) : top * vec3(0.50, 0.44, 0.40);
			paint = mix(paint, second, print * mix(0.65, 1.0, middle));
			// The painter's line under the ceiling, and the plain band above it.
			paint = mix(paint, vec3(0.62, 0.59, 0.51), step(2.64, height));
			paint = mix(paint, second * 0.7, step(2.605, height) * step(height, 2.64));
		}
		if (oil) {
			paint = mix(vec3(dot(hall_paint, vec3(0.33))), hall_paint, 0.72) * mix(1.35, 1.85, broad);
			rough = 0.36 + 0.30 * middle;
			bump.xy *= 0.55;
		} else if (hall && !level && height < DADO + 0.045) {
			paint = hall_paint * 0.35;
			rough = 0.5;
		}

		// Flakes: the top coat, then an older colour, then bare plaster. More of it low down.
		float low = level ? 0.0 : 1.0 - smoothstep(0.0, 1.1, height);
		float peel = broad * 0.50 + middle * 0.33 + fine * 0.17 + low * 0.07 + (oil ? 0.025 : 0.0) + (level ? 0.02 : 0.0);
		float gone = smoothstep(0.700, 0.706, peel);
		float bare = smoothstep(0.735, 0.745, peel + (fine - 0.5) * 0.03);
		float lip = smoothstep(0.686, 0.700, peel) * (1.0 - gone);
		vec3 old = under * mix(0.75, 1.05, fine);
		color = mix(paint, old, gone);
		color = mix(color, lime * vec3(0.62, 0.58, 0.51), bare);
		color *= mix(0.80, 1.10, smoothstep(0.25, 0.75, grain));
		color *= 1.0 + 0.22 * lip;
		rough = mix(rough, 0.95, gone);
		// Paint has an edge you can see in a flashlight.
		vec2 slope = vec2(texture(blotches, (spot + vec2(0.006, 0.0)) * 0.37 + 0.43).r, texture(blotches, (spot + vec2(0.0, 0.006)) * 0.37 + 0.43).r) - middle;
		bump.xy += slope * 3.2 * max(lip, gone * (1.0 - bare));

		float swap = level ? 0.0 : (own ? own_wall_amount : (hall && height > hall_scan_from ? hall_scan_amount : 0.0));
		if (swap > 0.0) {
			float wide = own ? own_wall_size : hall_scan_size;
			vec2 su = spot / wide;
			vec3 scan = own ? textureGrad(own_wall, su, dx / wide, dy / wide).rgb * own_wall_tint : textureGrad(hall_scan, su, dx / wide, dy / wide).rgb * hall_scan_tint;
			vec3 dent = unpack(own ? textureGrad(own_wall_normal, su, dx / wide, dy / wide).rgb : textureGrad(hall_scan_normal, su, dx / wide, dy / wide).rgb);
			float here = smoothstep(1.0 - swap - 0.03, 1.0 - swap + 0.03, broad * 0.6 + middle * 0.4);
			if (swap >= 0.99) here = 1.0;
			color = mix(color, scan, here);
			bump = mix(bump, dent, here);
			rough = mix(rough, 0.9, here);
		}

		// Rain that found its way down, with a tide line.
		float leak = level ? broad * 0.55 + middle * 0.45 : broad * 0.45 + texture(blotches, vec2(spot.x * 0.9, spot.y * 0.022) + 0.7).r * 0.55 + smoothstep(1.4, 3.0, height) * 0.07 - 0.04;
		float wet = smoothstep(0.735, 0.765, leak);
		float tide = smoothstep(0.71, 0.74, leak) * (1.0 - smoothstep(0.742, 0.79, leak));
		color *= mix(vec3(1.0), vec3(0.66, 0.58, 0.44), wet * 0.75);
		color *= mix(vec3(1.0), vec3(0.55, 0.42, 0.26), tide * 0.45);
		if (!level) {
			// Decades of shoulders and hands, shoes and mops.
			float rubbed = exp(-pow((height - 1.12) / 0.30, 2.0)) * smoothstep(0.35, 0.62, middle);
			color *= mix(1.0, 0.68, rubbed);
			color *= mix(0.36, 1.0, smoothstep(0.0, 0.42, height + (middle - 0.5) * 0.35));
			color *= mix(1.0, 0.66, smoothstep(2.45, 3.0, height + (broad - 0.5) * 0.5));
			float board = hall ? 0.11 : 0.085;
			if (height < board) {
				vec3 plinth = hall ? textureGrad(stone, spot / 0.8, dx / 0.8, dy / 0.8).rgb * 0.62 : vec3(0.115, 0.060, 0.032) * mix(0.6, 1.2, fine);
				color = plinth * mix(0.45, 1.0, smoothstep(0.0, 0.05, height));
				rough = 0.5;
				bump = vec3(0.0, 0.0, 1.0);
			}
			// A shadow and a lit edge where the skirting ends.
			float ledge = smoothstep(board - 0.012, board - 0.003, height) * (1.0 - smoothstep(board, board + 0.003, height));
			bump.y += ledge * 1.6;
			shade = mix(0.45, 1.0, smoothstep(board, board + 0.018, height) + step(height, board - 0.001));
		}
	}
	ALBEDO = color * mix(1.0, shade, 0.8);
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.38;
	AO = 1.0;
	mat3 out_of_building = transpose(mat3(to_building));
	vec3 lie = along * bump.x + up * bump.y + face * max(bump.z, 0.25);
	NORMAL = normalize(mat3(VIEW_MATRIX) * (out_of_building * lie));
}
