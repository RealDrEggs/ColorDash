shader_type canvas_item;
// Comic-book screen frame, laid out on the art-pixel grid so it matches the
// pixel art. Widths are in ART pixels; pixel_size converts them to screen
// pixels (set it to the camera zoom).
//
// frame_width is the WHOLE frame. The line sits on the inner edge of it,
// on top of the border, so frame 8 + line 1 = 7 border pixels + 1 line pixel.

uniform vec2 screen_size = vec2(1920.0, 1080.0);
uniform float pixel_size = 6.0;    // screen pixels per art pixel (camera zoom)
uniform float frame_width = 8.0;   // whole frame, in art pixels
uniform float line_width = 1.0;    // line on the frame's inner edge, art pixels
uniform float corner_radius = 0.0; // rounding of the picture corners, art pixels (0 = sharp)
uniform vec4 border_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 line_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec2 pixel; // screen position, so the four strips share one picture

void vertex() {
	pixel = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	// Art pixels counted inward from the nearest screen edge on each axis
	// (0 = outermost). Measured per edge so all four sides are equally thick.
	vec2 from_edge = floor(min(pixel, screen_size - pixel) / pixel_size);

	// How far this art pixel's centre is outside the picture's rounded corner.
	vec2 q = vec2(frame_width + corner_radius) - (from_edge + 0.5);
	float outside;
	if (corner_radius > 0.0 && q.x > 0.0 && q.y > 0.0) {
		outside = length(q) - corner_radius;   // corner zone
	} else {
		outside = max(q.x, q.y) - corner_radius; // straight edges
	}

	if (outside <= 0.0) {
		COLOR = vec4(0.0);          // picture: the game shows through
	} else if (outside <= line_width) {
		COLOR = line_color;
	} else {
		COLOR = border_color;
	}
}
