shader_type canvas_item;
// The world from above: the baked picture of the ground with the road drawn crisply over it.

uniform sampler2D ground : filter_linear_mipmap;
uniform sampler2D road_distance : filter_linear;
uniform vec2 center;       // metres
uniform float turn;        // radians
uniform float reach = 90.0; // metres from the middle to the edge
uniform highp sampler2D heights : filter_nearest, repeat_disable;
uniform vec4 lake;         // x, z, reach, water level
uniform float river = -7.0; // water level
uniform bool is_round = true;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float s = sin(-turn);
	float c = cos(-turn);
	vec2 place = center + vec2(p.x * c - p.y * s, p.x * s + p.y * c) * reach;
	vec2 uv = (place + 512.0) / 1024.0;
	float px = fwidth(p.x) * reach;
	vec4 baked = texture(ground, uv);
	vec3 color = mix(baked.rgb * mix(0.6, 1.0, baked.a) * 1.5, vec3(0.5), 0.12);
	vec2 off = abs(place - lake.xy);
	bool in_lake = max(off.x, off.y) < lake.z;
	if (in_lake || place.y < -20.0 && place.y > -200.0) {
		vec2 g = (place + 512.0) / 2.0;
		ivec2 i = ivec2(floor(g));
		vec2 f = fract(g);
		float bed = mix(mix(texelFetch(heights, i, 0).r, texelFetch(heights, i + ivec2(1, 0), 0).r, f.x),
				mix(texelFetch(heights, i + ivec2(0, 1), 0).r, texelFetch(heights, i + ivec2(1, 1), 0).r, f.x), f.y);
		color = mix(color, vec3(0.2, 0.45, 0.62), smoothstep(0.0, 0.15, (in_lake ? lake.w : river) - bed));
	}
	float away = abs(texture(road_distance, uv).r);
	float width = max(3.6, px * 2.2);
	color = mix(color, vec3(0.12), smoothstep(width + 1.2 * px, width, away - 1.4 * px));
	color = mix(color, vec3(0.86, 0.85, 0.8), smoothstep(width + 0.5 * px, width - 0.5 * px, away));
	// The city: AREA, BLOCK and CROSSING in world/city/city.gd.
	vec2 city = abs(place - vec2(30.0, -256.0)) - vec2(156.0, 96.0);
	vec2 avenue = abs(place - vec2(56.0, -69.0)) - vec2(8.0, 92.0);
	if (max(city.x, city.y) < 0.0 || max(avenue.x, avenue.y) < 0.0 && away > width) {
		vec2 street = abs(fract((place - vec2(56.0, -170.0)) / 52.0 + 0.5) - 0.5) * 52.0;
		float edge = max(city.x, city.y) < 0.0 ? min(street.x, street.y) : street.x;
		color = mix(vec3(0.78, 0.74, 0.86), vec3(0.24, 0.14, 0.42), smoothstep(width - 0.5 * px, width + 0.5 * px, edge));
		color = mix(color, vec3(1.0, 0.2, 0.7), smoothstep(px * 1.5, 0.0, abs(edge - 8.0 - px)) * 0.8);
	}
	// The military base: AREA in world/base/base.gd.
	vec2 yard = abs(place - vec2(375.5, 163.0)) - vec2(51.0);
	float wall = max(yard.x, yard.y);
	color = mix(color, vec3(0.52, 0.55, 0.42), smoothstep(px, 0.0, wall));
	color = mix(color, vec3(0.25, 0.3, 0.15), smoothstep(px * 2.0, px, abs(wall)));
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		color = vec3(0.13, 0.15, 0.17);
	}
	float alpha = 1.0;
	if (is_round) {
		float r = length(p);
		float edge = fwidth(r);
		color = mix(color, vec3(0.05, 0.06, 0.07), smoothstep(0.94 - edge, 0.94, r));
		alpha = smoothstep(1.0, 1.0 - edge * 1.5, r);
	}
	COLOR = vec4(color, alpha);
}
