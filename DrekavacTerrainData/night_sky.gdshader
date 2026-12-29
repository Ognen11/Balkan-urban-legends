shader_type sky;
// Realistic moonlit night over the Balkans for the Drekavac level.
//   stars      8,800 real stars from a catalogue, in their true places, brightness and colour
//   Milky Way  photographic panorama by ESO/S. Brunier (CC BY 4.0, credited in the game)
//   sky glow   colours and falloff measured from the moonlit HDRI Textures/sky/kloppenheim_02_puresky_1k.hdr
// Notes: Brain/Systems/Night sky.md
//
// Read by other scripts, so keep these names:
//   moon_azimuth, moon_elevation  optimization/graphics/visual_upgrade/visual_upgrade.gd aims the moonlight with them
//   dawn, dawn_direction          ritual/scripts/ending_sequence.gd
// Do not use TIME here. It makes Godot redraw the sky's reflection map every frame.
// The sky is black when the Environment's background_energy_multiplier is 0.

group_uniforms Moon;
uniform sampler2D moon_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float moon_azimuth : hint_range(-180.0, 180.0) = -152.5;
uniform float moon_elevation : hint_range(0.0, 80.0) = 39.8;
/** Degrees. The real moon is 0.26. */
uniform float moon_radius : hint_range(0.25, 4.0) = 0.7;
uniform float moon_brightness : hint_range(0.0, 4.0) = 1.0;
/** Moonlight scattered by the air around the moon. */
uniform float moon_glare : hint_range(0.0, 3.0) = 1.0;
group_uniforms Stars;
uniform sampler2D star_map : filter_nearest, repeat_disable, hint_default_black;
uniform float star_brightness : hint_range(0.0, 4.0) = 1.0;
uniform sampler2D milky_way_texture : source_color, filter_linear_mipmap, repeat_enable, hint_default_black;
uniform float milky_way : hint_range(0.0, 3.0) = 1.0;
/** Hours. Turns the star sphere around the pole star. 6.5 = midnight at the end of December. */
uniform float sidereal_time : hint_range(0.0, 24.0) = 6.5;
/** Degrees north. 44 = Serbia. */
uniform float latitude : hint_range(-90.0, 90.0) = 44.0;
group_uniforms Background;
uniform float sky_glow : hint_range(0.0, 4.0) = 1.0;
group_uniforms Dawn;
// Dawn after the final ritual. 0 = night.
uniform float dawn : hint_range(0.0, 1.0) = 0.0;
uniform vec3 dawn_direction = vec3(0.58, 0.05, 0.81);

const int CELLS = 48; // keep in step with sky/build_star_map.gd
const int SLOTS = 8;
// Equatorial (x = RA 0h, y = north pole, z = RA 6h) to the panorama's galactic frame. The photo is tilted by
// about 3 degrees; this matrix was fitted to its bright stars, so it lines up with the catalogue.
const mat3 TO_GALACTIC = mat3(
	vec3(-0.0021534, -0.8774927, 0.4795851),
	vec3(-0.4542501, 0.4281091, 0.7812678),
	vec3(-0.8908716, -0.2161692, -0.3995231));

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

ivec2 star_cell(vec3 d) {
	vec3 a = abs(d);
	int face;
	vec2 uv;
	if (a.x >= a.y && a.x >= a.z) {
		face = d.x > 0.0 ? 0 : 1;
		uv = d.yz / a.x;
	} else if (a.y >= a.z) {
		face = d.y > 0.0 ? 2 : 3;
		uv = d.xz / a.y;
	} else {
		face = d.z > 0.0 ? 4 : 5;
		uv = d.xy / a.z;
	}
	ivec2 cell = clamp(ivec2((atan(uv) / (PI * 0.5) + 0.5) * float(CELLS)), ivec2(0), ivec2(CELLS - 1));
	return ivec2(face * CELLS + cell.x, cell.y * SLOTS);
}

