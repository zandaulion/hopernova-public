shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 core_color : source_color = vec4(0.60, 0.84, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.10, 0.34, 1.0, 1.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float angle = atan(p.y, p.x);

	// Swirling spiral accretion arms pulling inward
	float spiral = sin(angle * 4.0 + r * 14.0 - TIME * 6.5) * 0.5 + 0.5;
	float spiral2 = sin(angle * 3.0 - r * 9.0 + TIME * 4.0) * 0.5 + 0.5;

	// Dark event-horizon center + blazing bright accretion ring + outer capture boundary
	float event_ring = smoothstep(0.11, 0.0, abs(r - 0.22));
	float outer_ring = smoothstep(0.032, 0.0, abs(r - 0.94)) * (0.55 + 0.45 * sin(angle * 18.0 - TIME * 4.0));
	float mid_swirl = smoothstep(0.95, 0.22, r) * smoothstep(0.12, 0.34, r) * pow(spiral * 0.65 + spiral2 * 0.35, 1.6);

	vec3 col = mix(rim_color.rgb, core_color.rgb, clamp(event_ring + mid_swirl * 0.7, 0.0, 1.0));
	col += vec3(0.85, 0.93, 1.0) * (event_ring * 0.8 + pulse * 0.9);

	float alpha = (event_ring * 0.95 + mid_swirl * 0.62 + outer_ring * 0.7) * fade;
	if (alpha < 0.015) {
		discard;
	}
	ALBEDO = col * (2.1 + pulse * 1.4);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
