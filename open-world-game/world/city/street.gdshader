shader_type spatial;
render_mode specular_disabled;
// Streets and pavements: one picture of a crossing, repeated for every block, with the coloured
// light of the signs (worked out by tools/build_city.py) and its reflection in the puddles.

#include "res://world/color_space.gdshaderinc"
#include "res://world/mirror.gdshaderinc"

uniform sampler2D street : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D light_map : source_color, filter_linear, repeat_disable;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 area = vec4(-126.0, -352.0, 312.0, 192.0);  // x, z, width, depth
uniform float night = 0.0;
uniform vec3 haze = vec3(0.5, 0.3, 0.8);

varying highp vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 ground = texture(street, UV);
	vec2 spot = (world.xz - area.xy) / area.zw;
	float inside = smoothstep(1.12, 1.0, spot.y);  // the street before the bridge is not in the picture
	vec3 neon = texture(light_map, spot).rgb * inside;
	float away = length(VERTEX);
	vec3 color = ground.rgb * encode(vec3(0.62));
	if (away < 30.0) {
		color *= mix(vec3(1.0), texture(grain, world.xz * 0.6).ggg * encode(vec3(7.0)), smoothstep(30.0, 8.0, away) * 0.7);
	}
	ALBEDO = color;
	vec3 look = world - CAMERA_POSITION_WORLD;
	float flat_view = 1.0 - clamp(-normalize(look).y, 0.0, 1.0);
	float mirror = ground.a * (0.12 + 0.88 * flat_view * flat_view * flat_view);
	// What a puddle mirrors stands farther away, in the direction one looks.
	vec2 ahead = normalize(look.xz) / area.zw;
	vec3 lights = texture(light_map, spot + ahead * 3.5).rgb * 0.6 + texture(light_map, spot + ahead * 8.0).rgb * 0.4;
	float power = mix(0.55, 1.0, night);
	lights *= inside;
	vec3 above = haze * 0.14;
	if (mirror_power > 0.0 && mirror > 0.03) {  // the towers themselves
		above = mirrored(normalize(look) * vec3(1.0, -1.0, 1.0), mix(2.5, 0.0, ground.a)) * mix(0.35, 0.8, mirror_night);
	}
	EMISSION = color * neon * encode(vec3(1.8 * power)) + mirror * (lights * encode(vec3(0.55 * power)) + above);
	ROUGHNESS = 1.0;
}
