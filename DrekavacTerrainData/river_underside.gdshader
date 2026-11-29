shader_type spatial;
render_mode cull_front, shadows_disabled;

uniform sampler2D ripple_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec4 water_color : source_color = vec4(0.045,0.23,0.26,1.0);
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec2 flow = vec2(0.012,-0.028)*TIME;
	vec2 ripples = texture(ripple_normal,world_position.xz*0.075+flow).rg*2.0-1.0;
	NORMAL = mat3(VIEW_MATRIX)*normalize(vec3(ripples.x,-1.0,ripples.y));
	ALBEDO = water_color.rgb;
	EMISSION = water_color.rgb*(0.35+length(ripples)*0.12);
	ROUGHNESS = 0.4;
	SPECULAR = 0.45;
}
