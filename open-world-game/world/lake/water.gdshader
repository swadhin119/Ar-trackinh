shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, shadows_disabled, ambient_light_disabled;
// Water without reading the screen, so that phones can afford it: depth comes from the height map,
// reflections from the sky.

#include "res://world/color_space.gdshaderinc"

uniform highp sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float level;
// Where the height map begins, and metres between its points.
uniform highp vec2 corner = vec2(-512.0);
uniform float cell = 2.0;
// 1 for the sea: it goes on where the height map ends.
uniform float open = 0.0;
// Set by DayNight.
uniform vec3 sky_top : source_color = vec3(0.15, 0.33, 0.65);
uniform vec3 sky_horizon : source_color = vec3(0.66, 0.76, 0.85);
uniform vec3 ambient : source_color = vec3(0.64, 0.73, 0.86);

varying highp vec3 world;

// The height map cannot be filtered on every phone, so mix by hand.
float bed(highp vec2 p) {
	if (open > 0.5) {
		if (p.x < 514.0 || p.x > 3582.0 || p.y > 3070.0) {
			return -20.0;
		}
	}
	highp vec2 g = (p - corner) / cell;
	ivec2 i = ivec2(floor(g));
	vec2 f = fract(g);
	return mix(mix(texelFetch(heights, i, 0).r, texelFetch(heights, i + ivec2(1, 0), 0).r, f.x),
			mix(texelFetch(heights, i + ivec2(0, 1), 0).r, texelFetch(heights, i + ivec2(1, 1), 0).r, f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float waves(vec2 p) {
	return texture(noise, p * 0.045 + TIME * vec2(0.011, 0.006)).r + texture(noise, p.yx * 0.11 - TIME * vec2(0.016, 0.012)).r * 0.6;
}

void fragment() {
	float depth = level - bed(world.xz);
	if (depth < 0.0) {
		discard;
	}
	float away = length(VERTEX);
	float step_size = 0.12 + away * 0.004;
	float here = waves(world.xz);
	vec2 slope = vec2(waves(world.xz + vec2(step_size, 0.0)) - here, waves(world.xz + vec2(0.0, step_size)) - here) / step_size;
	vec3 n = normalize(vec3(-slope.x * 0.12, 1.0, -slope.y * 0.12));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float surf = 0.0;
	float deep = 1.0 - exp(-depth * 2.6);
	vec3 color = mix(vec3(0.10, 0.17, 0.13), vec3(0.012, 0.06, 0.075), deep);
	if (open > 0.5) {  // the sea: turquoise over the sand, then deep blue, and rows of surf
		color = mix(mix(vec3(0.13, 0.27, 0.22), vec3(0.015, 0.16, 0.2), smoothstep(0.0, 3.0, depth)), vec3(0.004, 0.035, 0.085), smoothstep(2.0, 11.0, depth));
		float row = sin(TIME * 0.55 + depth * 4.2 + here * 2.0);
		surf = smoothstep(0.75, 0.98, row) * smoothstep(1.5, 0.3, depth) * smoothstep(0.35, 0.9, here);
	}
	float foam = smoothstep(0.16, 0.02, depth + (here - 0.8) * 0.12) * smoothstep(0.55, 0.95, here + 0.25 * sin(TIME * 0.9 - depth * 30.0));
	foam = max(foam, surf);
	ALBEDO = encode(mix(color, vec3(0.7), foam * 0.7));
	ALPHA = clamp(mix(0.25, 0.9, deep) + fresnel * 0.5, 0.0, 1.0) * smoothstep(0.0, 0.04, depth);
	vec3 mirrored = reflect(-VIEW, NORMAL);
	float up = max((INV_VIEW_MATRIX * vec4(mirrored, 0.0)).y, 0.0);
	EMISSION = ALBEDO * ambient + mix(sky_horizon, sky_top, 1.0 - pow(1.0 - up, 3.5)) * encode(vec3(0.02 + 0.62 * fresnel));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	EMISSION *= 0.62;
#endif
	METALLIC = 0.0;
	SPECULAR = 0.9;
	ROUGHNESS = mix(0.05, 0.16, smoothstep(10.0, 150.0, away));
}
