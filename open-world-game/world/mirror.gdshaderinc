// What windows and wet streets of a city mirror: the sky as it is now, and before it the skyline
// of that city, a small round picture taken once by tools/bake_skylines.gd (left by day, right at
// night; the middle is straight up, the rim the horizon; alpha: 0 where the sky is seen). One look into that picture is all it costs.

// Set by DayNight and, for the power (0: no reflections at all), by the graphics settings.
global uniform vec4 mirror_top : source_color;
global uniform vec4 mirror_horizon : source_color;
global uniform float mirror_night;
global uniform float mirror_light;
global uniform float mirror_power;

uniform sampler2D skyline : source_color, filter_linear_mipmap, repeat_disable;

vec3 mirrored(vec3 towards, float blur) {
	float up = clamp(towards.y, 0.0, 1.0);
	vec2 at = towards.xz * (0.485 / (1.0 + up)) + 0.5;
	at.x = at.x * 0.5 + step(0.5, mirror_night) * 0.5;
	vec4 houses = textureLod(skyline, at, blur);
	vec3 sky = mix(mirror_horizon.rgb, mirror_top.rgb, sqrt(up));
	return mix(sky, houses.rgb * mirror_light, houses.a);
}
