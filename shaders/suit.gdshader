shader_type spatial;
// A rider's leathers, painted over the model's own creases: main colour, black flanks, white piping, a number on the back.
// UV2 is where a point lies on the standing figure (height, side), so the pattern follows the limbs in every riding pose;
// only the number is placed by the back as it is bent (x forward, y up, z right). part: 0 jacket, 1 trousers, 2 gloves and collar, 3 boots.

#include "res://shaders/colour.gdshaderinc"
uniform sampler2D cloth : source_color, filter_linear_mipmap;
uniform sampler2D creases : hint_normal, filter_linear_mipmap;
uniform sampler2D digits : filter_linear_mipmap, repeat_disable;  // 5 x 2 cells: figures in red, their outline in green
uniform vec3 colour : source_color = vec3(0.8, 0.02, 0.02);
uniform int part = 0;
uniform int number = 7;
uniform vec3 neck = vec3(0.12, 1.2, 0.0);  // the back runs from here
uniform vec3 hips = vec3(-0.31, 0.91, 0.0);  // to here
uniform float kick = 0.0;  // -1 left leg, 1 right leg: carried by the two transforms, blended at hip and knee
uniform mat4 thigh;
uniform mat4 shin;
varying vec3 at;
varying vec3 facing;

void vertex() {
	at = VERTEX;
	facing = NORMAL;
	if (UV2.y * kick > 0.0 && abs(UV2.y) < 0.4 && UV2.x < 0.95) {
		float below = 1.0 - smoothstep(0.49, 0.54, UV2.x);
		float leg = 1.0 - smoothstep(0.8, 0.95, UV2.x);
		vec4 v = vec4(VERTEX, 1.0);
		vec4 n = vec4(NORMAL, 0.0);
		VERTEX = mix(v, mix(thigh * v, shin * v, below), leg).xyz;
		NORMAL = mix(n, mix(thigh * n, shin * n, below), leg).xyz;
	}
}

// 1 where x > edge, softened over a pixel.
float past(float x, float edge) {
	return clamp((x - edge) / max(fwidth(x), 1e-5) + 0.5, 0.0, 1.0);
}

float band(float x, float from, float to) {
	return past(x, from) * (1.0 - past(x, to));
}

void fragment() {
	vec3 t = to_light(texture(cloth, UV).rgb);
	vec3 paint = to_light(colour);
	float high = UV2.x;
	float side = abs(UV2.y);
	vec3 white = vec3(0.8);
	vec3 black = vec3(0.022);
	vec3 c = black;
	float shade = 1.0;
	ROUGHNESS = 0.42;
	if (part == 0) {
		shade = clamp(dot(t, vec3(0.6, 0.3, 0.1)) / 0.035, 0.55, 1.5);
		vec2 spine = normalize(hips.xy - neck.xy);
		float down = dot(at.xy - neck.xy, spine);
		float behind = dot(normalize(facing).xy, vec2(spine.y, -spine.x));
		vec2 arm = vec2(side - 0.164, high - 1.396);                 // from the shoulder; the arms hang out at an angle
		float along = dot(arm, vec2(0.8, -0.6));
		float sleeve = past(dot(arm, vec2(0.6, 0.8)), -0.12);
		c = mix(paint, black, past(side, 0.155));                    // flanks
		c = mix(c, white, band(side, 0.146, 0.156));
		c = mix(c, black, 1.0 - past(high, 0.985));
		c = mix(c, mix(paint, black, past(along, 0.41)), sleeve * past(along, 0.29));  // forearm, cuff
		c = mix(c, white, sleeve * (band(along, 0.282, 0.292) + band(along, 0.405, 0.415)));
		c = mix(c, paint, past(high, 1.335));                        // shoulders
		c = mix(c, white, band(high, 1.326, 1.336) * past(side, 0.15));
		if (behind > 0.0) {  // the number
			vec2 q = vec2(at.z, down - 0.225) / 0.215 + vec2(0.0, 0.5);  // in figure heights
			float pair = number >= 10 ? 1.0 : 0.0;
			float wide = 0.5;
			float x = q.x / wide + 0.5 + 0.5 * pair;
			float place = floor(x);
			if (place >= 0.0 && place <= pair && q.y > 0.0 && q.y < 1.0) {
				int d = (pair > 0.5 && place < 0.5) ? number / 10 : number % 10;
				vec2 cell = vec2(float(d % 5), float(d / 5));
				vec2 ink = texture(digits, (cell + vec2(0.5 + (fract(x) - 0.5) * wide, q.y)) / vec2(5.0, 2.0)).rg;
				float bright = dot(paint, vec3(0.3, 0.6, 0.1));
				c = mix(c, bright > 0.28 ? white : black, smoothstep(0.35, 0.65, ink.g));
				c = mix(c, bright > 0.28 ? black : white, smoothstep(0.35, 0.65, ink.r));
			}
		}
	} else if (part == 1) {
		shade = clamp(dot(t, vec3(0.6, 0.3, 0.1)) / 0.09, 0.6, 1.5);
		float leg = 1.0 - past(high, 0.93);  // above that: the model's belt, shirt cuffs and collar
		float outer = side - mix(0.2, 0.09, clamp((high - 0.14) / 0.78, 0.0, 1.0));  // from the middle of the leg
		c = mix(black, paint, past(outer, 0.018) * leg);
		c = mix(c, white, band(outer, 0.01, 0.019) * leg);
		float knee = length(vec2((outer - 0.045) / 0.05, (high - 0.53) / 0.085));
		c = mix(c, white, 1.0 - past(knee, 1.12));
		c = mix(c, black, 1.0 - past(knee, 1.0));                     // slider
		c = mix(c, white, 1.0 - past(high, 0.345));
		c = mix(c, black, 1.0 - past(high, 0.335));                   // boot
	} else if (part == 2) {
		shade = clamp(t.g / 0.3, 0.6, 1.3);
		c = vec3(0.03);
	} else {
		shade = clamp(t.g / 0.12, 0.4, 2.5);
		c = vec3(0.028);
		ROUGHNESS = 0.35;
	}
	ALBEDO = to_screen(c * shade);
	NORMAL_MAP = texture(creases, UV).rgb;
}
