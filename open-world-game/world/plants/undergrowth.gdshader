shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "res://world/color_space.gdshaderinc"
// Undergrowth of the jungle: the shader wraps every clump around the camera and sets it on the ground.

const vec2 CORNER = vec2(512.0, -1024.0);
const vec2 SIZE = vec2(3072.0, 2048.0);

uniform highp sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D road_distance : filter_linear, repeat_disable;
uniform sampler2D ground_map : filter_linear, repeat_disable;
uniform vec4 area;
uniform float extent = 52.0;

varying vec3 color;

// On the same triangles as Lands.height_at().
float ground(highp vec2 p) {
	highp vec2 g = clamp((p - CORNER) / 4.0, vec2(0.0), vec2(767.99, 511.99));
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
	vec2 uv = (spot - CORNER) / SIZE;
	vec4 soil = textureLod(ground_map, uv, 0.0);
	float size = 1.0 - smoothstep(0.34, 0.5, length(spot - camera) / extent);
	size *= step(area.x, spot.x) * step(spot.x, area.z) * step(area.y, spot.y) * step(spot.y, area.w);
	size *= smoothstep(4.2, 6.0, abs(textureLod(road_distance, uv, 0.0).r)) * step(soil.a, 0.5);
	size *= step(max(soil.r, soil.b) * 1.02, soil.g);  // not on tracks and in the water
	// Thick here, thin there.
	float patch_ = sin(spot.x * 0.21) * sin(spot.y * 0.17 + 1.3) + 0.5 * sin(spot.x * 0.07 + spot.y * 0.09);
	size *= clamp(0.85 + patch_ * 0.45, 0.35, 1.3);
	float dice = fract(sin(dot(floor(seed * 10.0), vec2(12.9, 78.2))) * 437.5);
	if (UV.x > 0.5) {
		size *= step(0.35, dice);
	}
	blade *= size;
	float sway = sin(TIME * 1.3 + spot.x * 0.5 + spot.y * 0.4) + 0.5 * sin(TIME * 2.7 + spot.x * 2.0);
	blade.x += sway * 0.03 * UV.y * UV.y * size;
	VERTEX = vec3(spot.x, ground(spot), spot.y) + blade;
	vec3 leaf = mix(vec3(0.008, 0.022, 0.005), mix(vec3(0.05, 0.1, 0.012), vec3(0.018, 0.07, 0.018), dice), UV.y);
	vec3 grass = mix(vec3(0.012, 0.025, 0.005), mix(vec3(0.06, 0.095, 0.012), vec3(0.1, 0.09, 0.02), dice * dice), UV.y);
	color = encode(mix(grass, leaf, UV.x) * (0.75 + 0.5 * dice));
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = color;
	ROUGHNESS = 0.85;
	SPECULAR = 0.08;
}