// B-V colour index (packed 0-1) to the colour the star has for the eye: much paler than in long exposures
vec3 star_color(float t) {
	vec3 blue = vec3(0.80, 0.89, 1.12);
	vec3 white = vec3(1.0, 0.99, 0.97);
	vec3 orange = vec3(1.16, 0.93, 0.70);
	return t < 0.33 ? mix(blue, white, t / 0.33) : mix(white, orange, min((t - 0.33) / 0.42, 1.0));
}

// Each star is the blur a camera makes of a point of light. Its total light stays the same when it is
// smaller than a pixel, so it looks alike at every resolution and does not flicker when you turn.
vec3 stars(vec3 d, vec3 px, vec3 py) {
	float xx = dot(px, px);
	float xy = dot(px, py);
	float yy = dot(py, py);
	float area = max(xx * yy - xy * xy, 1e-20);
	float pixel = sqrt(sqrt(area)); // radians
	float sigma = max(0.00052, pixel * 0.58);
	float shrink = 0.00052 * 0.00052 / (sigma * sigma);
	ivec2 at = star_cell(d);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < SLOTS; i++) {
		vec4 star = texelFetch(star_map, at + ivec2(0, i), 0);
		if (star.w < 0.0) {
			break;
		}
		vec3 offset = d - star.xyz;
		vec2 along = vec2(dot(offset, px), dot(offset, py));
		float away = length(vec2(yy * along.x - xy * along.y, xx * along.y - xy * along.x)) / area * pixel;
		if (away < 0.017) {
			float magnitude = floor(star.w) / 1023.0 * 9.0 - 2.0;
			float light = pow(10.0, -0.4 * 0.78 * magnitude);
			float core = exp(-away * away / (2.0 * sigma * sigma)) * shrink;
			float bloom = 0.0016 / (1.0 + pow(away / 0.0011, 2.6)) * smoothstep(0.0072, 0.0, away);
			sum += star_color(fract(star.w)) * light * (core + bloom);
		}
	}
	return sum;
}

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	vec3 px = dFdx(dir);
	vec3 py = dFdy(dir);
	float pixel = max(length(px), length(py));
	float air = 1.0 / (up + 0.025 * exp(-11.0 * up)); // how many atmospheres the light crosses
	float above = smoothstep(-0.02, 0.03, dir.y);
	float dark = 1.0 - smoothstep(0.0, 0.55, dawn);   // stars go out early in the dawn

	float azimuth = radians(moon_azimuth);
	float elevation = radians(moon_elevation);
	vec3 moon = vec3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation));
	float radius = radians(moon_radius);
	float to_moon = length(cross(dir, moon));
	to_moon = dot(dir, moon) > 0.0 ? asin(min(to_moon, 1.0)) : PI - asin(min(to_moon, 1.0));
	float degrees_off = degrees(to_moon);

	// Moonlit air: palest at the horizon, darkest overhead
	vec3 night = mix(vec3(0.065, 0.084, 0.122), vec3(0.2, 0.25, 0.31), exp(-up * 3.1)) * 0.19 * sky_glow;
	// Its glare: a power law, as in real skies, with a tight aureole that belongs to the bright disc
	float off = max(degrees_off, moon_radius);
	night += vec3(0.86, 1.0, 1.22) * moon_glare
			* (0.216 * pow(off + 0.6, -1.25) * exp(-off / 38.0) + 0.5 * pow(off / moon_radius, -3.2));

	if (!AT_CUBEMAP_PASS && dir.y > -0.02 && dark > 0.0) {
		float lat = radians(latitude);
		float lst = sidereal_time * TAU / 24.0;
		// world (x = east, y = up, -z = north) to equatorial
		vec3 pole = vec3(0.0, sin(lat), -cos(lat));
		vec3 meridian = vec3(0.0, cos(lat), sin(lat)); // where the celestial equator culminates
		vec3 local = vec3(dot(dir, meridian), dot(dir, pole), dir.x);
		mat3 spin = mat3(vec3(cos(lst), 0.0, sin(lst)), vec3(0.0, 1.0, 0.0), vec3(-sin(lst), 0.0, cos(lst)));
		vec3 equatorial = spin * local;
		vec3 thinned = exp(-vec3(0.10, 0.15, 0.24) * (min(air, 30.0) - 1.0)); // low stars are dimmer and redder
		float behind_moon = smoothstep(1.0, 1.15, to_moon / radius);

		night += stars(equatorial, spin * vec3(dot(px, meridian), dot(px, pole), px.x), spin * vec3(dot(py, meridian), dot(py, pole), py.x))
				* 17.0 * star_brightness * thinned * dark * above * behind_moon;

		vec3 g = TO_GALACTIC * equatorial;
		vec2 uv = vec2(0.5 - atan(g.z, g.x) / TAU, acos(clamp(g.y, -1.0, 1.0)) / PI);
		// a little blurred: the photo's own stars would double the real ones
		vec3 glow = textureLod(milky_way_texture, uv, 3.0).rgb;
		glow = min(glow, textureLod(milky_way_texture, uv, 5.0).rgb * 1.5);
		glow = max(glow - vec3(0.0035), vec3(0.0));
		glow = mix(vec3(dot(glow, vec3(0.3, 0.5, 0.2))), glow, 0.45); // the eye sees almost no colour in it
		night += glow * 0.42 * milky_way * thinned * dark * above * behind_moon;
	}

	if (!AT_CUBEMAP_PASS && degrees_off < moon_radius * 1.3) {
		vec3 right = vec3(-cos(azimuth), 0.0, sin(azimuth));
		vec3 top = cross(right, moon);
		vec2 disc = vec2(dot(dir, right), dot(dir, top)) / sin(radius);
		float d = length(disc);
		// tilted like the real moon west of the meridian
		disc = mat2(vec2(0.88, -0.475), vec2(0.475, 0.88)) * disc;
		vec3 normal = vec3(disc, sqrt(max(1.0 - d * d, 0.0)));
		vec2 uv = vec2(0.5 + atan(normal.x, normal.z) / TAU, acos(clamp(normal.y, -1.0, 1.0)) / PI);
		float lod = max(log2(4000.0 / TAU * pixel / radius), 1.0);
		float surface = textureLod(moon_texture, uv, lod).r;
		// Almost full. The moon's dust throws light straight back, so the disc is flat, not shaded like a ball.
		float lit = smoothstep(-0.05, 0.22, dot(normal, normalize(vec3(-0.5, 0.08, 0.86))));
		vec3 face = vec3(1.0, 0.975, 0.93) * (0.006 + 5.2 * pow(surface, 1.25) * lit) * moon_brightness;
		float soft = max(pixel / radius * 0.75, 0.01);
		night = mix(night, face + night * 0.25, 1.0 - smoothstep(1.0 - soft, 1.0 + soft, d));
	}

	if (dawn > 0.0) {
		vec3 sun_dir = normalize(dawn_direction);
		vec2 flat_eye = normalize(dir.xz + vec2(1e-4));
		float toward = max(dot(flat_eye, normalize(sun_dir.xz + vec2(1e-4))), 0.0);
		vec3 zenith = vec3(0.16, 0.27, 0.46);
		vec3 rim = mix(vec3(0.42, 0.38, 0.42), vec3(1.0, 0.56, 0.3), pow(toward, 2.5));
		vec3 day = mix(zenith, rim, exp(-min(up, 1.0) * 4.5));
		float cos_sun = max(dot(dir, sun_dir), 0.0);
		day += vec3(1.0, 0.72, 0.45) * (pow(cos_sun, 1400.0) * 14.0 + pow(cos_sun, 18.0) * 0.55);
		night = mix(night, day * 1.6, smoothstep(0.0, 1.0, dawn));
	}

	// a little noise, so the dark gradient shows no bands
	night += (hash(FRAGCOORD.xy) - 0.5) * 0.0025;
	COLOR = max(night, vec3(0.0));
}
