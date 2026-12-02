shader_type canvas_item;
render_mode unshaded;

// Pixel-art dithered spore cloud with 4 discrete stepped alpha levels (no smooth gradients).

uniform vec4 color_inner : source_color = vec4(0.56, 0.98, 0.80, 1.0);
uniform vec4 color_outer : source_color = vec4(0.20, 0.56, 0.48, 1.0);
uniform vec2 pixel_grid = vec2(144.0, 144.0);
uniform float max_alpha : hint_range(0.0, 1.0) = 0.52;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float swirl_speed : hint_range(0.0, 4.0) = 0.75;

float bayer4(vec2 p) {
	ivec2 ip = ivec2(mod(floor(p), 4.0));
	int idx = ip.y * 4 + ip.x;
	const float m[16] = float[16](
		 0.0 / 16.0,  8.0 / 16.0,  2.0 / 16.0, 10.0 / 16.0,
		12.0 / 16.0,  4.0 / 16.0, 14.0 / 16.0,  6.0 / 16.0,
		 3.0 / 16.0, 11.0 / 16.0,  1.0 / 16.0,  9.0 / 16.0,
		15.0 / 16.0,  7.0 / 16.0, 13.0 / 16.0,  5.0 / 16.0
	);
	return m[idx];
}

void fragment() {
	// Snap UV strictly to virtual pixel coordinates so edges are hard pixels.
	vec2 px = floor(UV * pixel_grid);
	vec2 snapped_uv = (px + 0.5) / pixel_grid;
	vec2 centered = snapped_uv * 2.0 - 1.0;
	float dist = length(centered);

	// Billowing organic cloud silhouette via layered sine ripples.
	float t = TIME * swirl_speed;
	float ang = atan(centered.y, centered.x);
	float wobble = sin(ang * 4.0 + t * 1.4) * 0.06
		+ cos(ang * 7.0 - t * 1.9) * 0.04
		+ sin((centered.x * 5.0 + centered.y * 4.0) + t * 1.6) * 0.05;

	float density = clamp(1.0 - (dist + wobble), 0.0, 1.0);
	// Soft inner puff variation so the cloud looks textured rather than flat.
	float puff = 0.85 + 0.15 * sin(centered.x * 9.0 + t) * cos(centered.y * 9.0 - t * 1.2);
	float raw_alpha = density * puff * fade;

	// Bayer dither into exactly 4 stepped alpha levels: 0.0, 0.33, 0.66, 1.0.
	float b = bayer4(px);
	float scaled = raw_alpha * 3.0;
	float stepped_level = floor(scaled + b) / 3.0;
	stepped_level = clamp(stepped_level, 0.0, 1.0);

	// Hard stepped color band between outer teal and inner mint core.
	float core_mask = step(0.52, density + (b - 0.5) * 0.18);
	vec3 col = mix(color_outer.rgb, color_inner.rgb, core_mask);

	COLOR = vec4(col, stepped_level * max_alpha);
}
