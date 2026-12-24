shader_type spatial;
// Placeholder surface with a 1 m grid, to judge scale and speed until real terrain exists.

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float grid(vec2 p, float width) {
	vec2 fw = fwidth(p);
	vec2 d = abs(fract(p - 0.5) - 0.5);
	vec2 l = (1.0 - smoothstep(vec2(width), vec2(width) + fw * 1.5, d)) * clamp(0.5 / fw, 0.0, 1.0);
	return max(l.x, l.y);
}

void fragment() {
	vec3 n = abs(world_normal);
	vec2 p = n.y > 0.5 ? world_pos.xz : (n.x > 0.5 ? world_pos.zy : world_pos.xy);
	ALBEDO = mix(vec3(0.23, 0.235, 0.24), vec3(0.36), grid(p, 0.008));
	ROUGHNESS = 0.9;
}
