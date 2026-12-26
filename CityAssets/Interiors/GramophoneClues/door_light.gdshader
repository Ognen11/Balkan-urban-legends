shader_type spatial;
render_mode unshaded, blend_add, fog_disabled, depth_draw_never;
// Candlelight that leaks out under a door: a bright line at the gap, or a fan of light on the floor.

uniform vec3 candle : source_color = vec3(1.0, 0.50, 0.18);
uniform bool on_floor = true;
uniform float brightness = 1.0;
uniform float phase = 0.0;
// The hall's own floor, laid out the way interior_surface.gdshader does.
uniform sampler2D hall_floor : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float hall_floor_size = 0.8;
uniform mat4 to_building;
varying vec2 at;

void vertex() {
	at = (to_building * MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float t = TIME + phase;
	float flicker = 0.88 + 0.12 * sin(t * 9.0 + sin(t * 23.0) * 1.7);
	float away = on_floor ? UV.y : 0.0;
	// Feet cross the gap, turn, and cross back.
	float foot = 0.5 + 0.34 * sin(t * 0.9);
	float spread = 0.045 + 0.10 * away;
	float x = (UV.x - 0.5) / mix(0.62, 1.0, away) + 0.5;
	float feet = 2.0 - smoothstep(spread * 0.35, spread, abs(x - foot + 0.055)) - smoothstep(spread * 0.35, spread, abs(x - foot - 0.055));
	float lit = 1.0 - 0.93 * clamp(feet, 0.0, 1.0) * (1.0 - 0.6 * away);
	float edge = smoothstep(-0.02, 0.10 + 0.25 * away, x) * (1.0 - smoothstep(0.90 - 0.25 * away, 1.02, x));
	float fall = on_floor ? exp(-away * 4.2) * (1.0 - smoothstep(0.7, 1.0, away)) : 2.2;
	vec3 surface = on_floor ? texture(hall_floor, at / hall_floor_size).rgb * 2.4 : vec3(1.0);
	ALBEDO = candle * surface * lit * edge * fall * flicker * brightness;
}
