shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 ring_color : source_color = vec4(0.25, 0.96, 1.0, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float glow_strength = 3.2;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float target_r = mix(0.12, 0.95, progress);
	float thickness = mix(0.14, 0.025, progress);
	float ring = smoothstep(thickness, 0.0, abs(r - target_r));
	float fade = (1.0 - progress) * (1.0 - progress);
	float alpha = ring * fade;
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = ring_color.rgb * glow_strength;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
