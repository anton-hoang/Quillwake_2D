shader_type canvas_item;

// Pixel-snapped organic wind sway for hanging vines/cables/roots (anchor_top = true)
// and grounded grass/ferns/mushroom stems (anchor_top = false).
// Supports both full textures and Sprite2D atlas regions without cell bleed.

uniform float amplitude : hint_range(0.0, 6.0, 0.1) = 2.0;
uniform float speed : hint_range(0.0, 8.0, 0.05) = 1.6;
uniform float phase : hint_range(0.0, 6.2832, 0.01) = 0.0;
uniform float frequency : hint_range(0.5, 10.0, 0.1) = 2.5;
uniform bool anchor_top = false;
// Normalized atlas region (u_min, v_min, u_size, v_size). Full texture = (0, 0, 1, 1).
uniform vec4 region_uv = vec4(0.0, 0.0, 1.0, 1.0);

void fragment() {
	vec2 uv_size = max(region_uv.zw, vec2(0.0001));
	vec2 local_uv = (UV - region_uv.xy) / uv_size;

	// Quadratic bend weight: 0 at anchored end, 1 at free tip.
	float t = clamp(local_uv.y, 0.0, 1.0);
	float bend = anchor_top ? (t * t) : ((1.0 - t) * (1.0 - t));

	float wave = sin(TIME * speed + phase + t * frequency) * 0.72
		+ sin(TIME * speed * 1.67 + phase * 1.3) * 0.28;
	float offset_px = round(wave * amplitude * bend);

	vec2 shifted_uv = UV - vec2(offset_px * TEXTURE_PIXEL_SIZE.x, 0.0);
	if (shifted_uv.x < region_uv.x || shifted_uv.x > region_uv.x + region_uv.z) {
		COLOR = vec4(0.0);
	} else {
		COLOR = texture(TEXTURE, shifted_uv) * COLOR;
	}
}
