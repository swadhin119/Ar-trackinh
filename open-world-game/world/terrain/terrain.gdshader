shader_type spatial;
render_mode world_vertex_coords;
// Grass, rock, snow, dirt and the asphalt road, painted by slope, height and the road mask.

uniform highp sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D normals : filter_linear_mipmap, repeat_disable;
uniform sampler2D road_distance : filter_linear, repeat_disable;
uniform sampler2D road_mask : filter_linear, repeat_disable;
uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap, repeat_enable;
uniform float snow_height = 175.0;

varying highp vec3 world;

void vertex() {
	float skirt = VERTEX.y;
	VERTEX.y = texelFetch(heights, ivec2(round((VERTEX.xz + 512.0) / 2.0)), 0).r + skirt * 5.0;
	NORMAL = vec3(0.0, 1.0, 0.0);
	world = VERTEX;
}

void fragment() {
	vec2 map_uv = (world.xz + 512.0) / 1024.0;
	vec3 n = normalize(texture(normals, map_uv).xyz * 2.0 - 1.0);
	vec4 mask = texture(road_mask, map_uv);
	vec2 dx = dFdx(world.xz);
	vec2 dz = dFdy(world.xz);
	float dy_x = dFdx(world.y);
	float dy_y = dFdy(world.y);
	float broad = texture(rock, world.xz * 0.011).g * 2.2;  // slow variation, hides the tiling

	vec3 color = texture(grass, world.xz * 0.4).rgb;
	color = mix(color, texture(grass, world.xz * 0.047).rgb, 0.4);
	color *= mix(vec3(1.0, 0.95, 0.75), vec3(0.8, 1.0, 0.8), clamp(broad, 0.0, 1.0)) * (0.75 + 0.35 * broad);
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
		stone = mix(stone, vec3(0.20, 0.18, 0.155), smoothstep(60.0, 260.0, length(VERTEX)) * 0.85);  // hides the tiling
		stone *= mix(textureGrad(rock, uz * 0.17, gz1 * 0.17, gz2 * 0.17).rgb, textureGrad(rock, ux * 0.17, gx1 * 0.17, gx2 * 0.17).rgb, side) * 2.6;
		vec2 bump = mix(textureGrad(rock_normal, uz, gz1, gz2).xy, textureGrad(rock_normal, ux, gx1, gx2).xy, side) * 2.0 - 1.0;
		n = normalize(n + rocky * 0.7 * mix(vec3(bump.x, bump.y, 0.0), vec3(0.0, bump.y, bump.x), side));
		color = mix(color, stone, rocky);
		rough = mix(rough, 0.9, rocky);
	}
	color = mix(color, vec3(0.86, 0.89, 0.94), snow);

	float side_of_road = texture(road_distance, map_uv).r;
	float away = abs(side_of_road);
	float shoulder = max(mask.a, smoothstep(5.2, 3.9, away + (broad - 0.8)));
	if (shoulder > 0.0) {
		color = mix(color, textureGrad(dirt, world.xz * 0.35, dx * 0.35, dz * 0.35).rgb * (0.7 + 0.4 * broad), shoulder * 0.92);
	}
	float px = clamp(fwidth(side_of_road), 0.01, 1.0);
	if (away < 4.2) {
		float paved = smoothstep(3.6 + px, 3.6 - px, away);
		vec3 tar = textureGrad(asphalt, world.xz * 0.3, dx * 0.3, dz * 0.3).rgb;
		tar *= 1.0 - 0.18 * smoothstep(0.5, 0.0, abs(abs(away - 1.7) - 0.75));  // tyre tracks
		float along = atan(mask.b - 0.5, mask.g - 0.5) / 6.2832 + 0.5;
		float dash = smoothstep(0.08 + px, 0.08 - px * 0.5, away) * smoothstep(0.0, 0.02, along) * smoothstep(0.42, 0.40, along);
		float edge = smoothstep(0.06 + px, 0.06 - px * 0.5, abs(away - 3.3));
		float paint = clamp(max(dash, edge), 0.0, 1.0) * (0.55 + 0.4 * texture(asphalt, world.xz * 0.9).g * 5.0);
		tar = mix(tar, vec3(0.62, 0.61, 0.57), clamp(paint, 0.0, 0.9));
		color = mix(color, tar, paved);
		rough = mix(rough, 0.82, paved);
	}
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
