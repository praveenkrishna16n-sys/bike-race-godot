shader_type spatial;
// The road from kerb to kerb: tarmac with cracks, patches and rubbered-in wheel tracks, and all its painted lines.
// UV is in metres: x right of the centre line, y along the lap.
#include "res://shaders/colour.gdshaderinc"

uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_enable;  // bumps (rg), stones (b)
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_enable;     // cracks, patches, stains
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float city_end = 0.0;
uniform float half_width = 5.25;

// 1 within half width h of c, edges as soft as a pixel so far lines don't shimmer.
float stripe(float x, float c, float h) {
	float w = fwidth(x) * 0.75;
	return clamp((h - abs(x - c)) / max(w, 1e-4) + 0.5, 0.0, 1.0) * min(1.0, 2.0 * h / max(w, 1e-4));
}

void fragment() {
	vec2 m = UV;
	vec3 s = texture(surface, m / 2.4).rgb;
	vec3 worn = texture(wear, vec2(m.x / 10.5 + 0.5, m.y / 21.0)).rgb;
	vec3 big = texture(noise, m / vec2(23.0, 47.0)).rgb;
	float town = 1.0 - smoothstep(city_end - 2.0, city_end + 2.0, m.y);
	float lane = m.x / 3.5;
	float wheel = abs(abs(fract(lane + 0.5) - 0.5) * 3.5 - 0.78);  // two wheel tracks per lane
	float rubber = smoothstep(0.42, 0.05, wheel) * (0.55 + 0.45 * big.r);
	float tone = 0.115 + 0.11 * (s.b - 0.4) + 0.05 * (big.g - 0.5);
	tone *= 1.0 - 0.24 * rubber;
	tone = mix(tone, tone * 0.66 + 0.004, worn.g);                     // patches are newer and darker
	tone *= 1.0 - 0.3 * worn.b * (1.0 - 0.5 * town);                   // oil
	tone = mix(tone, tone * 0.45, worn.r * (0.4 - 0.12 * town));        // cracks
	vec3 c = vec3(tone) * mix(vec3(1.05, 1.0, 0.94), vec3(0.98, 1.0, 1.03), town);
	float edge = abs(m.x) - (half_width - 0.9);
	c = mix(c, vec3(0.2, 0.165, 0.115), smoothstep(0.35, 0.95, edge + 0.8 * (big.r - 0.5)) * (0.75 - 0.35 * town));  // grit at the sides
	// paint, worn thin where wheels run
	float line = stripe(abs(m.x), half_width - 0.4, 0.075);
	line = max(line, stripe(abs(m.x), 1.75, 0.06) * step(fract(m.y / 12.0), 0.25));
	float cross_d = mod(m.y - 30.0 + 32.5, 65.0) - 32.5;                // zebra crossings in town: at 30 m, then every 65 m
	float has_zebra = step(20.0, m.y) * step(m.y, city_end - 10.0);
	float bars = stripe(mod(m.x + 0.55, 1.1), 0.55, 0.27) * step(abs(m.x), half_width - 0.3);
	float zebra = has_zebra * step(abs(cross_d), 1.6);
	line = mix(line, bars, zebra);
	line = max(line, has_zebra * stripe(cross_d, -3.2, 0.2) * step(abs(m.x), half_width - 0.4));  // stop line
	float paint = line * smoothstep(0.72, 0.38, big.b * 0.45 + worn.b * 0.3 + rubber * 0.22 + (1.0 - s.b) * 0.2);
	c = mix(c, vec3(0.74, 0.74, 0.7) * (0.85 + 0.3 * s.b), paint * 0.94);
	float start = min(m.y, 0.0) + step(1.0, abs(m.y)) * 9.0;            // the chequered line at 0
	if (abs(m.y) < 1.05) {
		float check = mod(floor(m.x / 0.525 + 40.0) + floor(m.y / 0.525 + 40.0), 2.0);
		c = mix(c, mix(vec3(0.03), vec3(0.8), check) * (0.9 + 0.2 * s.b), 0.93 * step(abs(m.x), half_width - 0.3));
		paint = 1.0;
	}
	ALBEDO = to_screen(c);
	NORMAL_MAP = vec3(s.rg, 1.0);
	NORMAL_MAP_DEPTH = 0.55 * (1.0 - 0.6 * paint);
	ROUGHNESS = clamp(0.86 - 0.16 * rubber - 0.3 * worn.b * (1.0 - town * 0.5) - 0.2 * worn.g - 0.14 * paint, 0.35, 1.0);
	SPECULAR = 0.4;
}
