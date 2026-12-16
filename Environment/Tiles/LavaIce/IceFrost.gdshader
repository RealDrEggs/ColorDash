shader_type canvas_item;
// Glacier frost look for LavaIce floors, adapted from "Frost and freeze for 2D
// sprites" (godotshaders.com). A sprite shader finds the silhouette in its own
// texture; a tile floor can't, so the layer passes a 1-pixel-per-cell mask of
// which cells are ice (LavaIce.gd builds it). Works in world pixels, so
// it stays crisp at any zoom and is seamless across tiles (LavaIce.gd keeps the
// mask lined up when rising ice moves).
// Ice gets flat tones (bright near its surface, darker deeper in) cut into
// angular facets, a ragged white frost rim on every exposed edge, thicker snow
// on surfaces facing up, a sliding shine and twinkling plus-shaped glints.

uniform sampler2D ice_mask : filter_nearest, repeat_disable;
uniform vec2 mask_origin = vec2(0.0);   // world px of the mask's top-left cell corner
uniform vec2 mask_size = vec2(1.0);     // mask size in cells
uniform float cell_size = 8.0;

uniform vec4 ice_color : source_color = vec4(0.55, 0.80, 1.0, 1.0);
uniform vec4 ice_dark : source_color = vec4(0.10, 0.22, 0.42, 1.0);
// white frost rim on every edge, in pixels
uniform float frost_edge : hint_range(0.0, 6.0) = 1.0;
// extra snow on top surfaces, in pixels
uniform float top_frost : hint_range(0.0, 8.0) = 1.5;
// how many pixels in from the edge the ice reaches its darkest
uniform float depth : hint_range(2.0, 12.0) = 12.0;
uniform float tones : hint_range(2.0, 6.0, 1.0) = 4.0;
uniform float facet_size : hint_range(4.0, 64.0) = 12.0;
uniform float facets : hint_range(0.0, 1.0) = 0.8;
uniform float shine : hint_range(0.0, 1.0) = 0.5;
uniform float sparkle : hint_range(0.0, 1.0) = 0.6;

varying vec2 world_position;
varying vec4 node_tint;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	node_tint = COLOR;
}

float hash(vec2 p) {
	p = fract(p * 0.3183099 + vec2(0.1, 0.113));
	p *= 17.0;
	return fract(p.x * p.y * (p.x + p.y));
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float ice_at(vec2 p) {
	vec2 cell = floor((p - mask_origin) / cell_size);
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= mask_size.x || cell.y >= mask_size.y) {
		return 0.0;
	}
	return texture(ice_mask, (cell + 0.5) / mask_size).r;
}

// pixels to the nearest non-ice pixel along 8 directions, capped at 12
float air_dist(vec2 p) {
	float best = 12.0;
	for (int k = 0; k < 8; k++) {
		float a = float(k) * 0.7853982;
		vec2 dir = vec2(cos(a), sin(a));
		for (int i = 1; i <= 12; i++) {
			float fi = float(i);
			if (fi >= best) { break; }
			if (ice_at(p + dir * fi) < 0.5) { best = fi; break; }
		}
	}
	return best;
}

// pixels straight up to open air, capped at 9
float up_dist(vec2 p) {
	for (int i = 1; i <= 8; i++) {
		if (ice_at(p - vec2(0.0, float(i))) < 0.5) { return float(i); }
	}
	return 9.0;
}

void fragment() {
	vec2 p = floor(world_position) + 0.5;      // centre of this world pixel
	float d = air_dist(p);
	float du = up_dist(p);

	// facets: nearest of scattered points in straight steps -> angular cells
	vec2 fp = p / max(facet_size, 1.0);
	vec2 fi = floor(fp);
	vec2 ff = fract(fp);
	float nearest = 8.0;
	float facet = 0.5;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 c = o + vec2(hash(fi + o), hash(fi + o + 17.3)) - ff;
			float dd = abs(c.x) + abs(c.y);
			float v = hash(fi + o + 5.1);
			facet = mix(facet, v, step(dd, nearest));
			nearest = min(nearest, dd);
		}
	}

	// body: bright at the surface, darker deeper in, in flat tones
	float light = 1.0 - smoothstep(0.0, depth, d);
	float lum = (0.25 + 0.6 * light) * tones + (facet - 0.5) * facets * 1.6;
	lum = clamp(lum, 0.0, tones);
	float tone = floor(lum) / (tones - 1.0);
	vec3 col = mix(ice_dark.rgb, mix(ice_color.rgb, vec3(1.0), 0.25), clamp(tone, 0.0, 1.0));

	// shine: a wide and a thin slanted stripe sliding across
	float across = fract((p.x + p.y * 0.6) / 110.0 - TIME * 0.22);
	float stripe = max(step(abs(across - 0.5), 0.045), step(abs(across - 0.6), 0.014));
	col = mix(col, vec3(1.0), stripe * shine * 0.55);

	// frost: ragged rim on every edge + snow on top surfaces
	vec3 frost_col = mix(ice_color.rgb, vec3(1.0), 0.8);
	float rag = frost_edge * (0.3 + 1.4 * vnoise(p * 0.3));
	float snow = top_frost * (0.4 + 1.2 * vnoise(p * vec2(0.25, 0.0) + 3.0));
	float frost = max(step(d, rag), step(du, snow));
	col = mix(col, frost_col, frost);

	// glints: small plus-shaped sparks that open and close
	vec2 gi = floor(p / 18.0);
	float h = hash(gi);
	vec2 centre = (gi + 0.25) * 18.0 + floor(9.0 * vec2(hash(gi + 3.7), hash(gi + 9.2))) + 0.5;
	vec2 q = abs(p - centre);
	float lit = pow(max(sin(TIME * 2.5 + h * 40.0), 0.0), 4.0);
	float arm = 0.5 + 3.0 * lit;
	float star = max(step(q.y, 0.6) * step(q.x, arm), step(q.x, 0.6) * step(q.y, arm));
	col = mix(col, vec3(1.0), star * step(0.05, lit) * step(1.0 - sparkle * 0.5, h));

	COLOR = vec4(col, texture(TEXTURE, UV).a) * node_tint;
}
