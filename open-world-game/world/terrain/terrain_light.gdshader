shader_type spatial;
render_mode world_vertex_coords, specular_disabled;
// The ground for weak phones, and for everybody's far ground: one baked picture of the whole
// world, sharpened near the camera by a detail texture and by freshly drawn road lines.

#include "res://world/terrain/ground.gdshaderinc"

uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap, repeat_enable;

void fragment() {
	vec2 map_uv = (world.xz + 512.0) / 1024.0;
	vec4 baked = texture(ground_map, map_uv);
	vec3 color = baked.rgb;
	float away = length(VERTEX);
	if (away < 90.0) {
		float road = texture(road_distance, map_uv).r;
		float px = clamp(fwidth(road), 0.01, 1.0);
		float near = smoothstep(90.0, 50.0, away);
		vec3 detail = texture(grass, world.xz * 0.4).ggg * encode(vec3(14.68));
		if (abs(road) < 5.4) {
			vec4 mask = texture(road_mask, map_uv);
			float paved = smoothstep(3.6 + px, 3.6 - px, abs(road));
			vec3 tar = road_paint(texture(asphalt, world.xz * 0.3).rgb, road, mask, px, 0.8);
			// The picture is too coarse for the edge of the road: asphalt and lines run into the verge.
			color = mix(color, mix(encode(vec3(0.085, 0.049, 0.021)), color, smoothstep(4.3, 5.4, abs(road))), near);
			color = mix(color, mix(color * detail, tar, paved), near);
		} else {
			color *= mix(vec3(1.0), detail, near * 0.75);
		}
	}
	ALBEDO = color * ground_shade(baked.a, away);
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(texture(normals, map_uv).xyz * 2.0 - 1.0, 0.0)).xyz);
}
