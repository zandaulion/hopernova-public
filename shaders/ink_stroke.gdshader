shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.86, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.68, 0.25, 1.0);
uniform vec4 ember_color : source_color = vec4(1.0, 0.42, 0.72, 1.0);
uniform float glow_intensity : hint_range(0.5, 6.0) = 2.6;
uniform float evaporation : hint_range(0.0, 1.0) = 0.0;
uniform float flow_speed = 2.6;
uniform float is_repulsor : hint_range(0.0, 1.0) = 0.0;
uniform float bounce_flash : hint_range(0.0, 1.0) = 0.0;
uniform float stroke_length = 4.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm2d(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * noise2d(p);
		p = p * 2.13 + vec2(4.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float len_u = UV.x * max(stroke_length, 1.0);
	float dist_center = abs(UV.y - 0.5) * 2.0;

	// Tapered calligraphic tips (Slipstream ends in a crisp glowing arrow point)
	float tip_start = smoothstep(0.0, 0.07, UV.x);
	float tip_end = smoothstep(1.0, mix(0.93, 0.88, is_repulsor), UV.x);
	float tip_mask = tip_start * tip_end;

	vec2 flow_uv = vec2(len_u * 1.4 - TIME * flow_speed, UV.y * 3.5);
	float n = fbm2d(flow_uv);
	float fine_spark = noise2d(vec2(len_u * 8.0 - TIME * 4.5, UV.y * 12.0));

	// Directional Slipstream chevrons (>>>) racing strictly from start (UV.x=0) to end (UV.x=1)
	float chev_coord = fract(len_u * 0.72 + dist_center * 0.44 - TIME * 2.9);
	float chevron = smoothstep(0.14, 0.28, chev_coord) * smoothstep(0.54, 0.34, chev_coord) * smoothstep(0.95, 0.18, dist_center);
	float side_rails = smoothstep(0.86, 0.68, dist_center) * smoothstep(0.46, 0.64, dist_center) * 0.42;

	// Matter ink: solid bright core; Slipstream ink: translucent energy channel + vivid chevrons
	float matter_core = smoothstep(0.62, 0.0, dist_center);
	float matter_body = smoothstep(1.0, 0.15, dist_center) * tip_mask;

	float slip_body = (smoothstep(1.0, 0.1, dist_center) * 0.36 + chevron * 0.92 + side_rails) * tip_mask;
	float body = mix(matter_body, slip_body, is_repulsor);
	float core = mix(matter_core, clamp(chevron * 1.25 + smoothstep(0.28, 0.0, dist_center) * 0.45, 0.0, 1.0), is_repulsor);

	// Evaporation dissolve
	float dissolve_field = n * 0.72 + (1.0 - dist_center) * 0.35 + (1.0 - UV.x) * 0.12;
	float evap_thresh = evaporation * 1.18;
	float alive_mask = smoothstep(evap_thresh - 0.12, evap_thresh + 0.08, dissolve_field);
	float ember_band = smoothstep(evap_thresh - 0.06, evap_thresh + 0.04, dissolve_field)
		* (1.0 - smoothstep(evap_thresh + 0.04, evap_thresh + 0.16, dissolve_field));

	float flicker = 1.0 - evaporation * 0.25 * (0.5 + 0.5 * sin(TIME * 38.0 + len_u * 5.0));

	vec3 col = mix(edge_color.rgb, core_color.rgb, pow(core, 0.85));
	col += edge_color.rgb * mix(n * 0.45, chevron * 0.85, is_repulsor);
	col += vec3(1.0) * smoothstep(0.84, 0.98, fine_spark) * 1.15;
	col = mix(col, ember_color.rgb * 1.4, ember_band * smoothstep(0.15, 0.5, evaporation));
	col += vec3(0.7, 1.0, 1.0) * bounce_flash * 1.8;

	float alpha = body * alive_mask * flicker;
	if (alpha < 0.015) {
		discard;
	}

	ALBEDO = col * (glow_intensity + bounce_flash * 1.6);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
