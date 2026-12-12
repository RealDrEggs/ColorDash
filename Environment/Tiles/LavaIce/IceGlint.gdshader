shader_type canvas_item;

uniform vec4 top_color : source_color = vec4(0.75, 0.95, 1.0, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.25, 0.65, 0.8, 1.0);

// Glints are stationary in world space. Only their size and opacity animate.
uniform float glint_density : hint_range(0.0, 1.0, 0.01) = 0.25;
uniform float glint_spacing : hint_range(8.0, 48.0, 1.0) = 8.0;
uniform float glint_lifetime : hint_range(0.3, 8.0, 0.05) = 2.4;
uniform vec4 glint_color : source_color = vec4(0.92, 1.0, 1.0, 0.7);

varying vec2 world_position;


float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}


void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}


void fragment() {
	vec4 base = mix(top_color, bottom_color, UV.y) * COLOR;
	base.a *= texture(TEXTURE, UV).a;

	vec2 cell = floor(world_position / glint_spacing);
	float chance = hash21(cell);
	if (chance <= glint_density) {
		// Every cell has a different timing and a different final flake size.
		float phase = hash21(cell + vec2(31.7, 9.2));
		float life = fract(TIME / glint_lifetime + phase);
		float fade = smoothstep(0.0, 0.16, life) * (1.0 - smoothstep(0.68, 1.0, life));
		float largest_size = 1.0 + floor(hash21(cell + vec2(8.6, 58.4)) * 3.0);
		float size = max(1.0, floor(mix(1.0, largest_size, smoothstep(0.08, 0.62, life)) + 0.5));

		// A pixel-snapped diamond/cross, not a drifting particle. Its center stays
		// in the same ice cell for its full life.
		vec2 within_cell = fract(world_position / glint_spacing) * glint_spacing;
		vec2 pixel = floor(within_cell) - floor(vec2(glint_spacing) * 0.5);
		float diamond = 1.0 - step(size, abs(pixel.x) + abs(pixel.y));
		float sparkle = diamond * fade;
		base.rgb = mix(base.rgb, glint_color.rgb, sparkle * glint_color.a);
	}
	COLOR = base;
}
