shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D reflection : source_color, filter_linear, repeat_disable;
uniform bool reflecting = false;

void fragment() {
	if (reflecting) {
		// The reflected image has already gone through the city's night exposure.
		ALBEDO = texture(reflection, vec2(1.0 - UV.x, UV.y)).rgb * vec3(1.62, 1.75, 1.71);
	} else {
		ALBEDO = vec3(0.0);
	}
}
