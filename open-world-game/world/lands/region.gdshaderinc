#include "res://world/color_space.gdshaderinc"
// Buildings of a Region: one picture layer per material, named by the alpha of the vertex colour;
// its red is how much light gets there.

uniform sampler2DArray layers : source_color, filter_linear_mipmap, repeat_enable;
uniform float lights_up = 0.0;
uniform float night = 0.0;

varying flat float layer;

void vertex() {
	layer = floor(COLOR.a * 255.0 + 0.5);
}

void fragment() {
	vec4 look = texture(layers, vec3(UV, layer));
#ifdef CUT
	if (look.a < 0.45) {
		discard;
	}
#endif
	vec3 color = look.rgb;
	if (lights_up > 0.0) {
		// Photographs of lit houses at night: by day evened out and bright, at night they shine by themselves.
		float light = dot(color, vec3(0.3, 0.6, 0.1));
		vec3 day = mix(vec3(light), color, 0.55) * vec3(1.0, 1.0, 1.05);
		day = encode(vec3(0.03)) + day * 1.1 / (vec3(0.5) + day);
		float kind = fract(layer * 0.37);  // some are ochre, some brick, some cream
		day *= encode(kind < 0.33 ? vec3(0.80, 0.62, 0.42) : kind < 0.66 ? vec3(0.72, 0.50, 0.40) : vec3(0.78, 0.72, 0.60));
		EMISSION = color * encode(vec3(0.75)) * night;
		color = mix(day, color * 0.5, night);
	}
	// Windows of our own houses have no light of day in their colour; they are lit at night.
	float glows = step(COLOR.r, 0.1);
	EMISSION += color * encode(vec3(1.0, 0.85, 0.55)) * glows * night;
	ALBEDO = min(color, vec3(0.95)) * mix(encode(vec3(COLOR.r)), vec3(0.85), glows);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
