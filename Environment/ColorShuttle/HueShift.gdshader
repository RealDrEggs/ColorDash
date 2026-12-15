shader_type canvas_item;
// Recolours art by swapping its hue and keeping its shading, instead of
// multiplying like modulate does (which turns art dark and muddy).
// Adapted from "Better modulation shader v2 (hue shifting)", godotshaders.com, CC0.
// Grey, black and white pixels have no hue, so with preserve_saturation = 1 they
// keep their own look; draw art in colour.

// No source_color hint: on an instance uniform it converts to linear and shifts the hue.
instance uniform vec4 tint_color = vec4(1.0, 0.2, 0.2, 1.0);
// 1 = the art's own saturation, 0 = the tint's
uniform float preserve_saturation : hint_range(0.0, 1.0) = 1.0;
uniform float brightness : hint_range(0.0, 2.0) = 1.0;

vec3 rgb_to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-5;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv_to_rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec4 original = texture(TEXTURE, UV);
	vec3 hsv = rgb_to_hsv(original.rgb);
	vec3 target = rgb_to_hsv(tint_color.rgb);
	// Pixels without a hue stay untinted whatever the saturation blend is.
	float has_hue = smoothstep(0.02, 0.12, hsv.y);
	hsv.x = target.x;
	hsv.y = mix(hsv.y, mix(target.y, hsv.y, preserve_saturation), has_hue);
	hsv.z = clamp(hsv.z * mix(1.0, target.z * brightness, has_hue), 0.0, 1.0);
	COLOR = vec4(hsv_to_rgb(hsv), original.a * tint_color.a);
}
