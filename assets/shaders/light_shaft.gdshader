shader_type canvas_item;
render_mode unshaded, blend_add;

// Angled volumetric canopy light shafts with gentle sway and pixel-friendly fade.

uniform vec4 shaft_color : source_color = vec4(0.96, 0.94, 0.64, 1.0);
uniform float angle_deg : hint_range(-60.0, 60.0, 0.5) = 18.0;
uniform float density : hint_range(0.0, 1.0, 0.01) = 0.22;
uniform float ray_count : hint_range(1.0, 8.0, 0.5) = 3.0;
uniform float sway_speed : hint_range(0.0, 3.0, 0.05) = 0.45;
uniform float phase : hint_range(0.0, 6.2832, 0.01) = 0.0;

void fragment() {
	float rad = radians(angle_deg);
	// Skew UV.x linearly by UV.y so shafts angle diagonally from top-left to bottom-right.
	float skewed_x = UV.x - (UV.y - 0.5) * tan(rad);

	// Soft horizontal envelope so rays fade cleanly before the ColorRect edges.
	float edge_fade = smoothstep(0.0, 0.24, skewed_x) * (1.0 - smoothstep(0.76, 1.0, skewed_x));

	// Vertical falloff: strongest near upper canopy, gently fading toward floor.
	float vert_fade = smoothstep(0.0, 0.12, UV.y) * (1.0 - smoothstep(0.45, 1.0, UV.y));

	// Layered drifting sunbeam bands.
	float drift = sin(TIME * sway_speed + phase) * 0.035;
	float primary_ray = 0.5 + 0.5 * sin((skewed_x + drift) * ray_count * 6.283185 + phase);
	float secondary_ray = 0.5 + 0.5 * sin((skewed_x - drift * 0.6) * (ray_count * 1.7) * 6.283185 + 1.4);
	float beams = pow(primary_ray * 0.68 + secondary_ray * 0.32, 1.35);

	float alpha = edge_fade * vert_fade * beams * density;
	COLOR = vec4(shaft_color.rgb, clamp(alpha, 0.0, 1.0));
}
