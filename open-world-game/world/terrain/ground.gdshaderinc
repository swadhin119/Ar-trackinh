// Shared by the two ground shaders.

#include "res://world/color_space.gdshaderinc"

uniform highp sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D normals : filter_linear_mipmap, repeat_disable;
uniform sampler2D road_distance : filter_linear, repeat_disable;
uniform sampler2D road_mask : filter_linear, repeat_disable;
// Colour of the ground from above; alpha: how much light reaches it.
uniform sampler2D ground_map : source_color, filter_linear_mipmap, repeat_disable;
// Real shadows reach this far; 0 without them.
uniform float shadow_distance = 45.0;

// The hill above the tunnel has its own heights.
uniform bool is_lifted = true;

varying highp vec3 world;

void vertex() {
	float skirt = VERTEX.y;
	if (is_lifted) {
		VERTEX.y = texelFetch(heights, ivec2(round((VERTEX.xz + 512.0) / 2.0)), 0).r + skirt * 5.0;
	}
	// Under the city and the street before the bridge the ground makes room for theirs (AREA in world/city/city.gd).
	vec2 in_city = abs(VERTEX.xz - vec2(30.0, -256.0)) - vec2(156.0, 96.0);
	vec2 in_avenue = abs(VERTEX.xz - vec2(56.0, 14.0)) - vec2(8.0, 7.0);
	VERTEX.y -= max(in_city.x, in_city.y) < -0.5 || max(in_avenue.x, in_avenue.y) < -0.5 ? 0.4 : 0.0;
	NORMAL = vec3(0.0, 1.0, 0.0);
	world = VERTEX;
}

// The baked shade stands in for real shadows; close by it only softens them.
vec3 ground_shade(float light, float away) {
	return encode(vec3(mix(1.0, light, mix(0.35, 1.0, smoothstep(shadow_distance * 0.7, shadow_distance + 0.01, away)))));
}

// Tyre tracks, dashed middle line and edge lines.
vec3 road_paint(vec3 tar, float road, vec4 mask, float px, float wear) {
	float away = abs(road);
	tar *= 1.0 - 0.12 * smoothstep(0.5, 0.0, abs(abs(away - 1.7) - 0.75));
	float along = atan(mask.b - 0.5, mask.g - 0.5) / 6.2832 + 0.5;
	float dash = smoothstep(0.08 + px, 0.08 - px * 0.5, away) * smoothstep(0.0, 0.02, along) * smoothstep(0.42, 0.40, along);
	float edge = smoothstep(0.06 + px, 0.06 - px * 0.5, abs(away - 3.3));
	return mix(tar, encode(vec3(0.62, 0.61, 0.57)), clamp(max(dash, edge) * wear, 0.0, 0.9));
}
