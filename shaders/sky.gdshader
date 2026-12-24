shader_type sky;
// Sky with clouds, a sun (or moon) with its glow, stars at night and mountains round the horizon. Colours come from Track.TIMES, in linear light.

#include "res://shaders/colour.gdshaderinc"
uniform vec3 top = vec3(0.2, 0.4, 0.8);
uniform vec3 horizon = vec3(0.75, 0.8, 0.86);
uniform vec3 cloud_lit = vec3(1.0);
uniform vec3 cloud_shade = vec3(0.6, 0.65, 0.72);
uniform float cover = 0.5;   // 0 clear .. 1 overcast
uniform float night = 0.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color = vec3(1.0);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

float density(vec2 p) {
	float d = textureLod(noise, p * 0.11, 0.0).r * 0.62 + textureLod(noise, p * 0.47 + 0.3, 0.0).r * 0.26 + textureLod(noise, p * 1.9, 0.0).r * 0.12;
	return smoothstep(0.62 - cover * 0.3, 0.86 - cover * 0.24, d);
}

vec4 clouds(vec3 dir) {
	if (dir.y < 0.015) {
		return vec4(0.0);
	}
	vec2 p = dir.xz / (dir.y + 0.14) * 1.5;
	float here = density(p);
	float sunward = density(p + normalize(sun_dir.xz + 0.001) * 0.22);  // thinner towards the sun: that side is lit
	float light = clamp(1.0 - 0.75 * sunward + 0.25 * (here - sunward), 0.0, 1.0);
	vec3 c = mix(cloud_shade, cloud_lit, light) + sun_color * pow(max(dot(dir, sun_dir), 0.0), 24.0) * (1.0 - here) * 0.5;
	return vec4(c, here * smoothstep(0.015, 0.16, dir.y));
}

// How high a mountain range stands this way round, as a share of the sky.
float ridge(vec2 way, float reach, float seed) {
	vec2 q = way * reach;
	return textureLod(noise, q * 0.13 + seed, 0.0).r * 0.62 + textureLod(noise, q * 0.47 + seed, 0.0).r * 0.27 + textureLod(noise, q * 1.9 + seed, 0.0).r * 0.11;
}

void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 c = mix(horizon, top, 1.0 - exp(-up * 3.6));
	float s = max(dot(EYEDIR, sun_dir), 0.0);
	c += sun_color * (pow(s, 7.0) * 0.14 + pow(s, 90.0) * 0.3) * (1.0 - 0.85 * night);
	c += sun_color * smoothstep(0.99955, 0.9998, s) * mix(9.0, 2.2, night);
	if (night > 0.0) {
		vec2 q = EYEDIR.xz / (EYEDIR.y + 0.35) * 90.0;
		vec2 cell = floor(q);
		float r = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		float star = smoothstep(0.16, 0.0, length(fract(q) - 0.5 - 0.3 * vec2(fract(r * 91.0) - 0.5, fract(r * 57.0) - 0.5)));
		c += night * star * step(0.955, r) * (0.3 + 0.9 * fract(r * 33.0)) * smoothstep(0.02, 0.3, EYEDIR.y);
	}
	vec4 cloud = clouds(EYEDIR);
	c = mix(c, cloud.rgb, cloud.a);
	if (EYEDIR.y < 0.3) {
		vec2 way = normalize(EYEDIR.xz);
		vec3 day = sun_color * (1.0 - 0.93 * night);
		for (int i = 0; i < 2; i++) {  // the far range, then the near one
			float near = float(i);
			float h = mix(0.03 + 0.24 * ridge(way, 3.0, 0.17), 0.02 + 0.17 * ridge(way, 5.0, 0.61), near);
			float crag = textureLod(noise, vec2(dot(way, vec2(1.7, 1.1)) * 2.3, EYEDIR.y * 5.0) + near, 0.0).g - 0.5;
			vec3 rock = mix(vec3(0.27, 0.33, 0.44), vec3(0.2, 0.27, 0.24), near) * day * (1.0 + 0.7 * crag);
			float mist = mix(0.62, 0.4, near) + 0.45 * smoothstep(0.6, 0.0, EYEDIR.y / h);  // valleys fill with haze
			c = mix(c, mix(rock, horizon, min(mist, 1.0)), smoothstep(0.0, 0.0022, h - EYEDIR.y));
		}
	}
	COLOR = to_screen(c);
}
