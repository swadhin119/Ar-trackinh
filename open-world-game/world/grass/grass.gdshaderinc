#include "res://world/color_space.gdshaderinc"
// Grass blades: colour by height, gentle wind, lit like the ground they stand on. With LANDS it grows beyond the
// tunnel, where it takes its colour from the picture of the ground.

uniform highp sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D normals : filter_linear, repeat_disable;
uniform sampler2D road_mask : filter_linear, repeat_disable;
#ifdef LANDS
uniform sampler2D road_distance : filter_linear, repeat_disable;
uniform sampler2D ground_map : source_color, filter_linear, repeat_disable;
const vec2 CORNER = vec2(512.0, -1024.0);
const vec2 MAP = vec2(3072.0, 4096.0);
const float STEP = 4.0;
const vec2 LAST = vec2(767.99, 1023.99);
varying flat vec3 soil;
#else
const vec2 CORNER = vec2(-512.0);
const vec2 MAP = vec2(1024.0);
const float STEP = 2.0;
const vec2 LAST = vec2(511.99);
#endif
uniform float extent = 44.0;
uniform bool is_flower = false;
uniform vec4 root_color : source_color = vec4(0.18, 0.26, 0.07, 1.0);
uniform vec4 tip_color : source_color = vec4(0.36, 0.44, 0.16, 1.0);

varying float tone;
varying flat vec3 petal;
varying flat vec3 ground_normal;

// On the same triangles as Terrain.height_at().
float ground(highp vec2 p) {
	highp vec2 g = clamp((p - CORNER) / STEP, vec2(0.0), LAST);
	ivec2 i = ivec2(floor(g));
	vec2 f = fract(g);
	float a = texelFetch(heights, i, 0).r;
	float b = texelFetch(heights, i + ivec2(1, 0), 0).r;
	float c = texelFetch(heights, i + ivec2(0, 1), 0).r;
	float d = texelFetch(heights, i + ivec2(1, 1), 0).r;
	return f.x + f.y < 1.0 ? a + (b - a) * f.x + (c - a) * f.y : d + (c - d) * (1.0 - f.x) + (b - d) * (1.0 - f.y);
}

void vertex() {
	highp vec2 seed = MODEL_MATRIX[3].xz;
	vec3 blade = VERTEX - MODEL_MATRIX[3].xyz;
	highp vec2 camera = CAMERA_POSITION_WORLD.xz;
	highp vec2 spot = camera + (fract((seed - camera) / extent + 0.5) - 0.5) * extent;
	vec2 map_uv = (spot - CORNER) / MAP;
	ground_normal = normalize(textureLod(normals, map_uv, 0.0).xyz * 2.0 - 1.0);
	float size = 1.0 - smoothstep(0.32, 0.5, length(spot - camera) / extent);
#ifdef LANDS
	vec4 ground_ = textureLod(ground_map, map_uv, 0.0);
	soil = ground_.rgb;
	vec2 in_field = abs(spot - vec2(2227.5, 1630.0)) - vec2(162.5, 300.0);  // flowers, FLOWERS in tools/build_south.py
	bool field = max(in_field.x, in_field.y) < 0.0;
	vec2 in_wood = abs(spot - vec2(2750.0, 607.0)) - vec2(690.0, 335.0);  // the jungle has its own
	size *= step(ground_.a, 0.5) * step(4.9, textureLod(road_distance, map_uv, 0.0).r) * step(0.8, ground_normal.y) * step(0.0, max(in_wood.x, in_wood.y));
	size *= is_flower && field ? 1.6 : step(max(soil.r, soil.b) * 1.05, soil.g);
#else
	const bool field = false;
	vec4 mask = textureLod(road_mask, map_uv, 0.0);
	size *= step(mask.a, 0.3) * step(4.6, mask.r * 8.0) * step(0.8, ground_normal.y);
#endif
	if (UV.y > 0.9 && UV.x > 0.75 || is_flower) {
		vec2 patch_uv = floor(spot / 7.0);
		float meadow = fract(sin(dot(patch_uv, vec2(41.3, 289.1))) * 9731.7);
		size *= field ? 1.0 : step(0.62, meadow);
		float kind = fract(meadow * 17.0 + floor(seed.x * 3.0) * 0.07);
		petal = kind < 0.3 ? vec3(0.9, 0.88, 0.8) : kind < 0.55 ? vec3(0.95, 0.68, 0.05) : kind < 0.8 ? vec3(0.42, 0.16, 0.65) : vec3(0.8, 0.07, 0.06);
#ifdef LANDS
		petal = field && max(soil.r, soil.b) > soil.g ? min(soil * 1.35, vec3(1.0)) : petal;
#endif
	}
	blade *= size;
	float sway = sin(TIME * 1.7 + spot.x * 0.6 + spot.y * 0.4) + 0.5 * sin(TIME * 3.1 + spot.x * 2.0);
	blade.x += sway * 0.035 * UV.y * UV.y * size;
	VERTEX = vec3(spot.x, ground(spot), spot.y) + blade;
	tone = 0.8 + 0.4 * fract(sin(dot(floor(seed * 10.0), vec2(12.9, 78.2))) * 437.5);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz);
#ifdef LANDS
	ALBEDO = soil * mix(0.7, 1.75, UV.y) * tone;
#else
	ALBEDO = mix(root_color.rgb, tip_color.rgb, UV.y) * tone;
#endif
	if (UV.x > 0.75) {
		ALBEDO = encode(mix(petal, vec3(0.75, 0.45, 0.03), step(1.6, UV.x)));
	}
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
