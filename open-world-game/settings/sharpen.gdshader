shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The world is drawn with fewer pixels than the screen has and then enlarged, which makes it soft. This finds the edges
// again, like the spatial upscalers of large games: it compares every pixel with its neighbours in the small
// picture, sharpens across edges but not along them, and never beyond what is there, so nothing gets a halo.

uniform sampler2D picture : hint_screen_texture, filter_linear, repeat_disable;
uniform float small = 0.7;     // lines drawn per line of the screen
uniform float amount = 0.8;

float brightness(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}

void fragment() {
	vec2 far = SCREEN_PIXEL_SIZE * clamp(0.72 / small, 0.8, 1.6);
	vec3 here = textureLod(picture, SCREEN_UV, 0.0).rgb;
	vec3 north = textureLod(picture, SCREEN_UV - vec2(0.0, far.y), 0.0).rgb;
	vec3 south = textureLod(picture, SCREEN_UV + vec2(0.0, far.y), 0.0).rgb;
	vec3 west = textureLod(picture, SCREEN_UV - vec2(far.x, 0.0), 0.0).rgb;
	vec3 east = textureLod(picture, SCREEN_UV + vec2(far.x, 0.0), 0.0).rgb;
	float l = brightness(here);
	float up = abs(brightness(north) + brightness(south) - 2.0 * l);
	float across = abs(brightness(west) + brightness(east) - 2.0 * l);
	float sum = up + across + 0.004;
	// Along an edge the neighbours are alike: take more of those across it.
	vec3 around = mix((north + south) * 0.5, (west + east) * 0.5, clamp(across / sum, 0.15, 0.85));
	vec3 low = min(here, min(min(north, south), min(west, east)));
	vec3 high = max(here, max(max(north, south), max(west, east)));
	// Little where there is nothing but noise, and little where the contrast is hard already.
	float span = brightness(high - low);
	float gain = amount * smoothstep(0.004, 0.03, span) * (1.0 - 0.55 * smoothstep(0.3, 0.8, span));
	COLOR = vec4(clamp(here + (here - around) * gain * 2.0, low, high), 1.0);
}
