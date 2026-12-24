shader_type spatial;
// A shop behind glass: one flat pane that looks into a room with walls, a floor and a lit ceiling.
// UV is in metres from the pane's bottom left (up is +y); UV2 = (width of the room, which shop).
#include "res://shaders/colour.gdshaderinc"

uniform sampler2D shops : source_color, filter_linear_mipmap, repeat_disable;  // back walls, 2 x 4
uniform float lamps = 0.5;
const float HEIGHT = 3.0;
const float DEEP = 3.4;
varying flat float seed;
varying vec3 view_from;   // from the camera to this point, in world space
varying vec3 across;      // the pane's own right, in world space

void vertex() {
	seed = fract(sin(dot(floor(MODEL_MATRIX[3].xz), vec2(12.9898, 78.233))) * 43758.5453);
	view_from = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	across = cross(vec3(0.0, 1.0, 0.0), normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
}

void fragment() {
	float w = UV2.x;
	float shop = mod(floor(UV2.y + 0.5) + floor(seed * 16.0), 8.0);
	vec3 v = normalize(view_from);
	vec3 r = normalize(across);
	vec3 d = vec3(dot(v, r), v.y, abs(dot(v, cross(r, vec3(0.0, 1.0, 0.0)))) + 1e-3);
	vec3 o = vec3(UV, 0.0);
	vec3 far = vec3(d.x > 0.0 ? w : 0.0, d.y > 0.0 ? HEIGHT : 0.0, DEEP);
	vec3 t = (far - o) / (d + vec3(equal(d, vec3(0.0))) * 1e-4);
	float hit = min(t.x, min(t.y, t.z));
	vec3 p = o + d * hit;
	vec2 cell = vec2(mod(shop, 2.0), floor(shop / 2.0));
	vec2 back = vec2(clamp(p.x / w, 0.004, 0.996), clamp(1.0 - p.y / HEIGHT, 0.008, 0.992));
	float lod = log2(max(length(fwidth(UV)) * 170.0, 1.0));
	vec3 c;
	float light = mix(1.15, 0.75, p.z / DEEP);
	if (hit == t.z) {
		c = to_light(textureLod(shops, (cell + back) / vec2(2.0, 4.0), lod).rgb);
	} else if (hit == t.x) {  // side walls: the same goods, seen along the wall
		c = to_light(textureLod(shops, (cell + vec2(clamp(0.06 + 0.42 * p.z / DEEP, 0.0, 1.0), back.y)) / vec2(2.0, 4.0), lod).rgb) * 0.72;
	} else if (d.y > 0.0) {  // ceiling with rows of lights
		float strip = smoothstep(0.16, 0.1, abs(fract(p.x / 1.5) - 0.5)) * smoothstep(0.42, 0.36, abs(fract(p.z / 1.7) - 0.5));
		c = vec3(0.62, 0.6, 0.56) + strip * vec3(1.5, 1.35, 1.1);
	} else {  // floor
		float tile = mod(floor(p.x / 0.4) + floor(p.z / 0.4), 2.0);
		c = mix(vec3(0.2, 0.13, 0.08), vec3(0.27, 0.18, 0.11), tile) * mod(shop + 1.0, 3.0) * 0.6 + vec3(0.05);
	}
	ALBEDO = to_screen(vec3(0.012, 0.015, 0.018));
	ROUGHNESS = 0.05;
	SPECULAR = 0.65;
	EMISSION = to_screen(c * light * lamps);
}
