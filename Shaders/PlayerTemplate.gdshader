shader_type canvas_item;
render_mode unshaded;

// Character-only CRT, matching Ch1_L1's authored settings.
uniform bool crt_enabled = true;
uniform float scanlines : hint_range(0.0, 1.0) = 0.12;
uniform float scanline_size : hint_range(2.0, 8.0) = 8.0;
uniform float mask_strength : hint_range(0.0, 1.0) = 0.08;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
uniform float brightness : hint_range(0.5, 2.0) = 1.07;

// Palette-recolor all template body parts while preserving source shading.
uniform vec4 dress_color : source_color = vec4(0.9490196, 0.67058825, 0.21568628, 1.0);
uniform vec4 highlight_color : source_color = vec4(0.980392, 0.960784, 0.847059, 1.0);
uniform vec4 outline_color : source_color = vec4(0.003922, 0.078431, 0.141176, 1.0);

// The existing outside border is a dash-availability indicator.
uniform bool dash_available = true;
uniform float outline_refill : hint_range(0.0,1.0) = 1.0;
uniform float outline_charge : hint_range(0.0,1.0) = 0.0;
uniform vec4 outline_charge_color : source_color = vec4(0.94902,0.93333,0.89020,1.0);

// Whole-character color immersion while travelling inside a color block.
uniform bool block_tint_enabled = false;
uniform vec4 block_tint_color : source_color = vec4(0.95, 0.5, 0.15, 1.0);
uniform float block_tint_opacity : hint_range(0.0, 1.0) = 0.45;

// Top-left pixel of the frame being shown on the sprite sheet (PlayerArt sets it).
// At some in-between screen positions the edge of the sprite reads one pixel outside
// its frame, which showed the frame above as a thin dark line over the head.
uniform vec2 frame_origin = vec2(0.0);

varying vec4 sprite_tint;

void vertex() {
    sprite_tint = COLOR;
}

void fragment() {
    vec2 texel = clamp(floor(UV / TEXTURE_PIXEL_SIZE), frame_origin, frame_origin + vec2(15.0));
    vec2 texel_uv = (texel + vec2(0.5)) * TEXTURE_PIXEL_SIZE;
    vec4 source = texture(TEXTURE, texel_uv);
    float value = max(source.r, max(source.g, source.b));
    float alpha = source.a;
    bool outside_border = false;
    if (source.a > 0.5 && value < 0.12) {
        // Detect only outside border pixels, retaining eyes and interior details.
        // Clamp samples to the 16x16 frame so neighboring atlas frames cannot bleed.
        vec2 local_pixel = texel - frame_origin;
        float neighbor_alpha = 1.0;
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                if (x == 0 && y == 0) { continue; }
                vec2 offset = vec2(float(x), float(y));
                vec2 pixel = local_pixel + offset;
                float sample_alpha = 0.0;
                if (pixel.x >= 0.0 && pixel.y >= 0.0 && pixel.x < 16.0 && pixel.y < 16.0) {
                    sample_alpha = texture(TEXTURE, texel_uv + offset * TEXTURE_PIXEL_SIZE).a;
                }
                neighbor_alpha = min(neighbor_alpha, sample_alpha);
            }
        }
        outside_border = neighbor_alpha < 0.5;
        if (outside_border) {
            // Reveal whole source-pixel rows from bottom to top; no fractional dark fringe.
            float filled_rows = floor(clamp(outline_refill,0.0,1.0) * 16.0 + 0.0001);
            if (!dash_available || local_pixel.y < 16.0 - filled_rows) { alpha = 0.0; }
        }
    }
    vec3 col;
    if (value < 0.12) {
        col = outline_color.rgb;
    } else if (value < 0.25) {
        col = dress_color.rgb * 0.45;
    } else if (source.g > source.r * 1.2 && source.g > source.b * 1.2) {
        col = source.g > 0.8 ? mix(dress_color.rgb, highlight_color.rgb, 0.65) : dress_color.rgb * 0.8;
    } else if (source.b > source.r * 2.0 && source.g > 0.3) {
        col = value > 0.9 ? mix(dress_color.rgb, highlight_color.rgb, 0.2) : dress_color.rgb * 0.85;
    } else if (source.r > 0.8 && source.g > 0.4) {
        col = source.g > 0.5 ? dress_color.rgb : dress_color.rgb * 0.8;
    } else {
        col = dress_color.rgb * (value > 0.9 ? 0.72 : 0.48);
    }
    if (block_tint_enabled) {
        // Replace all source hues, retaining a readable light/shadow ramp.
        float value = dot(source.rgb, vec3(0.299, 0.587, 0.114));
        col = block_tint_color.rgb * mix(0.3, 1.15, value);
    }
    if (outside_border) { col = mix(outline_color.rgb, outline_charge_color.rgb, outline_charge); }
    if (crt_enabled && !outside_border) {
        float wave = 0.5 + 0.5 * cos(FRAGCOORD.y / scanline_size * 6.283185);
        col *= 1.0 - scanlines * (1.0 - wave);
        float stripe = mod(floor(FRAGCOORD.x), 3.0);
        vec3 mask = stripe < 1.0 ? vec3(1.0, 0.85, 0.85)
            : (stripe < 2.0 ? vec3(0.85, 1.0, 0.85) : vec3(0.85, 0.85, 1.0));
        col *= mix(vec3(1.0), mask, mask_strength);
        vec2 centered = UV * 2.0 - 1.0;
        col *= 1.0 - vignette * dot(centered, centered) * 0.5;
        col *= brightness;
    }
    // Sample this sprite only. Never replace transparent pixels with the screen.
    COLOR = vec4(col, alpha * (block_tint_enabled ? block_tint_opacity : 1.0)) * sprite_tint;
}
