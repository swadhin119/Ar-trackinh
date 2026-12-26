shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;
#include "res://world/color_space.gdshaderinc"
// Far trees: one of four baked views on an upright quad that turns towards the camera.

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normals : filter_linear_mipmap, repeat_disable;
uniform float near_distance = 45.0;
// Makes the leaves of a wood deeper than those of the open country.
uniform vec3 depth = vec3(1.0);
uniform float variety = 0.0;
// Width and height of the baked square in metres; it starts 0.3 m under the ground.
uniform vec4 sizes = vec4(12.4);  // per kind
uniform float rows = 2.0;

varying flat vec3 right;
varying flat vec3 back;
varying flat float gone;
varying flat vec3 tint;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 to_camera = CAMERA_POSITION_WORLD - origin;
	float distance = length(to_camera);
	back = normalize(vec3(to_camera.x, 0.0, to_camera.z) + vec3(0.0001, 0.0, 0.0));
	right = vec3(back.z, 0.0, -back.x);
	gone = (near_distance - distance) / 5.0 + 1.0;
	float view = mod(round((atan(back.x, back.z) - INSTANCE_CUSTOM.y) / 1.5707963), 4.0);
	// Collapses to nothing while the real model stands there.
	float shown = gone >= 1.0 ? 0.0 : 1.0;
	VERTEX = origin + shown * size * sizes[int(INSTANCE_CUSTOM.x + 0.5)] * ((UV.x - 0.5) * right + (1.0 - UV.y) * vec3(0.0, 1.0, 0.0))
			- vec3(0.0, 0.3 * size, 0.0);
	UV = (vec2(view, INSTANCE_CUSTOM.x) + mix(vec2(0.004), vec2(0.996), UV)) * vec2(0.25, 1.0 / rows);
	tint = encode(mix(vec3(0.46, 0.66, 0.56), vec3(0.98, 0.92, 0.66), INSTANCE_CUSTOM.z) * mix(depth, vec3(1.0), variety * INSTANCE_CUSTOM.z * INSTANCE_CUSTOM.z));
}

void fragment() {
	vec4 leaf = texture(albedo, UV);
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (leaf.a < 0.35 || noise < gone) {
		discard;
	}
	vec3 n = texture(normals, UV).xyz * 2.0 - 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n.x * right + vec3(0.0, n.y, 0.0) + n.z * back, 0.0)).xyz);
	ALBEDO = leaf.rgb * tint;
	BACKLIGHT = leaf.rgb * encode(vec3(0.06));
	ROUGHNESS = 0.9;
}
