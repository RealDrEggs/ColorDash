shader_type canvas_item;
// "Night comic" screen look. Order matters:
//   1. darken the world   2. add hand-placed LookLights   3. posterize + dots
// Light comes before the dots, so it gets printed as comic dots too.
// Colour blocks skip all of it and keep their own colours.
//
// The values are set from the ScreenLook node's inspector (ScreenLook.gd).
// Light is worked out here, not with PointLight2D: most tile shaders are
// unshaded, so Godot's 2D lights would skip the terrain.
// Posterize based on "Bit Depth / Posterize" by miwls (CC0), godotshaders.com

const int MAX_RECTS = 64; // keep equal to MAX_RECTS in ScreenLook.gd
const int MAX_LIGHTS = 32; // same for MAX_LIGHTS

uniform int bits = 7;
uniform bool dithering = true;
uniform float dot_strength = 1.0;
uniform float dot_size = 4.0;
uniform int pattern = 1;
uniform float color_boost = 1.0;
uniform float darkness = 0.3;
uniform vec3 dark_tint : source_color = vec3(0.22, 0.30, 0.55);
uniform float glow_falloff = 1.8;
uniform float light_surfaces = 1.5;
uniform float light_air = 0.45;
uniform float light_tint = 1.5;
uniform bool blocks_skip_look = true;

// Filled in every frame. Rectangles are left, top, right, bottom in art pixels.
uniform vec2 dot_scroll = vec2(0.0);
uniform vec2 world_origin = vec2(0.0);
uniform float pixels_per_unit = 5.5;
uniform int solid_count = 0;
uniform vec4 solid_rect[MAX_RECTS];
uniform int light_count = 0;
uniform vec4 light_rect[MAX_LIGHTS];
uniform vec4 light_color[MAX_LIGHTS]; // rgb, a = reach in art pixels
uniform vec3 yellow_outline : source_color; // inactive blocks and spikes
uniform vec3 blue_outline : source_color;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;

float pixel_grid(vec2 cell) {
	int i = int(mod(cell.x, 4.0)) + int(mod(cell.y, 4.0)) * 4;
	float m[16] = float[](
		0.0, 8.0, 2.0, 10.0,
		12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0,
		15.0, 7.0, 13.0, 5.0
	);
	return m[i] / 16.0;
}

// Round dots on a 45 degree grid, like cheap comic printing.
float comic_dots(vec2 cell) {
	float a = PI * (cell.x + cell.y + 0.5) / 4.0;
	float b = PI * (cell.x - cell.y) / 4.0;
	return (0.5 + 0.25 * (cos(a) + cos(b))) * 0.98;
}

float distance_to(vec4 rect, vec2 point) {
	return length(max(max(rect.xy - point, point - rect.zw), vec2(0.0)));
}

void fragment() {
	vec3 original = texture(screen_tex, SCREEN_UV).rgb;
	vec3 col = original;
	vec2 here = world_origin + FRAGCOORD.xy / pixels_per_unit;

	// Strongest light wins, so overlapping lights never blow out.
	vec3 light = vec3(0.0);
	for (int i = 0; i < light_count; i++) {
		float fade = max(0.0, 1.0 - distance_to(light_rect[i], here) / light_color[i].a);
		light = max(light, light_color[i].rgb * pow(fade, glow_falloff));
	}

	// Blocks are often painted on under the terrain, so only protect pixels that
	// really show the block: its bright face, or its near-black blue outline.
	float brightest = max(col.r, max(col.g, col.b));
	float is_outline = col.r < 0.02 && col.b > 0.1 && col.b < 0.2 ? 1.0 : 0.0;
	float block = max(smoothstep(0.605, 0.64, brightest), is_outline);
	// Most of the screen is too dark to be a block, so it skips the search.
	if (block > 0.0) {
		float inside = 0.0;
		for (int i = 0; i < solid_count; i++) {
			vec4 area = solid_rect[i];
			if (here.x >= area.x && here.y >= area.y && here.x <= area.z && here.y <= area.w) {
				inside = 1.0;
				break;
			}
		}
		block *= inside;
	}

	// Inactive blocks and spikes: their outline keeps its exact colour, the empty
	// inside is shaded like everything else.
	if (min(distance(original, yellow_outline), distance(original, blue_outline)) < 0.006) {
		block = 1.0;
	}

	// Take the opposite colours out of the night, so orange stays orange.
	float strength = max(light.r, max(light.g, light.b));
	vec3 hue = light / max(strength, 0.0001);
	// White things (neutral spikes, snow) stay mostly white, so a neutral spike
	// next to a block is never mistaken for a coloured one.
	float white = smoothstep(0.5, 0.7, min(col.r, min(col.g, col.b)));
	float tint = min(strength * light_tint, 1.0) * mix(1.0, 0.15, white);
	vec3 tinted = col * (1.0 - tint * (1.0 - hue));
	vec3 lit = tinted * (mix(vec3(1.0), dark_tint, darkness) + light * light_surfaces) + light * light_air;
	col = mix(lit, col, block);

	float grey = dot(col, vec3(0.299, 0.587, 0.114));
	col = clamp(mix(vec3(grey), col, color_boost), 0.0, 1.0);

	// Nudge each pixel by the dot pattern, then round down to a step.
	float levels = float(1 << bits);
	float push = 0.0;
	if (dithering) {
		vec2 cell = floor((FRAGCOORD.xy + dot_scroll) / dot_size);
		push = pattern == 1 ? comic_dots(cell) : pixel_grid(cell);
		push = mix(0.5, push, dot_strength);
	}
	col = clamp(floor(col * levels + push) / levels, 0.0, 1.0);

	if (blocks_skip_look) {
		col = mix(col, original, block);
	}
	COLOR = vec4(col, 1.0);
}
