shader_type spatial;
// Fields, hills and verges: turf up close, meadow colours further off, bare earth where the noise (or the road's edge) wears it thin.
// Vertex colour red: how worn it is.
#include "res://shaders/colour.gdshaderinc"

uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz;
	vec3 blades = to_light(texture(grass, p / 3.0).rgb);
	vec3 wide = to_light(texture(grass, p / 19.0 + 0.3).rgb);  // the same turf far larger breaks up the tiling
	vec3 n = texture(noise, p / 190.0).rgb;
	float fine = texture(noise, p / 23.0).r;
	vec3 lush = mix(blades, wide, 0.35) * 1.5;
	vec3 meadow = mix(vec3(0.95, 1.05, 0.7), vec3(1.55, 1.25, 0.72), smoothstep(0.36, 0.66, n.r));
	vec3 c = lush * meadow * (0.75 + 0.5 * n.g);
	vec3 s = texture(surface, p / 2.4).rgb;
	vec3 earth = vec3(0.25, 0.185, 0.12) * (0.65 + 0.9 * s.b) * (0.8 + 0.4 * fine);
	float bare = smoothstep(0.42, 0.62, COLOR.r + 0.55 * (fine - 0.5) + 0.12 * (blades.g - 0.12));
	ALBEDO = to_screen(mix(c, earth, bare));
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
