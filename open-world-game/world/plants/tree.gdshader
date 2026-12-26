shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://world/color_space.gdshaderinc"
// Leaves, needles and bark of near trees. Fades out where the flat pictures take over.

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool cutout = true;
uniform float near_distance = 45.0;
// Makes the leaves of a wood deeper than those of the open country.
uniform vec3 depth = vec3(1.0);
uniform float variety = 0.0;
uniform float translucency = 0.18;

varying vec3 shade;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = dot(origin.xz, vec2(0.31, 0.47));
	float gust = sin(TIME * 1.1 + phase) + 0.4 * sin(TIME * 2.7 + phase * 3.0 + VERTEX.y);
	float flutter = sin(TIME * 5.0 + COLOR.b * 40.0) * 0.03;
	VERTEX.xz += COLOR.g * (gust * 0.05 + flutter);
	shade = encode(COLOR.r * mix(vec3(0.46, 0.66, 0.56), vec3(0.98, 0.92, 0.66), INSTANCE_CUSTOM.z) * mix(depth, vec3(1.0), variety * INSTANCE_CUSTOM.z * INSTANCE_CUSTOM.z));
}

void fragment() {
	vec4 leaf = texture(albedo, UV);
	float distance = length(VERTEX);
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	// The sun, for which the shadows are drawn, sees in parallel and is always far away.
	bool is_sun = PROJECTION_MATRIX[3][3] > 0.5;
	if ((!is_sun && noise < (distance - near_distance) / 5.0) || (cutout && leaf.a < 0.4)) {
		discard;
	}
	// The normals point out of the crown on both sides of a leaf.
	if (cutout && !FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	NORMAL = normalize(NORMAL);
	ALBEDO = leaf.rgb * (cutout ? shade : vec3(shade.r));
	AO = shade.g;
	AO_LIGHT_AFFECT = 0.3;
	if (cutout) {
		BACKLIGHT = leaf.rgb * encode(vec3(translucency));
	}
	ROUGHNESS = 0.8;
}
