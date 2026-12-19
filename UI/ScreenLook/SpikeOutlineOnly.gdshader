shader_type canvas_item;
// Inactive coloured spikes: the art's dark outer line in one solid colour, and the
// body as faded as the layer says. Matches the inactive blocks.

uniform vec4 line_color : source_color = vec4(1.0);
uniform float fill : hint_range(0.0, 1.0) = 1.0; // 0 = only the line

// Same as SpikeBodyGradient, so a spike on a block keeps that block's colour.
uniform vec3 body_key = vec3(0.9490196, 0.67058825, 0.21568628);
uniform vec4 top_color : source_color = vec4(0.9490196, 0.67058825, 0.21568628, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.8039216, 0.37254903, 0.16470589, 1.0);
uniform float attachment_gradient : hint_range(0.0, 1.0) = 0.0;
varying vec4 layer_tint;

void vertex() {
	layer_tint = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float line = 1.0 - step(0.2, max(art.r, max(art.g, art.b)));
	float body = 1.0 - step(0.005, distance(art.rgb, body_key));
	vec3 inside = mix(art.rgb, mix(top_color.rgb, bottom_color.rgb, attachment_gradient), body) * layer_tint.rgb;
	COLOR = vec4(mix(inside, line_color.rgb, line), art.a * mix(layer_tint.a * fill, 1.0, line));
}
