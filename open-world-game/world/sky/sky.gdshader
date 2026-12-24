shader_type sky;
// Gradient sky with drifting clouds, sun, moon and stars. DayNight sets the colours.

uniform vec3 top_color : source_color = vec3(0.16, 0.33, 0.62);
uniform vec3 horizon_color : source_color = vec3(0.68, 0.76, 0.82);
uniform vec3 glow_color : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 cloud_color : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.6, 0.65, 0.72);
uniform vec3 sun = vec3(0.0, 1.0, 0.0);
uniform vec3 moon = vec3(0.0, -1.0, 0.0);
uniform float stars : hint_range(0.0, 1.0) = 0.0;
uniform vec2 drift = vec2(0.0);
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;

void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 color = mix(horizon_color, top_color, 1.0 - pow(1.0 - up, 3.5));
	float to_sun = max(dot(EYEDIR, sun), 0.0);
	color += glow_color * (0.35 * pow(to_sun, 6.0) * (1.0 - up) + 0.5 * pow(to_sun, 180.0));
	if (!AT_CUBEMAP_PASS) {
		float cover = 0.0;
		vec3 lit = vec3(0.0);
		if (EYEDIR.y > 0.02) {
			vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.12) * 0.09;
			float d = texture(clouds, uv + drift).r * 0.68 + texture(clouds, uv * 3.1 - drift * 1.7).r * 0.32;
			float toward = texture(clouds, uv + drift + sun.xz * 0.012).r;
			cover = smoothstep(0.5, 0.72, d) * smoothstep(0.02, 0.22, EYEDIR.y) * 0.92;
			lit = mix(cloud_color, cloud_shade, clamp((d - 0.5) * 2.2 + (toward - 0.5) * 1.2, 0.0, 1.0));
			lit += glow_color * pow(to_sun, 10.0) * 0.4;
		}
		if (stars > 0.0) {
			vec3 cell = floor(EYEDIR * 190.0);
			float seed = fract(sin(dot(cell, vec3(12.99, 78.23, 37.72))) * 43758.55);
			vec3 inside = fract(EYEDIR * 190.0) - 0.5;
			float dot_size = smoothstep(0.42, 0.05, length(inside));
			color += stars * dot_size * step(0.994, seed) * (0.35 + 1.6 * fract(seed * 7919.0)) * smoothstep(0.0, 0.25, up);
			float to_moon = dot(EYEDIR, moon);
			vec3 side = normalize(cross(moon, vec3(0.0, 1.0, 0.01)));
			vec2 face = vec2(dot(EYEDIR, side), dot(EYEDIR, cross(side, moon))) / 0.026;
			float disc = smoothstep(1.0, 0.94, length(face)) * step(0.0, to_moon);
			float craters = 0.65 + 0.6 * texture(clouds, face * 0.09 + 0.3).r;
			color = mix(color, vec3(0.95, 0.96, 0.9) * craters * 1.5, disc * stars);
			color += vec3(0.25, 0.3, 0.4) * pow(max(to_moon, 0.0), 220.0) * 0.4 * stars;
		}
		color += glow_color * smoothstep(0.99965, 0.9998, dot(EYEDIR, sun)) * 12.0 * smoothstep(-0.02, 0.01, EYEDIR.y);
		color = mix(color, lit, cover);
	}
	COLOR = mix(color, horizon_color * 0.55, smoothstep(0.0, -0.25, EYEDIR.y));
}
