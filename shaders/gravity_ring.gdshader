shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 ring_color : source_color = vec4(0.48, 0.78, 1.0, 1.0);
uniform vec4 active_color : source_color = vec4(1.0, 0.86, 0.45, 1.0);
uniform float active_weight : hint_range(0.0, 1.0) = 0.0;
uniform float dash_count = 24.0;
uniform float spin_speed = 0.45;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x);

	// Outer orbital boundary ring + inner faint harmonic ring
	float outer_ring = smoothstep(0.032, 0.0, abs(r - 0.94));
	float inner_ring = smoothstep(0.018, 0.0, abs(r - 0.86)) * 0.35;

	float rot_angle = angle + TIME * spin_speed * (1.0 + active_weight * 1.4);
	float dash = smoothstep(0.15, 0.55, sin(rot_angle * dash_count));
	float mask = outer_ring * (0.45 + 0.55 * dash) + inner_ring;

	// Subtle radial field haze inside the ring when active
	float haze = smoothstep(0.95, 0.45, r) * smoothstep(0.25, 0.85, r) * 0.055 * (0.3 + active_weight);

	vec3 col = mix(ring_color.rgb, active_color.rgb, active_weight);
	float power = mix(0.65, 1.25, active_weight);
	float alpha = (mask * (0.4 + 0.38 * active_weight) + haze);
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = col * power;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
