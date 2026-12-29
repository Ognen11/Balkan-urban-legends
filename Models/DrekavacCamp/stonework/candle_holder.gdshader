shader_type spatial;
render_mode cull_disabled;

// Heights are measured in the source mesh, before the holder is placed in the level.
uniform vec4 brass : source_color = vec4(0.61, 0.45, 0.245, 1.0);
uniform vec4 wax : source_color = vec4(0.87, 0.79, 0.65, 1.0);
uniform vec3 cup_heights = vec3(0.2004);
varying float above_cup;

void vertex() {
	float rim = length(VERTEX.xz) < 0.06 ? cup_heights.x :
			(abs(VERTEX.z) < 0.05 ? cup_heights.y : cup_heights.z);
	above_cup = VERTEX.y - rim;
}

void fragment() {
	float candle = smoothstep(0.0, 0.0008, above_cup);
	ALBEDO = mix(brass.rgb, wax.rgb, candle);
	METALLIC = mix(0.78, 0.0, candle);
	ROUGHNESS = mix(0.39, 0.64, candle);
}
