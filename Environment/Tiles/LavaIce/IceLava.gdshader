shader_type canvas_item;

uniform vec4 top_color : source_color = vec4(0.75, 0.95, 1.0, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.25, 0.65, 0.8, 1.0);
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	// This atlas contains one 8x8 tile. Uniforms update the cached tile draw too.
	COLOR = mix(top_color, bottom_color, UV.y) * tint;
	COLOR.a *= texture(TEXTURE, UV).a;
}
