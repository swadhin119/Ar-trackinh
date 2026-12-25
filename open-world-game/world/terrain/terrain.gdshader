shader_type spatial;
#ifdef BAKE
render_mode world_vertex_coords, unshaded, fog_disabled;
#else
render_mode world_vertex_coords;
#endif
// Grass, rock, snow, dirt and the asphalt road, painted by slope, height and the road mask.

#include "res://world/terrain/ground.gdshaderinc"

uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap, repeat_enable;
uniform float snow_height = 175.0;

void fragment() {
	vec2 map_uv = (world.xz + 512.0) / 1024.0;
	vec3 n = normalize(texture(normals, map_uv).xyz * 2.0 - 1.0);
	vec4 mask = texture(road_mask, map_uv);
	vec2 dx = dFdx(world.xz);
	vec2 dz = dFdy(world.xz);
	float dy_x = dFdx(world.y);
	float dy_y = dFdy(world.y);
	float broad = decode(texture(rock, world.xz * 0.011).g) * 2.2;  // slow variation, hides the tiling

	vec3 color = texture(grass, world.xz * 0.4).rgb;
	color = mix(color, texture(grass, world.xz * 0.047).rgb, 0.4);
	color *= encode(mix(vec3(1.0, 0.95, 0.75), vec3(0.8, 1.0, 0.8), clamp(broad, 0.0, 1.0)) * (0.75 + 0.35 * broad));
	float rough = 1.0;

	float rocky = smoothstep(0.86, 0.72, n.y + (broad - 0.8) * 0.12);
	float snow = smoothstep(snow_height, snow_height + 45.0, world.y + broad * 25.0) * smoothstep(0.45, 0.7, n.y);
	if (rocky > 0.0) {
		// Seen from the side that the slope faces, so that the texture does not stretch.
		vec3 w = pow(abs(n), vec3(5.0));
		float side = w.x / (w.x + w.z + 0.0001);
		vec2 ux = world.zy * 0.13;
		vec2 uz = world.xy * 0.13;
		vec2 gx1 = vec2(dx.y, dy_x) * 0.13;
		vec2 gx2 = vec2(dz.y, dy_y) * 0.13;
		vec2 gz1 = vec2(dx.x, dy_x) * 0.13;
		vec2 gz2 = vec2(dz.x, dy_y) * 0.13;
		vec3 stone = mix(textureGrad(rock, uz, gz1, gz2).rgb, textureGrad(rock, ux, gx1, gx2).rgb, side);
		stone = mix(stone, encode(vec3(0.20, 0.18, 0.155)), smoothstep(60.0, 260.0, length(VERTEX)) * 0.85);  // hides the tiling
		stone *= mix(textureGrad(rock, uz * 0.17, gz1 * 0.17, gz2 * 0.17).rgb, textureGrad(rock, ux * 0.17, gx1 * 0.17, gx2 * 0.17).rgb, side) * encode(vec3(2.6));
		vec2 bump = mix(textureGrad(rock_normal, uz, gz1, gz2).xy, textureGrad(rock_normal, ux, gx1, gx2).xy, side) * 2.0 - 1.0;
		n = normalize(n + rocky * 0.7 * mix(vec3(bump.x, bump.y, 0.0), vec3(0.0, bump.y, bump.x), side));
		color = mix(color, stone, rocky);
		rough = mix(rough, 0.9, rocky);
	}
	color = mix(color, encode(vec3(0.86, 0.89, 0.94)), snow);
	vec2 on_scan = abs(world.xz - vec2(-395.0, 162.0)) - vec2(105.0, 109.0);  // the scanned mountain keeps its own colours
	float scanned = smoothstep(0.0, -30.0, max(on_scan.x, on_scan.y));
	if (scanned > 0.0) {
		color = mix(color, textureLod(ground_map, map_uv, 0.0).rgb * mix(vec3(1.0), color / max(texture(ground_map, map_uv).rgb, vec3(0.05)), 0.25), scanned * 0.9);
	}

	float side_of_road = texture(road_distance, map_uv).r;
	float away = abs(side_of_road);
	float shoulder = max(mask.a, smoothstep(5.2, 3.9, away + (broad - 0.8)));
	if (shoulder > 0.0) {
		color = mix(color, textureGrad(dirt, world.xz * 0.35, dx * 0.35, dz * 0.35).rgb * encode(vec3(0.7 + 0.4 * broad)), shoulder * 0.92);
	}
	float px = clamp(fwidth(side_of_road), 0.01, 1.0);
	if (away < 4.2) {
		float paved = smoothstep(3.6 + px, 3.6 - px, away);
		vec3 tar = textureGrad(asphalt, world.xz * 0.3, dx * 0.3, dz * 0.3).rgb;
		tar = road_paint(tar, side_of_road, mask, px, 0.55 + 0.4 * decode(texture(asphalt, world.xz * 0.9).g) * 5.0);
		color = mix(color, tar, paved);
		rough = mix(rough, 0.82, paved);
	}
#ifndef BAKE
	// Takes on the colour of the baked picture before the light shader takes over.
	vec4 baked = texture(ground_map, map_uv);
	float distance = length(VERTEX);
	color = mix(color, baked.rgb, smoothstep(50.0, 110.0, distance)) * ground_shade(baked.a, distance);
#endif
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
