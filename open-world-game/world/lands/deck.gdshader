shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Asphalt with lines. UV: metres to the right of the middle, metres along the road.

#include "res://world/color_space.gdshaderinc"

uniform sampler2D asphalt : source_color, filter_linear_mipmap, repeat_enable;

void fragment() {
	vec3 tar = texture(asphalt, UV * 0.3).rgb;
	float px = clamp(fwidth(UV.x), 0.01, 1.0);
	float side = abs(UV.x);
	tar = mix(tar, encode(vec3(0.62, 0.40, 0.07)), smoothstep(0.06 + px, 0.06 - px * 0.5, abs(side - 0.13)) * 0.8);
	tar = mix(tar, encode(vec3(0.62, 0.61, 0.57)), smoothstep(0.06 + px, 0.06 - px * 0.5, abs(side - 3.3)) * 0.8);
	ALBEDO = tar;
	ROUGHNESS = 1.0;
}
