shader_type canvas_item;

// Crisp 1px pixel-art outline + damage hit-flash shader for Mosswake sprites.
// Requires >= 1px transparent padding around each sprite-sheet frame.

uniform vec4 outline_color : source_color = vec4(0.11, 0.07, 0.05, 1.0);
uniform float outline_width : hint_range(0.0, 3.0, 1.0) = 1.0;
uniform bool outline_enabled = true;
uniform float flash : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec4 modulate = COLOR;

	if (base.a > 0.1) {
		vec3 lit_rgb = base.rgb * modulate.rgb;
		vec3 final_rgb = mix(lit_rgb, flash_color.rgb, flash);
		COLOR = vec4(final_rgb, base.a * modulate.a);
	} else if (outline_enabled && outline_width > 0.0) {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_width;
		float a_up = texture(TEXTURE, UV + vec2(0.0, -px.y)).a;
		float a_down = texture(TEXTURE, UV + vec2(0.0, px.y)).a;
		float a_left = texture(TEXTURE, UV + vec2(-px.x, 0.0)).a;
		float a_right = texture(TEXTURE, UV + vec2(px.x, 0.0)).a;
		float neighbor_alpha = max(max(a_up, a_down), max(a_left, a_right));

		if (neighbor_alpha > 0.1) {
			vec3 out_rgb = mix(outline_color.rgb, flash_color.rgb, flash * 0.6);
			COLOR = vec4(out_rgb, outline_color.a * modulate.a);
		} else {
			COLOR = vec4(0.0);
		}
	} else {
		COLOR = vec4(0.0);
	}
}
