shader_type spatial;
render_mode unshaded, fog_disabled;
// A drawn curtain with candlelight behind it, and the Lady's shadow turning on it.

// Thirty-two outlines of her dance, eight across and four down.
uniform sampler2D dance : filter_linear_mipmap, repeat_disable;
uniform vec3 candle : source_color = vec3(1.0, 0.52, 0.20);
uniform float brightness = 0.75;
uniform vec2 size = vec2(1.7, 2.6);
// How high above the room's floor the curtain starts.
uniform float sill = 0.2;
uniform float dancer : hint_range(0.0, 1.0) = 0.0;
uniform float phase = 0.0;

float frame(float which, vec2 spot) {
	vec2 cell = vec2(mod(which, 8.0), floor(which / 8.0));
	if (any(lessThan(spot, vec2(0.02))) || any(greaterThan(spot, vec2(0.98)))) {
		return 1.0;
	}
	return textureLod(dance, (cell + spot) / vec2(8.0, 4.0), 1.8).r;
}

void fragment() {
	float t = TIME + phase;
	float at = mod(t * 7.0, 32.0);
	float drift = sin(t * 0.45) * max(size.x * 0.30 - 0.3, 0.1);
	vec2 metres = vec2((UV.x - 0.5) * size.x - drift, (1.0 - UV.y) * size.y + sill);
	vec2 spot = vec2(metres.x / 2.9 + 0.5, 1.0 - (metres.y - 0.30) / 2.9 - 0.02);
	float shadow = dancer * (1.0 - mix(frame(floor(at), spot), frame(mod(floor(at) + 1.0, 32.0), spot), fract(at)));
	float folds = 0.80 + 0.20 * sin(UV.x * size.x * 26.0 + sin(UV.y * 5.0) * 1.1);
	float weave = 0.94 + 0.06 * sin(UV.x * size.x * 420.0) * sin(UV.y * 900.0);
	float pool = exp(-length((metres - vec2(-drift * 0.5, 1.35)) * vec2(0.9, 0.62)) * 0.85);
	float flicker = 0.90 + 0.10 * sin(t * 9.0 + sin(t * 23.0) * 1.7);
	vec3 light = candle * (0.28 + 1.25 * pool) * folds * weave * flicker * brightness;
	ALBEDO = mix(light, light * vec3(0.10, 0.045, 0.03), shadow * 0.96);
}
