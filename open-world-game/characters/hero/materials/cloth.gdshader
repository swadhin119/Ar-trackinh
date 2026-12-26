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

varying float zone;

void vertex() {
	zone = UV2.x;
}

void fragment() {
	vec3 cloth = texture(albedo_map, UV).rgb;
	float low = zone_by_place ? step(0.55, UV.y) * step(UV.x, 0.605) : step(0.5, zone);
	vec4 dye = mix(top, bottom, low);
	float light = dot(cloth, vec3(0.3, 0.59, 0.11)) / mix(usual.x, usual.y, low);
	ALBEDO = mix(cloth, clamp(dye.rgb * mix(1.0, light, 0.75), 0.0, 1.0), dye.a);
	NORMAL_MAP = texture(normal_map, UV).xyz;
	ROUGHNESS = 0.85;
	SPECULAR = 0.35;
}
