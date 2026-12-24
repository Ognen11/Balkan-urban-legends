shader_type spatial;
// Window panes with a curtain behind. COLOR.rgb: curtain or lamp colour. COLOR.a: how brightly the room is lit.

void fragment() {
	float folds = 0.75 + 0.25 * sin(UV.x * 46.0 + sin(UV.y * 5.0 + COLOR.r * 20.0) * 1.2);
	float gap = smoothstep(0.02, 0.05, abs(UV.x - 0.42 - COLOR.b * 0.2));
	vec3 cloth = pow(COLOR.rgb, vec3(2.2)) * folds;
	ALBEDO = mix(vec3(0.012, 0.015, 0.02), cloth * 0.16, gap);
	EMISSION = vec3(0.0);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
