shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// One ring of pressure on its way out of the Drekavac's mouth. It is air: it bends what is behind it,
// pulls the colours a little apart, and only its crest catches some light, so that it shows at night too.

uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float width : hint_range(0.02, 0.4) = 0.13;
uniform float seed = 0.0;
uniform float age = 0.0;
uniform vec3 crest : source_color = vec3(0.16, 0.17, 0.19);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = length(p);
	float turn = atan(p.y, p.x);
	// A throat is not a loudspeaker: the ring is torn and shivers.
	float r = edge + 0.030 * sin(turn * 5.0 + seed + age * 9.0) + 0.016 * sin(turn * 11.0 - seed * 2.0 - age * 15.0);
	float across = (r - 0.80) / width;
	float band = exp(-across * across) * (1.0 - smoothstep(0.93, 1.0, edge));
	vec2 outward = vec2(dFdx(edge), dFdy(edge));
	outward /= max(length(outward), 0.000001);
	float away = -VERTEX.z;
	// It passes the camera without a cut.
	float shown = strength * smoothstep(0.35, 1.5, away);
	vec2 bend = (outward * across + vec2(-outward.y, outward.x) * 0.55) * band * shown * 0.030;
	vec3 colour = vec3(texture(view, SCREEN_UV - bend * 1.12).r, texture(view, SCREEN_UV - bend).g, texture(view, SCREEN_UV - bend * 0.88).b);
	float light = band * shown * (0.75 + 0.25 * sin(turn * 7.0 + seed * 3.0));
	// A thin bright crest and a dark trough behind it, so that it reads against night and against light.
	float line = exp(-pow((r - 0.84) / (width * 0.38), 2.0)) * (1.0 - smoothstep(0.93, 1.0, edge)) * shown;
	float trough = exp(-pow((r - 0.70) / (width * 0.6), 2.0)) * shown;
	ALBEDO = colour * (1.0 + 0.8 * light) * (1.0 - 0.35 * trough) + crest * (line * 0.62 + light * 0.20);
	ALPHA = clamp(band * 1.7, 0.0, 1.0) * smoothstep(0.0, 0.25, shown);
}
