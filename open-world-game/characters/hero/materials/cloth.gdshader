shader_type spatial;
// Clothes that can be dyed: the picture gives folds and seams, `top` and `bottom` the colours (alpha: how much).

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 top : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec4 bottom : source_color = vec4(1.0, 1.0, 1.0, 0.0);
// How bright the picture is on average, above and below.
uniform vec2 usual = vec2(0.1, 0.12);
// The first jacket has no second UV layer; its trousers lie in one corner of the picture.
uniform bool zone_by_place = false;

// 0: none, else as in HeroLook.PATTERNS.
uniform int pattern = 0;

varying float zone;
varying vec3 place;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Colour of the pattern at a place on the body (metres), alpha: how much of it covers the cloth.
vec4 drawn(vec3 p) {
	// Round the body, and from front to back on top of the arms.
	vec2 at = vec2(p.x + (p.z > 0.0 ? p.z : -p.z) * 0.6, p.y);
	if (pattern == 1) {
		return vec4(0.95, 0.95, 0.92, step(0.5, fract(at.y * 13.0)));
	} else if (pattern == 2) {
		float lines = step(0.5, fract(at.x * 12.0)) * 0.5 + step(0.5, fract(at.y * 12.0)) * 0.5;
		return vec4(mix(vec3(0.6, 0.03, 0.03), vec3(0.02), lines), 0.92);
	} else if (pattern == 3) {
		vec2 cell = fract(at * 15.0 + vec2(floor(at.y * 15.0) * 0.5, 0.0)) - 0.5;
		return vec4(1.0, 1.0, 1.0, step(length(cell), 0.24));
	} else if (pattern == 4) {
		return vec4(1.0, 0.55, 0.05, step(0.5, fract(at.y * 9.0 + abs(fract(at.x * 9.0) - 0.5))));
	} else if (pattern == 5) {
		float a = noise(at * 11.0);
		float b = noise(at * 13.0 + 7.0);
		return vec4(a > 0.6 ? vec3(0.03, 0.06, 0.02) : (b > 0.55 ? vec3(0.09, 0.05, 0.02) : vec3(0.1, 0.12, 0.05)), 1.0);
	} else if (pattern == 6) {
		vec2 cell = at * 22.0 + noise(at * 9.0) * 1.6;
		float ring = length(fract(cell) - 0.5) + noise(cell * 2.0) * 0.12;
		return vec4(ring < 0.22 ? vec3(0.32, 0.14, 0.03) : (ring < 0.4 ? vec3(0.02, 0.012, 0.01) : vec3(0.62, 0.34, 0.1)), 1.0);
	} else if (pattern == 7) {
		float high = 1.12 + noise(vec2(at.x * 14.0, at.y * 3.0)) * 0.22;
		float heat = clamp((high - p.y) * 7.0, 0.0, 1.0);
		return vec4(mix(vec3(0.7, 0.02, 0.0), vec3(1.0, 0.62, 0.05), heat), step(0.01, heat));
	} else if (pattern == 8) {
		return vec4(p.y > 1.28 ? vec3(1.0, 0.27, 0.03) : (p.y > 1.13 ? vec3(0.95) : vec3(0.02, 0.28, 0.04)), 1.0);
	} else if (pattern == 9) {
		float cloud = noise(at * 7.0) * 0.6 + noise(at * 17.0) * 0.4;
		float star = step(0.986, hash(floor(at * 170.0)));
		return vec4(mix(vec3(0.01, 0.005, 0.05), vec3(0.3, 0.03, 0.42), smoothstep(0.4, 0.8, cloud)) + vec3(0.0, 0.1, 0.25) * smoothstep(0.6, 0.9, noise(at * 5.0 + 3.0)) + star, 1.0);
	}
	return vec4(1.0, 0.6, 0.12, 1.0);
}

void vertex() {
	zone = UV2.x;
	place = CUSTOM0.xyz;
}

void fragment() {
	vec3 cloth = texture(albedo_map, UV).rgb;
	float low = zone_by_place ? step(0.55, UV.y) * step(UV.x, 0.605) : step(0.5, zone);
	vec4 dye = mix(top, bottom, low);
	float light = dot(cloth, vec3(0.3, 0.59, 0.11)) / mix(usual.x, usual.y, low);
	ALBEDO = mix(cloth, clamp(dye.rgb * mix(1.0, light, 0.75), 0.0, 1.0), dye.a);
	NORMAL_MAP = texture(normal_map, UV).xyz;
	if (pattern > 0 && low < 0.5) {
		vec4 print_ = drawn(place);
		ALBEDO = mix(ALBEDO, print_.rgb * mix(1.0, clamp(light, 0.4, 1.8), 0.6), print_.a);
	}
	ROUGHNESS = pattern == 10 && low < 0.5 ? 0.3 : 0.85;
	METALLIC = pattern == 10 && low < 0.5 ? 0.7 : 0.0;
	SPECULAR = 0.35;
}
