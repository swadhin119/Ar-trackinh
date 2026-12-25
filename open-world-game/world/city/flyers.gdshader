shader_type spatial;
render_mode specular_disabled;
// Flying cars between the towers. The graphics card moves them: each goes straight along its own
// line (its transform) and starts again at the beginning, small enough there not to be seen.

#include "res://world/color_space.gdshaderinc"

varying vec3 at;
varying flat vec3 paint;

void vertex() {
	float reach = INSTANCE_CUSTOM.z * 1000.0;
	float way = mod(TIME * (8.0 + 14.0 * INSTANCE_CUSTOM.x) + INSTANCE_CUSTOM.y * reach, reach) - reach * 0.5;
	at = VERTEX;
	paint = 0.5 + 0.5 * cos(6.2832 * (INSTANCE_CUSTOM.w + vec3(0.0, 0.33, 0.67)));
	VERTEX.xz *= VERTEX.y > 0.0 ? vec2(0.72, 0.5) : vec2(1.0);
	VERTEX *= smoothstep(0.0, 25.0, reach * 0.5 - abs(way));
	VERTEX.z += way;
	VERTEX.y += sin(TIME * 0.7 + INSTANCE_CUSTOM.y * 40.0) * 0.4;
}

void fragment() {
	vec3 body = encode(mix(vec3(0.03, 0.03, 0.06), paint * 0.12, 0.6));
	float below = step(at.y, -0.28);
	vec3 lamp = at.z > 2.25 ? vec3(1.0, 0.95, 0.85) : at.z < -2.25 ? vec3(1.0, 0.03, 0.08) : below * mix(paint, vec3(0.2, 0.9, 1.0), 0.4);
	ALBEDO = body;
	EMISSION = encode(lamp * 1.6);
	ROUGHNESS = 1.0;
}
