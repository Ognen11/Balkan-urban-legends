shader_type spatial;
// Everything bolted to the facades. COLOR.rgb: paint. COLOR.a: 1 plain, 0.5 roller-shutter slats, 0 cloth.
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D drips : filter_linear_mipmap, repeat_enable;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float along = world.x * 0.7 + world.z * 0.7;
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float speck = texture(grain, vec2(along, world.y) * 0.45).g;
	float stain = texture(drips, vec2(along * 0.31, world.y * 0.11)).r;
	bool slats = COLOR.a > 0.25 && COLOR.a < 0.75;
	ALBEDO = paint * mix(0.7, 1.15, speck) * mix(1.0, 0.55, smoothstep(0.3, 0.85, stain));
	ROUGHNESS = 0.92;
	if (slats) {
		float slat = fract(world.y / 0.055);
		float fade = 1.0 - smoothstep(0.2, 0.7, fwidth(world.y / 0.055));
		ALBEDO *= mix(0.8, mix(0.3, 1.0, smoothstep(0.0, 0.25, slat)), fade);
		ROUGHNESS = 0.6;
	}
}
