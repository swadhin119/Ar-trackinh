// The OpenGL renderer hands shaders gamma-encoded colours, the others linear ones.
// These make the same shader look the same in both.

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// A linear colour, or a factor to multiply a colour with, for the renderer in use.
vec3 encode(vec3 linear) { return pow(linear, vec3(0.4545)); }
// The linear value of a texture sample.
float decode(float value) { return pow(value, 2.2); }
#else
vec3 encode(vec3 linear) { return linear; }
float decode(float value) { return value; }
#endif
