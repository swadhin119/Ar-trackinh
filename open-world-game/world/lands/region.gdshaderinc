#include "res://world/color_space.gdshaderinc"
#ifdef GLASS
#include "res://world/mirror.gdshaderinc"
#endif
// Buildings of a Region: one picture layer per material, named by the alpha of the vertex colour;
// its red is how much light gets there.

uniform sampler2DArray layers : source_color, filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;
// GLASS: where the picture is not opaque there is glass, which mirrors the city; below 0.5 a light burns behind it at night.

varying flat float layer;
varying highp vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	// Windows of our own houses have no light of day in their colour; they are lit at night.
	float glows = step(COLOR.r, 0.1);
	EMISSION += color * encode(vec3(1.0, 0.85, 0.55)) * glows * night;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
#ifdef GLASS
	if (look.a < 0.97) {
		EMISSION += (color * encode(vec3(1.5, 1.05, 0.6)) + encode(vec3(0.16, 0.1, 0.045))) * (smoothstep(0.62, 0.45, look.a) * night);
		if (mirror_power > 0.0) {
			vec3 wall = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
			vec3 from = normalize(world - CAMERA_POSITION_WORLD);
			// No pane stands quite as straight as the next one.
			highp vec2 pane = floor(vec2(dot(world.xz, vec2(wall.z, -wall.x)) + 0.7, world.y) / vec2(2.7, 3.6));
			vec2 lean = vec2(fract(sin(dot(pane, vec2(12.9898, 78.233))) * 437.585), fract(sin(dot(pane, vec2(39.346, 11.135))) * 437.585)) - 0.5;
			vec3 towards = reflect(from, normalize(wall + vec3(wall.z * lean.x, lean.y, -wall.x * lean.x) * 0.05));
			float flat_view = 1.0 - clamp(-dot(from, wall), 0.0, 1.0);
			float mirror = clamp((1.0 - look.a) * 3.2, 0.0, 1.0) * (0.3 + 0.62 * flat_view * flat_view * flat_view) * mirror_power;
			color *= 1.0 - mirror;
			EMISSION += mirrored(towards, 0.0) * mirror;
			ROUGHNESS = mix(0.92, 0.2, mirror);
		}
	}
#endif
	ALBEDO = min(color, vec3(0.95)) * mix(encode(vec3(COLOR.r)), vec3(0.85), glows);
}
