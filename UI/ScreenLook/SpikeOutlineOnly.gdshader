shader_type canvas_item;
// Inactive coloured spikes: keeps only the art's dark outer line, in one solid
// colour. Ignores the layer's fading, so it matches the inactive blocks.

uniform vec4 line_color : source_color = vec4(1.0);

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float line = 1.0 - step(0.2, max(art.r, max(art.g, art.b)));
	COLOR = vec4(line_color.rgb, art.a * line);
}
