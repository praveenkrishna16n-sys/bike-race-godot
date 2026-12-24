shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Paints the world's tiling textures (see tools/make_textures.gd). Every pattern repeats seamlessly.
// Surfaces are described by a height in metres; bumps, soft shade in the recesses and shadows all come from it.

uniform int kind;     // 0 noise, 1 asphalt, 2 road wear, 3 paving, 10+ facade colour, 20+ facade surface (stone, brick, glass, modern)
uniform float px = 1024.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 hash2(vec2 p) {
	return vec2(hash(p), hash(p + 57.31));
}

float vnoise(vec2 p, vec2 period) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(mod(i, period)), hash(mod(i + vec2(1, 0), period)), f.x),
			mix(hash(mod(i + vec2(0, 1), period)), hash(mod(i + vec2(1, 1), period)), f.x), f.y);
}

float fbm(vec2 uv, vec2 base, int octaves) {
	float sum = 0.0;
	float total = 0.0;
	float a = 0.5;
	for (int i = 0; i < octaves; i++) {
		sum += a * vnoise(uv * base + float(i) * 7.0, base);
		total += a;
		base *= 2.0;
		a *= 0.5;
	}
	return sum / total;
}

// Distance to the nearest and second nearest cell point, and that cell's random number.
vec3 cells(vec2 uv, vec2 base) {
	vec2 p = uv * base;
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 9.0;
	float d2 = 9.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 c = mod(i + o, base);
			float d = length(o + hash2(c) - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = hash(c + 3.7);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec3(d1, d2, id);
}

// 1 inside a box (centre c, half size h), with a soft edge of e.
float box(vec2 p, vec2 c, vec2 h, float e) {
	vec2 d = h - abs(p - c);
	return clamp(min(d.x, d.y) / e + 0.5, 0.0, 1.0);
}

// ---------------------------------------------------------------- ground
float asphalt(vec2 uv, out float shade) {
	vec3 c = cells(uv, vec2(120.0));
	float stone = smoothstep(0.62, 0.15, c.x) * (0.35 + 0.65 * c.z);
	float big = fbm(uv, vec2(9.0), 4);
	shade = 0.38 + 0.34 * stone * c.z + 0.22 * (big - 0.5) + 0.1 * (hash(floor(uv * px)) - 0.5);
	return stone * 0.004 + big * 0.003;
}

float paving(vec2 uv, out float shade) {  // 4 x 4 slabs of 60 cm, every other row staggered
	vec2 p = uv * 4.0;
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 id = mod(floor(p), vec2(4.0));
	vec2 q = abs(fract(p) - 0.5);
	float edge = 0.5 - max(q.x, q.y);
	float flat_top = smoothstep(0.006, 0.03, edge);
	float grain = fbm(uv, vec2(48.0), 3);
	shade = mix(0.3, 0.62 + 0.16 * (hash(id + 4.0) - 0.5), smoothstep(0.004, 0.014, edge));
	shade += 0.14 * (grain - 0.5) + 0.16 * (fbm(uv, vec2(3.0), 4) - 0.5);
	return flat_top * 0.012 + grain * 0.002 + 0.004 * hash(id);
}

// Road wear over the whole width: tar-sealed cracks (r), patched squares (g), oil and rubber stains (b).
vec3 wear(vec2 uv) {
	vec2 size = vec2(3.0, 6.0);
	vec2 bend = vec2(fbm(uv, vec2(8.0, 16.0), 4), fbm(uv + 0.37, vec2(8.0, 16.0), 4)) - 0.5;
	vec3 c = cells(uv + bend * 0.16, size);
	float crack = smoothstep(0.016, 0.004, c.y - c.x) * smoothstep(0.46, 0.62, fbm(uv + 0.71, vec2(3.0, 6.0), 3));
	vec2 g = uv * vec2(3.0, 7.0);
	vec2 id = mod(floor(g), vec2(3.0, 7.0));
	vec2 q = fract(g) - 0.5;
	vec2 half_size = 0.18 + 0.27 * hash2(id + 9.0);
	float ragged = 0.03 * (fbm(uv, vec2(24.0, 48.0), 2) - 0.5);
	float square = step(hash(id + 2.0), 0.24) * box(q, vec2(0.0), half_size + ragged, 0.02);
	float seam = step(hash(id + 2.0), 0.24) * (box(q, vec2(0.0), half_size + 0.012 + ragged, 0.012) - box(q, vec2(0.0), half_size - 0.012 + ragged, 0.012));
	float stain = smoothstep(0.52, 0.8, fbm(uv + 0.13, vec2(7.0, 14.0), 4));
	return vec3(max(crack, seam), square, stain);
}

// ---------------------------------------------------------------- facades: 4 x 4 windows, 3.2 m apart
const float BAY = 3.2;

// Looks into a window: dark room, sky reflected towards the top, sometimes curtains, a blind or a lamp.
vec3 room(vec2 w, vec2 id) {  // w is 0..1 across the pane, up is +y
	float r = hash(id + 11.0);
	vec3 c = mix(vec3(0.05, 0.065, 0.08), vec3(0.2, 0.27, 0.34), smoothstep(0.1, 1.0, w.y + 0.25 * w.x));
	c *= 0.8 + 0.5 * hash(id + 3.0);
	if (r < 0.34) {  // curtains drawn to the sides, in folds
		float open = 0.16 + 0.2 * hash(id + 5.0);
		float side = min(w.x, 1.0 - w.x);
		float folds = 0.75 + 0.25 * sin(w.x * 70.0 + 3.0 * sin(w.y * 3.0));
		vec3 cloth = mix(vec3(0.72, 0.68, 0.6), vec3(0.45, 0.32, 0.28), step(0.6, hash(id + 6.0)));
		c = mix(c, cloth * folds * (0.55 + 0.3 * w.y), smoothstep(open + 0.02, open - 0.02, side));
	} else if (r < 0.62) {  // roller blind part way down
		float down = 0.35 + 0.5 * hash(id + 7.0);
		float slats = 0.88 + 0.12 * sin(w.y * 150.0);
		c = mix(c, vec3(0.66, 0.63, 0.56) * slats * (0.6 + 0.3 * w.y), smoothstep(down - 0.01, down + 0.01, w.y));
	} else if (r > 0.86) {  // a plant on the sill
		float leaf = fbm(w + id * 0.13, vec2(9.0), 3) * smoothstep(0.42, 0.0, abs(w.x - 0.5)) * smoothstep(0.5, 0.05, w.y);
		c = mix(c, vec3(0.1, 0.2, 0.06), smoothstep(0.22, 0.34, leaf));
	}
	return c;
}

float bricks(vec2 m, out float joint, out float tone) {  // m in metres
	vec2 b = m / vec2(0.32, 0.1);  // 40 bricks and 128 courses per tile: larger than life, but they survive at this resolution
	b.x += 0.5 * mod(floor(b.y), 2.0);
	vec2 q = abs(fract(b) - 0.5);
	joint = smoothstep(0.5, 0.42, q.y) * smoothstep(0.5, 0.47, q.x);
	tone = hash(mod(floor(b), vec2(40.0, 128.0)));
	return joint * 0.012;
}

// Height in metres; also colour, roughness and how much of it is window glass.
float facade(vec2 uv, int style, out vec3 col, out float rough, out float glass) {
	vec2 m = uv * BAY * 4.0;
	vec2 id = mod(floor(m / BAY), vec2(4.0));
	vec2 p = mod(m, BAY);  // metres inside the bay, y up
	float dirt = fbm(uv, vec2(5.0, 3.0), 5);
	float streak = fbm(uv, vec2(60.0, 4.0), 4);  // rain runs down walls
	float grain = fbm(uv, vec2(160.0), 2);
	float h = 0.0;
	glass = 0.0;
	if (style == 0) {  // limestone: ashlar blocks, moulded windows, iron balconettes
		vec2 b = m / vec2(0.8, 0.4);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		vec2 q = abs(fract(b) - 0.5);
		float joint = smoothstep(0.5, 0.485, q.x) * smoothstep(0.5, 0.47, q.y);
		float tone = hash(mod(floor(b), vec2(16.0, 32.0)));
		col = vec3(0.74, 0.68, 0.57) * (0.9 + 0.14 * tone) * mix(0.72, 1.0, joint);
		h = joint * 0.02 + grain * 0.004;
		rough = 0.86;
		vec2 c = vec2(1.6, 1.78);
		float surround = box(p, c, vec2(0.84, 1.24), 0.01);
		float sill = box(p, vec2(1.6, 0.5), vec2(0.98, 0.07), 0.012);
		float hood = box(p, vec2(1.6, 3.06), vec2(1.02, 0.08), 0.012);
		float key = box(p, vec2(1.6, 2.92), vec2(0.13, 0.14), 0.012);
		float band = box(p, vec2(1.6, 0.1), vec2(9.0, 0.1), 0.015);
		float trim = max(max(surround, sill), max(hood, max(key, band)));
		col = mix(col, vec3(0.86, 0.82, 0.73) * (0.94 + 0.08 * grain), trim);
		h = max(h, max(surround * 0.07, max(max(sill, hood) * 0.2, max(key * 0.13, band * 0.09))));
		float open = box(p, c, vec2(0.68, 1.1), 0.01);
		vec2 w = (p - c + vec2(0.68, 1.1)) / vec2(1.36, 2.2);
		if (open > 0.5) {
			float leaf = max(1.0 - box(p, c, vec2(0.6, 1.02), 0.01), max(box(p, c, vec2(0.05, 1.1), 0.01), box(p, vec2(1.6, 2.36), vec2(0.68, 0.035), 0.01)));
			glass = 1.0 - leaf;
			col = mix(room(w, id), vec3(0.83, 0.82, 0.78), leaf);
			rough = mix(0.08, 0.5, leaf);
			h = -0.2 + leaf * 0.05;
		}
		float bars = max(smoothstep(0.35, 0.2, abs(fract(p.x / 0.13) - 0.5) * 2.0 * 0.5), max(box(p, vec2(1.6, 1.36), vec2(0.7, 0.03), 0.01), box(p, vec2(1.6, 0.68), vec2(0.7, 0.02), 0.01)));
		float iron = bars * box(p, vec2(1.6, 1.0), vec2(0.7, 0.39), 0.01);
		if (iron > 0.5) {
			col = vec3(0.1, 0.1, 0.11);
			glass = 0.0;
			rough = 0.45;
			h = -0.05;
		}
	} else if (style == 1) {  // brick loft: piers, stone lintels, black steel windows, the odd air conditioner
		float joint;
		float tone;
		h = bricks(m, joint, tone);
		vec3 brick = mix(vec3(0.42, 0.21, 0.16), vec3(0.58, 0.32, 0.24), tone);
		brick = mix(brick, vec3(0.3, 0.17, 0.14), step(0.9, fract(tone * 7.3)));
		col = mix(vec3(0.58, 0.53, 0.46), brick, joint) * (0.9 + 0.2 * grain);
		rough = 0.9;
		float pier = box(p, vec2(0.0, 1.6), vec2(0.34, 9.0), 0.01) + box(p, vec2(BAY, 1.6), vec2(0.34, 9.0), 0.01);
		h += pier * 0.12;
		float corbel = box(p, vec2(1.6, 3.02), vec2(9.0, 0.16), 0.01) * (0.6 + 0.4 * step(0.5, fract(p.x / 0.4)));
		h += corbel * 0.08;
		float lintel = box(p, vec2(1.6, 2.7), vec2(1.02, 0.13), 0.01);
		float sill = box(p, vec2(1.6, 0.62), vec2(1.02, 0.07), 0.01);
		float stone = max(lintel, sill);
		col = mix(col, vec3(0.7, 0.66, 0.58) * (0.92 + 0.12 * grain), stone);
		h = max(h, lintel * 0.07 + sill * 0.18);
		vec2 c = vec2(1.6, 1.62);
		if (box(p, c, vec2(0.88, 0.95), 0.01) > 0.5) {
			vec2 w = (p - c + vec2(0.88, 0.95)) / vec2(1.76, 1.9);
			vec2 g = abs(fract(w * vec2(3.0, 4.0)) - 0.5);
			float bar = max(step(0.465, g.x), step(0.47, g.y));
			bar = max(bar, 1.0 - box(p, c, vec2(0.82, 0.89), 0.01));
			glass = 1.0 - bar;
			col = mix(room(w, id), vec3(0.05, 0.055, 0.06), bar);
			rough = mix(0.08, 0.45, bar);
			h = -0.22 + bar * 0.05;
		}
		if (hash(id + 21.0) < 0.2) {  // air conditioner in the lower half of the window
			vec2 a = vec2(1.6, 0.92);
			if (box(p, a, vec2(0.42, 0.24), 0.01) > 0.5) {
				float grille = step(0.5, fract(p.y / 0.045)) * box(p, a, vec2(0.36, 0.18), 0.01);
				col = vec3(0.68, 0.67, 0.62) * (1.0 - 0.55 * grille);
				glass = 0.0;
				rough = 0.6;
				h = 0.26;
			}
		}
	} else if (style == 2) {  // office curtain wall: tall panes, spandrels at each floor, slim aluminium fins
		vec2 q = vec2(mod(p.x, 1.6), p.y);
		vec2 pane = vec2(id.x * 2.0 + floor(p.x / 1.6), id.y);
		float spandrel = step(p.y, 0.72);
		float shine = 0.5 + 0.5 * hash(pane + 40.0);
		vec3 office = mix(vec3(0.05, 0.085, 0.11), vec3(0.17, 0.26, 0.33), smoothstep(0.7, 3.2, p.y)) * (0.75 + 0.5 * shine);
		if (hash(pane + 31.0) < 0.3) {  // blinds half down
			float down = 1.6 + 1.2 * hash(pane + 32.0);
			office = mix(office, vec3(0.42, 0.46, 0.48) * (0.85 + 0.15 * sin(p.y * 110.0)), step(down, p.y));
		}
		float strip = box(vec2(q.x, p.y), vec2(0.8, 2.86), vec2(0.4, 0.05), 0.01) * step(0.45, hash(pane + 33.0));
		office += vec3(0.32, 0.34, 0.33) * strip;  // ceiling light seen from the street
		col = mix(office, vec3(0.09, 0.13, 0.16) * (0.85 + 0.3 * shine), spandrel);
		glass = 1.0 - 0.75 * spandrel;
		rough = mix(0.06, 0.2, spandrel);
		h = 0.02 * (hash(pane + 50.0) - 0.5) * (q.x - 0.8) + 0.02 * (hash(pane + 51.0) - 0.5) * (p.y - 1.6);  // each pane sits a touch off true
		float fin = 1.0 - box(q, vec2(0.8, 1.6), vec2(0.755, 9.0), 0.012);
		float rail = max(box(p, vec2(1.6, 0.0), vec2(9.0, 0.05), 0.01), max(box(p, vec2(1.6, BAY), vec2(9.0, 0.05), 0.01), box(p, vec2(1.6, 0.74), vec2(9.0, 0.03), 0.01)));
		float metal = max(fin, rail);
		col = mix(col, vec3(0.5, 0.52, 0.54), metal);
		glass *= 1.0 - metal;
		rough = mix(rough, 0.35, metal);
		h = max(h, fin * 0.14 + rail * 0.05);
	} else {  // modern flats: plaster, timber panels, wide dark-framed windows with glass guards
		col = vec3(0.86, 0.85, 0.81) * (0.95 + 0.08 * grain);
		h = grain * 0.004;
		rough = 0.88;
		float slab = box(p, vec2(1.6, 0.07), vec2(9.0, 0.09), 0.01) + box(p, vec2(1.6, BAY + 0.07), vec2(9.0, 0.09), 0.01);
		col = mix(col, vec3(0.7, 0.7, 0.68), slab);
		h += slab * 0.12;
		float shift = step(0.5, fract(id.y * 0.5)) * 0.5 - 0.25;  // windows step left and right by floor
		vec2 c = vec2(1.6 + shift, 1.5);
		float side = shift > 0.0 ? 0.36 : 2.84;
		float wood = box(p, vec2(side, 1.62), vec2(0.27, 1.4), 0.01);
		float plank = smoothstep(0.02, 0.08, abs(fract(p.x / 0.135) - 0.5) * 0.27 + 0.0);
		vec3 timber = mix(vec3(0.34, 0.2, 0.11), vec3(0.5, 0.31, 0.18), fbm(uv, vec2(90.0, 5.0), 3)) * mix(0.45, 1.0, plank);
		col = mix(col, timber, wood);
		h += wood * (0.03 + 0.012 * plank);
		if (box(p, c, vec2(0.98, 1.18), 0.01) > 0.5) {
			vec2 w = (p - c + vec2(0.98, 1.18)) / vec2(1.96, 2.36);
			float bar = max(1.0 - box(p, c, vec2(0.92, 1.12), 0.01), box(p, c + vec2(0.15, 0.0), vec2(0.035, 1.2), 0.01));
			glass = 1.0 - bar;
			col = mix(room(w, id), vec3(0.06, 0.065, 0.07), bar);
			rough = mix(0.07, 0.4, bar);
			h = -0.24 + bar * 0.05;
			float guard = box(p, vec2(c.x, 0.86), vec2(0.98, 0.5), 0.01);
			col = mix(col, col * 0.75 + vec3(0.09, 0.12, 0.13), guard);
			float handrail = box(p, vec2(c.x, 1.37), vec2(0.98, 0.03), 0.01);
			if (handrail > 0.5) {
				col = vec3(0.55, 0.56, 0.57);
				glass = 0.0;
				h = 0.04;
			}
		}
	}
	if (glass < 0.5) {  // weather on everything but the glass
		col *= 0.86 + 0.28 * dirt;
		col *= 1.0 - 0.22 * smoothstep(0.5, 0.85, streak) * smoothstep(3.2, 0.0, p.y);
	}
	return h;
}

float facade_h(vec2 uv, int style) {
	vec3 c;
	float r;
	float g;
	return facade(uv, style, c, r, g);
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);  // up is +v while painting; make_textures.gd keeps the picture the right way up
	float e = 1.0 / px;
	if (kind == 0) {
		COLOR = vec4(fbm(uv, vec2(4.0), 5), fbm(uv + 0.31, vec2(16.0), 4), clamp(cells(uv, vec2(8.0)).x, 0.0, 1.0), fbm(uv + 0.57, vec2(64.0), 2));
	} else if (kind == 1 || kind == 3) {
		float shade;
		float sx;
		float h = kind == 1 ? asphalt(uv, shade) : paving(uv, shade);
		float hx = kind == 1 ? asphalt(uv + vec2(e, 0.0), sx) : paving(uv + vec2(e, 0.0), sx);
		float hy = kind == 1 ? asphalt(uv + vec2(0.0, e), sx) : paving(uv + vec2(0.0, e), sx);
		float metres = 2.4 / px;
		vec3 n = normalize(vec3((h - hx) / metres, (h - hy) / metres, 1.0));
		COLOR = vec4(n.xy * 0.5 + 0.5, clamp(shade, 0.0, 1.0), 1.0);
	} else if (kind == 2) {
		COLOR = vec4(wear(uv), 1.0);
	} else {
		int style = kind % 10;
		vec3 col;
		float rough;
		float glass;
		float h = facade(uv, style, col, rough, glass);
		float metres = BAY * 4.0 / px;
		if (kind >= 20) {
			float hx = facade_h(uv + vec2(e, 0.0), style);
			float hy = facade_h(uv + vec2(0.0, e), style);
			vec3 n = normalize(vec3(clamp((h - hx) / metres, -1.5, 1.5), clamp((h - hy) / metres, -1.5, 1.5), 1.0));
			COLOR = vec4(n.xy * 0.5 + 0.5, rough, 1.0);
		} else {
			float shade = 0.0;  // how much the surroundings stand proud of this spot
			for (int i = 0; i < 24; i++) {
				float a = float(i) * 2.39996;
				float r = 0.03 + 0.24 * sqrt((float(i) + 0.5) / 24.0);  // metres
				shade += clamp((facade_h(uv + vec2(cos(a), sin(a)) * r / (BAY * 4.0), style) - h) / (r + 0.06), 0.0, 1.0);
			}
			float sun = 0.0;  // soft shadow from above
			for (int i = 1; i <= 8; i++) {
				float up = float(i) * 0.045;
				sun = max(sun, clamp((facade_h(uv + vec2(-0.35 * up, up) / (BAY * 4.0), style) - h - up * 0.55) / 0.06, 0.0, 1.0));
			}
			col *= (1.0 - 1.1 * shade / 24.0) * (1.0 - 0.36 * sun);
			COLOR = vec4(max(col, vec3(0.0)), 1.0 - 0.7 * glass);  // never 0: WebP drops the colour of clear pixels
		}
	}
}
