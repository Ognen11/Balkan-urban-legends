shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;

#include "res://Models/Buildings/Hospital/ward_finish.gdshaderinc"

uniform bool floor_tile = false;
varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (floor_tile) {
		vec2 tile = fract(world_point.xz * 1.55);
		vec2 joint = min(tile, 1.0 - tile);
		float grout = 1.0 - smoothstep(0.008, 0.025, min(joint.x, joint.y));
		float stains = smoothstep(0.6, 0.86, ward_noise(world_point.xz * 3.4));
		ALBEDO = mix(vec3(0.85, 0.86, 0.80), vec3(0.30, 0.28, 0.23), max(grout * 0.83, stains * 0.48));
		ROUGHNESS = mix(0.54, 0.94, max(grout, stains));
	} else {
		ALBEDO = ward_paint(world_point);
		ROUGHNESS = 0.91;
	}
}
