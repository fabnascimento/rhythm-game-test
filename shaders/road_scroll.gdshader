shader_type spatial;

uniform float scroll_speed : hint_range(0.0, 20.0) = 4.0;

uniform vec4 road_color  : source_color = vec4(0.30, 0.30, 0.35, 1.0);
uniform vec4 line_color  : source_color = vec4(1.0,  0.92, 0.2,  1.0);
uniform vec4 edge_color  : source_color = vec4(1.0,  1.0,  1.0,  1.0);
uniform float line_width : hint_range(0.005, 0.15) = 0.045;

void fragment() {
	vec2 uv = UV;
	uv.y -= TIME * scroll_speed * 0.05;

	// Dashed centre line — wider + more frequent dashes
	float center_dist = abs(uv.x - 0.5);
	float on_centre   = step(center_dist, line_width * 0.5);
	float dash        = step(0.35, fract(uv.y * 3.0));

	// Solid edge lines — wider
	float on_left  = step(abs(uv.x),       line_width);
	float on_right = step(abs(uv.x - 1.0), line_width);

	float on_dash = on_centre * dash;
	float on_edge = clamp(on_left + on_right, 0.0, 1.0);

	vec3 base = road_color.rgb;
	base = mix(base, line_color.rgb, on_dash);
	base = mix(base, edge_color.rgb, on_edge);

	ALBEDO    = base;
	// Slight emission so road is visible even with minimal scene lighting
	EMISSION  = base * 0.18;
	ROUGHNESS = 0.80;
	METALLIC  = 0.0;
}
