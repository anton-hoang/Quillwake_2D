shader_type canvas_item;
render_mode unshaded;

// Screen-space pixel-art color grading, highlight clamping, ordered 4x4 Bayer
// dithering snapped to the game's virtual pixel grid, quantization, and vignette.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

uniform vec2 virtual_res = vec2(480.0, 270.0);
uniform float highlight_clamp : hint_range(0.5, 1.5, 0.01) = 0.92;
uniform float contrast : hint_range(0.5, 2.0, 0.01) = 1.14;
uniform float levels : hint_range(4.0, 64.0, 1.0) = 16.0;
uniform float dither_strength : hint_range(0.0, 1.0, 0.01) = 0.42;
uniform float vignette : hint_range(0.0, 1.0, 0.01) = 0.28;

float bayer4x4(ivec2 p) {
	int x = p.x & 3;
	int y = p.y & 3;
	int idx = y * 4 + x;
	const float m[16] = float[16](
		 0.0,  8.0,  2.0, 10.0,
		12.0,  4.0, 14.0,  6.0,
		 3.0, 11.0,  1.0,  9.0,
		15.0,  7.0, 13.0,  5.0
	);
	return (m[idx] + 0.5) / 16.0;
}

vec3 soft_clamp_highlights(vec3 col, float limit) {
	// Keep all shadows/midtones below the knee untouched; softly compress only
	// overbright highlights above 75% of limit so additive lights never blow out.
	float knee = limit * 0.75;
	vec3 base = min(col, vec3(knee));
	vec3 excess = max(col - vec3(knee), vec3(0.0));
	float headroom = max(limit - knee, 0.001);
	vec3 compressed = base + headroom * (excess / (excess + vec3(headroom)));
	return min(compressed, vec3(limit));
}

void fragment() {
	vec4 src = texture(screen_texture, SCREEN_UV);
	vec3 col = src.rgb;

	// 1. Compress blown-out additive highlights.
	col = soft_clamp_highlights(col, highlight_clamp);

	// 2. Shadow-preserving contrast (avoids crushing dark glow_dark caves to pure black).
	col = clamp(col, vec3(0.0), vec3(1.0));
	if (contrast >= 1.0) {
		vec3 s_curve = col * col * (3.0 - 2.0 * col);
		col = mix(col, s_curve, clamp((contrast - 1.0) * 1.25, 0.0, 1.0));
	} else {
		col = mix(vec3(0.5), col, contrast);
	}

	// 3. Subtle radial vignette before quantization so edges dither cleanly.
	vec2 centered = (SCREEN_UV - vec2(0.5)) * vec2(1.35, 1.0);
	float dist = length(centered);
	float vig_mask = smoothstep(0.38, 1.05, dist);
	col *= 1.0 - vignette * vig_mask;

	// 4. Ordered 4x4 Bayer dithering locked to the virtual pixel resolution.
	vec2 safe_res = max(virtual_res, vec2(1.0));
	ivec2 px = ivec2(floor(SCREEN_UV * safe_res));
	float threshold = bayer4x4(px) - 0.5;
	float steps = max(levels - 1.0, 1.0);
	col += vec3(threshold * dither_strength / steps);

	// 5. Quantize color bands so smooth radial lights look crisp and pixelated.
	col = floor(clamp(col, vec3(0.0), vec3(1.0)) * steps + 0.5) / steps;

	COLOR = vec4(col, 1.0);
}
