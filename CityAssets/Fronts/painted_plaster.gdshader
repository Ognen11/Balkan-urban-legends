shader_type spatial;
render_mode cull_disabled;
// FacadeWeathering with a coat of painted plaster that has come off in places.
uniform sampler2D facade_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D facade_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D facade_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D drip_mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D blotches : filter_linear_mipmap, repeat_enable;
uniform vec4 facade_tint : source_color = vec4(1.0);
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform vec4 paint : source_color = vec4(0.5);
uniform vec4 paint_low : source_color = vec4(0.3);
uniform float bare : hint_range(0.0, 1.0) = 0.3;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = UV * uv_scale.xy + uv_offset.xy;
	vec3 orm = texture(facade_orm, uv).rgb;
	vec3 brick = texture(facade_albedo, uv).rgb * facade_tint.rgb;
	vec2 wall = vec2(world.x * 0.7 + world.z * 0.7, world.y);
	vec3 coat = texture(plaster, wall * 0.22).rgb;
	float light = dot(coat, vec3(0.33));
	float blot = texture(blotches, wall / 32.0 * 0.33).r * 0.65 + texture(blotches, wall / 32.0 * 1.7 + 0.3).r * 0.35;
	float stain = smoothstep(0.26, 0.83, texture(drip_mask, vec2(wall.x * 0.21, world.y * 0.125)).r);
	float low = 1.0 - smoothstep(3.0, 3.02, world.y);
	vec3 colour = mix(paint.rgb, paint_low.rgb, low) * mix(0.55, 1.35, light);
	colour *= mix(0.8, 1.12, blot);
	// Plaster fails first near the ground, where damp climbs.
	float damp = 1.0 - smoothstep(0.0, 1.6, world.y);
	float edge = blot + (light - 0.45) * 0.22 + damp * 0.16 - (1.0 - bare) * 0.32 - 0.5;
	float gone = smoothstep(0.0, 0.008, edge);
	float rim = smoothstep(-0.012, 0.0, edge) * (1.0 - gone);
	vec3 albedo = mix(colour * (1.0 - rim * 0.3), brick * 0.8, gone);
	ALBEDO = albedo * mix(1.0, 0.45, stain * 0.7) * (1.0 - damp * 0.35);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(facade_normal, uv).rgb, 0.12 + 0.88 * gone);
	AO = mix(1.0, orm.r, gone);
	ROUGHNESS = mix(0.93, orm.g, gone);
	METALLIC = 0.0;
}
