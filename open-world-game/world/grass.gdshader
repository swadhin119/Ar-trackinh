shader_type spatial;
render_mode cull_disabled;
// Grass blades: colour by height, gentle wind, lit like the ground they stand on.

uniform vec4 root_color : source_color = vec4(0.10, 0.15, 0.04, 1.0);
uniform vec4 tip_color : source_color = vec4(0.36, 0.44, 0.16, 1.0);

varying float tone;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sway = sin(TIME * 1.7 + origin.x * 0.6 + origin.z * 0.4) + 0.5 * sin(TIME * 3.1 + origin.x * 2.0);
	VERTEX.x += sway * 0.035 * UV.y * UV.y;
	tone = 0.8 + 0.4 * fract(sin(dot(origin.xz, vec2(12.9, 78.2))) * 43758.5);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = mix(root_color.rgb, tip_color.rgb, UV.y) * tone;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
