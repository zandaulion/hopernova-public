shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 wind_color : source_color = vec4(0.35, 0.95, 0.85, 1.0);
uniform float flow_dir = 1.0; // +1.0 = updraft, -1.0 = downdraft

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void fragment() {
	// Horizontal soft fade toward column edges
	float edge_x = smoothstep(0.0, 0.28, UV.x) * smoothstep(1.0, 0.72, UV.x);
	float edge_y = smoothstep(0.0, 0.14, UV.y) * smoothstep(1.0, 0.86, UV.y);

	// Flowing wind streak ribbons + subtle directional chevrons
	float stream_v = UV.y * 5.0 - TIME * 2.4 * flow_dir;
	float col_id = floor(UV.x * 7.0);
	float col_local = fract(UV.x * 7.0);
	float streak_x = smoothstep(0.18, 0.5, col_local) * smoothstep(0.82, 0.5, col_local);
	float rnd = hash21(vec2(col_id, 3.17));
	float wave = pow(0.5 + 0.5 * sin(stream_v * 3.14159 + rnd * 12.0), 2.2);

	// Subtle directional chevrons along center
	float cx = abs(UV.x - 0.5) * 2.0;
	float chev = fract(UV.y * 6.0 - TIME * 2.2 * flow_dir + cx * 0.55 * flow_dir);
	float chev_mask = smoothstep(0.12, 0.25, chev) * smoothstep(0.45, 0.28, chev) * smoothstep(0.85, 0.15, cx);

	float alpha = (streak_x * wave * 0.42 + chev_mask * 0.48 + 0.08) * edge_x * edge_y;
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = wind_color.rgb * 1.65;
	ALPHA = clamp(alpha, 0.0, 0.82);
}
