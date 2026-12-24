shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Grass blades: colour by height, gentle wind, lit like the ground they stand on.

uniform highp sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D normals : filter_linear, repeat_disable;
uniform sampler2D road_mask : filter_linear, repeat_disable;
uniform float extent = 44.0;
uniform vec4 root_color : source_color = vec4(0.10, 0.15, 0.04, 1.0);
uniform vec4 tip_color : source_color = vec4(0.36, 0.44, 0.16, 1.0);

varying float tone;
varying flat vec3 ground_normal;

// On the same triangles as Terrain.height_at().
float ground(highp vec2 p) {
	highp vec2 g = clamp((p + 512.0) / 2.0, vec2(0.0), vec2(511.99));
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
	vec2 map_uv = (spot + 512.0) / 1024.0;
	vec4 mask = textureLod(road_mask, map_uv, 0.0);
	ground_normal = normalize(textureLod(normals, map_uv, 0.0).xyz * 2.0 - 1.0);
	float size = 1.0 - smoothstep(0.32, 0.5, length(spot - camera) / extent);
	size *= step(mask.a, 0.3) * step(4.6, mask.r * 8.0) * step(0.8, ground_normal.y);
	blade *= size;
	float sway = sin(TIME * 1.7 + spot.x * 0.6 + spot.y * 0.4) + 0.5 * sin(TIME * 3.1 + spot.x * 2.0);
	blade.x += sway * 0.035 * UV.y * UV.y * size;
	VERTEX = vec3(spot.x, ground(spot), spot.y) + blade;
	tone = 0.8 + 0.4 * fract(sin(dot(floor(seed * 10.0), vec2(12.9, 78.2))) * 437.5);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz);
	ALBEDO = mix(root_color.rgb, tip_color.rgb, UV.y) * tone;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
