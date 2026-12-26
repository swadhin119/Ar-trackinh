shader_type spatial;
render_mode specular_disabled;
// Everything of the neon city in one material: walls, signs, beams, lamps. The atlas holds the colours
// and, in alpha, what glows by itself; no lights are needed. See tools/build_city.py for the vertex data.

#include "res://world/color_space.gdshaderinc"
#include "res://world/mirror.gdshaderinc"

uniform sampler2DArray atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;
uniform vec3 haze = vec3(0.5, 0.3, 0.8);  // colour of the sky behind the streets

varying flat vec2 kind;  // layer; how it glows
varying flat vec3 tint;
varying highp vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = UV2;
	tint = encode(CUSTOM0.rgb * 2.0);
}

void fragment() {
	vec4 wall = texture(atlas, vec3(UV, floor(kind.x + 0.5)));
	float glow = decode(encode(vec3(wall.a)).r);
	if (kind.y < 0.5) {
		glow *= mix(0.6, 1.0, night);
	} else if (kind.y > 1.5) {  // a tube that goes out for a moment now and then
		float phase = fract(kind.y);
		float fit = step(0.86, fract(TIME * 0.11 + phase * 7.0));
		glow *= 1.0 - fit * step(0.45, fract(sin(floor(TIME * 14.0) + phase * 91.0) * 437.5)) * 0.8;
	}
	vec3 color = wall.rgb * tint;
	ALBEDO = color * (1.0 - 0.75 * glow);
	// Glass and metal catch the sky at flat angles.
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = color * glow * encode(vec3(kind.y < 0.5 ? 0.85 : 1.15));
	vec3 wall_faces = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (mirror_power > 0.0 && abs(wall_faces.y) < 0.3 && glow < 0.9 && VERTEX.z > -90.0) {
		vec3 mirror = mirrored(reflect(normalize(world - CAMERA_POSITION_WORLD), wall_faces), 1.0);
		EMISSION += mirror * (0.06 + 0.4 * edge * edge * edge) * (1.0 - glow);
	} else {
		EMISSION += haze * edge * edge * edge * 0.16 * (1.0 - glow);
	}
	ROUGHNESS = 1.0;
}
