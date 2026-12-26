shader_type spatial;
render_mode world_vertex_coords, specular_disabled;
// The ground beyond the tunnel: one baked picture of it all, sharpened near the camera by detail
// textures and by freshly drawn road lines. Made cheap enough for weak phones, used by all.

#include "res://world/color_space.gdshaderinc"
#include "res://world/mirror.gdshaderinc"

const vec2 CORNER = vec2(512.0, -1024.0);
const vec2 SIZE = vec2(3072.0, 4096.0);
const float STEP = 4.0;

uniform highp sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D normals : filter_linear_mipmap, repeat_disable;
// Metres to the middle of a road; r: always positive, g: signed and only up to 2, for the line there.
uniform sampler2D road_distance : filter_linear, repeat_disable;
// Alpha: 1 on stone and concrete, 0 on soft ground.
uniform sampler2D ground_map : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform float shadow_distance = 45.0;
// The hill above the tunnel has its own heights.
uniform bool is_lifted = true;

varying highp vec3 world;
// The two cities, whose streets are still wet of the last rain: x, z of two corners.
const vec4 SAGAR = vec4(1552.0, 1957.0, 2089.0, 2324.0);
const vec4 MADRID = vec4(740.0, -760.0, 1590.0, -190.0);

varying float wet;
varying vec4 shade;  // of the jungle; alpha: how far within it

void vertex() {
	if (is_lifted) {
		float skirt = VERTEX.y;
		VERTEX.y = texelFetch(heights, ivec2(round((VERTEX.xz - CORNER) / STEP)), 0).r + skirt * 8.0;
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
	world = VERTEX;
	vec2 within = min(world.xz - vec2(2050.0, 262.0), vec2(3450.0, 952.0) - world.xz);
	float litter = 0.5 + 0.25 * sin(world.x * 0.19 + 2.0 * sin(world.z * 0.11)) + 0.25 * sin(world.z * 0.23 + 1.7 * sin(world.x * 0.09));
	vec2 in_sagar = min(world.xz - SAGAR.xy, SAGAR.zw - world.xz);
	vec2 in_madrid = min(world.xz - MADRID.xy, MADRID.zw - world.xz);
	wet = clamp(max(min(in_sagar.x, in_sagar.y), min(in_madrid.x, in_madrid.y)) * 0.05 + 0.2, 0.0, 1.0);
	shade = vec4(encode(mix(vec3(0.42, 0.5, 0.36), vec3(0.75, 0.42, 0.42), litter * litter)), smoothstep(-15.0, 45.0, min(within.x, within.y)));
}

void fragment() {
	vec2 uv = (world.xz - CORNER) / SIZE;
	vec4 baked = texture(ground_map, uv);
	vec3 color = baked.rgb;
	float away = length(VERTEX);
	// The floor of the jungle lies in the shade and under old leaves.
	color *= mix(vec3(1.0), shade.rgb, shade.a * step(baked.a, 0.5) * step(max(baked.r, baked.b), baked.g));
	vec3 up = texture(normals, uv).xyz * 2.0 - 1.0;
	if (up.y < 0.86 && away < 320.0 && baked.a < 0.5) {  // bare rock: its picture from the side
		vec2 face = (abs(up.x) > abs(up.z) ? world.zy : world.xy) * 0.11;
		vec3 stone = texture(rock, face).ggg * encode(vec3(7.87));
		stone *= mix(vec3(1.0), texture(rock, face * 0.23).ggg * encode(vec3(7.87)), 0.6);
		color *= mix(vec3(1.0), stone, smoothstep(0.86, 0.74, up.y) * smoothstep(320.0, 160.0, away) * 0.85);
	}
	float shine = 0.0;
	if (away < 110.0) {
		vec2 road_place = texture(road_distance, uv).rg;
		float road = road_place.r;
		float px = clamp(fwidth(road), 0.01, 1.0);
		float near = smoothstep(110.0, 55.0, away);
		vec2 dx = dFdx(world.xz);
		vec2 dz = dFdy(world.xz);
		if (abs(road) < 4.0) {
			vec3 tar = textureGrad(asphalt, world.xz * 0.3, dx * 0.3, dz * 0.3).rgb;
			float side = abs(road);
			tar *= 1.0 - 0.12 * smoothstep(0.5, 0.0, abs(abs(side - 1.7) - 0.75));
			float yellow = smoothstep(0.06 + px, 0.06 - px * 0.5, abs(abs(road_place.g) - 0.13)) * step(side, 1.2);  // a double line
			float white = smoothstep(0.06 + px, 0.06 - px * 0.5, abs(side - 3.3));
			tar = mix(tar, encode(vec3(0.62, 0.40, 0.07)), clamp(yellow * 0.8, 0.0, 1.0));
			tar = mix(tar, encode(vec3(0.62, 0.61, 0.57)), clamp(white * 0.8, 0.0, 1.0));
			color = mix(color, tar, smoothstep(3.6 + px, 3.6 - px, side) * near);
			shine = wet;
		} else if (baked.a > 0.5) {
			color *= mix(vec3(1.0), textureGrad(asphalt, world.xz * 0.23, dx * 0.23, dz * 0.23).ggg * encode(vec3(48.0)), near * 0.6);
			shine = wet * 0.55 * step(away, 60.0);
			if (wet * mirror_power > 0.0 && away < 45.0) {  // the joints between the slabs of the pavements
				vec2 joint = abs(fract(world.xz / 1.2) - 0.5);
				color *= 1.0 - wet * 0.3 * smoothstep(45.0, 15.0, away) * smoothstep(0.47, 0.49, max(joint.x, joint.y));
			}
		} else {
			float green = clamp((baked.g - max(baked.r, baked.b)) * 12.0, 0.0, 1.0);
			vec3 blades = textureGrad(grass, world.xz * 0.4, dx * 0.4, dz * 0.4).ggg * encode(vec3(14.68));
			vec3 crumbs = textureGrad(dirt, world.xz * 0.3, dx * 0.3, dz * 0.3).ggg * encode(vec3(15.0));
			color *= mix(vec3(1.0), mix(crumbs, blades, green), near * 0.7);
		}
	}
	if (shine * mirror_power > 0.01) {
		vec3 from = normalize(world - CAMERA_POSITION_WORLD);
		float flat_view = 1.0 - clamp(-from.y, 0.0, 1.0);
		// Puddles lie in the hollows, the rest is only damp and mirrors dimly.
		float hollow = 0.5 + 0.25 * sin(world.x * 0.37 + 1.9 * sin(world.z * 0.29)) + 0.25 * sin(world.z * 0.43 + 1.6 * sin(world.x * 0.23 + 1.0));
		float puddle = smoothstep(0.6, 0.72, hollow) * step(0.7, up.y);
		float mirror = (0.05 + 0.95 * flat_view * flat_view * flat_view * flat_view) * mix(0.34 + 0.3 * mirror_night, 0.85, puddle) * shine * mirror_power * smoothstep(110.0, 70.0, away);
		color *= mix(vec3(1.0), encode(vec3(0.55)), puddle * shine) * (1.0 - mirror);
		if (mirror > 0.03) {
			EMISSION = mirrored(vec3(from.x, -from.y, from.z), mix(2.5, 0.0, puddle)) * mirror;
		}
	}
	ALBEDO = color;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
}
