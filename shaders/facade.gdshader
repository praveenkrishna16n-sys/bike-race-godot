shader_type spatial;
// Walls of windows. The glass (clear parts of the picture) mirrors the sky by day; after dark some rooms light up.
#include "res://shaders/colour.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_enable;  // bumps (rg), roughness (b)
uniform float panes = 4.0;    // windows across one repeat
uniform float night = 0.0;    // share of rooms lit
varying flat float seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	seed = hash(floor(MODEL_MATRIX[3].xz));
}

void fragment() {
	vec4 c = texture(picture, UV);
	c.rgb = to_light(c.rgb);
	vec3 s = texture(surface, UV).rgb;
	float glass = clamp((1.0 - c.a) / 0.7, 0.0, 1.0);
	vec3 tint = mix(vec3(0.86, 0.84, 0.82), vec3(1.1, 1.08, 1.04), seed) * mix(vec3(1.0), vec3(1.04, 1.0, 0.93), fract(seed * 7.0));  // no two walls quite alike
	ALBEDO = to_screen(c.rgb * mix(tint, vec3(0.8), glass));
	NORMAL_MAP = vec3(s.rg, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(s.b, 0.07, glass);
	METALLIC = 0.45 * glass;
	SPECULAR = mix(0.35, 0.9, glass);
	vec2 room = floor(vec2(UV.x * panes, UV.y * 4.0));
	float r = hash(room + seed * 91.0);
	vec3 bulb = mix(vec3(1.0, 0.66, 0.34), vec3(0.75, 0.88, 1.0), step(0.78, hash(room + 7.0)));
	EMISSION = to_screen(glass * step(r, night) * bulb * (0.22 + 1.6 * c.rgb) * (0.7 + 0.9 * hash(room + 3.0)) * step(0.01, night));
}
