shader_type spatial;
render_mode cull_disabled;
// A parked car: colours in the corners (linear), alpha 0 where the paint of the single car goes over them.
#include "res://world/color_space.gdshaderinc"

varying flat vec3 paint;

void vertex() {
	paint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	float trim = step(0.5, COLOR.a);
	ALBEDO = encode(COLOR.rgb * mix(paint, vec3(1.0), trim));
	ROUGHNESS = mix(0.3, 0.55, trim);
	METALLIC = 0.15;
}
