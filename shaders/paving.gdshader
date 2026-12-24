shader_type spatial;
// Pavement slabs, kerbs' granite and roof felt: bumps and shade from one texture, tinted. UV in metres.
#include "res://shaders/colour.gdshaderinc"

uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.6, 0.58, 0.55);

void fragment() {
	vec3 s = texture(surface, UV / 2.4).rgb;
	vec3 n = texture(noise, UV / 17.0).rgb;
	float gum = smoothstep(0.1, 0.05, texture(noise, UV / 5.0).b);  // old chewing gum: the city's freckles
	ALBEDO = to_screen(to_light(tint) * (0.35 + 1.05 * s.b) * (0.78 + 0.44 * n.r) * (1.0 - 0.3 * gum));
	NORMAL_MAP = vec3(s.rg, 1.0);
	NORMAL_MAP_DEPTH = 0.8;
	ROUGHNESS = 0.82 - 0.15 * n.g;
	SPECULAR = 0.35;
}
