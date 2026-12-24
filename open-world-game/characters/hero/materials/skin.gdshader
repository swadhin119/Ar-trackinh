shader_type spatial;
// Skin: photo colour, large relief from the photo, tiling pores for close-ups,
// and subsurface scattering so light bleeds softly through it (Forward+ only).

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D pores_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.6;
uniform float pores_strength : hint_range(0.0, 2.0) = 0.35;
uniform float pores_tiling = 36.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.52;
uniform float scattering : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	ALBEDO = texture(albedo_map, UV).rgb * tint.rgb;
	vec2 relief = (texture(normal_map, UV).xy - 0.5) * normal_strength;
	vec2 pores = (texture(pores_map, UV * pores_tiling).xy - 0.5) * pores_strength;
	NORMAL_MAP = vec3(relief + pores + 0.5, 1.0);
	// Pores break up the highlight.
	ROUGHNESS = clamp(roughness + length(pores) * 0.6, 0.0, 1.0);
	SPECULAR = 0.42;
	SSS_STRENGTH = scattering;
}
