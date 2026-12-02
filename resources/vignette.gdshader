shader_type canvas_item;
// Lightweight radial screen-edge vignette for moody 2D atmosphere.

uniform float intensity : hint_range(0.0, 1.0) = 0.38;
uniform float softness : hint_range(0.05, 1.0) = 0.55;
uniform vec4 vignette_color : source_color = vec4(0.02, 0.04, 0.04, 1.0);

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(1.15, 1.0));
	float mask = smoothstep(0.32, 0.32 + softness, dist);
	COLOR = vec4(vignette_color.rgb, mask * intensity * vignette_color.a);
}
