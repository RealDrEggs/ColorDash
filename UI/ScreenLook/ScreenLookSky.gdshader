shader_type canvas_item;
// Plain top-to-bottom gradient behind every level. The screen shader turns it into dots.

uniform vec3 top_color : source_color = vec3(0.06, 0.09, 0.24);
uniform vec3 bottom_color : source_color = vec3(0.22, 0.36, 0.60);

void fragment() {
	COLOR = vec4(mix(top_color, bottom_color, smoothstep(0.0, 1.0, UV.y)), 1.0);
}
