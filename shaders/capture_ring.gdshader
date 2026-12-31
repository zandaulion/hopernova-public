shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// The ring round a cluster: one segment for its beacon (at the top), then one per planet,
// clockwise. Claimed segments light up in the owner's colour; a captured cluster's ring
// closes its gaps and glows. On a cluster someone else holds (held = 1), the ring glows in
// their colour (off_color) and the segments lit on it are the viewer's takeover progress.

uniform vec4 on_color : source_color = vec4(1.0, 0.8, 0.34, 1.0);
uniform vec4 off_color : source_color = vec4(0.5, 0.54, 0.62, 1.0);
uniform float ring_radius = 50.0;   // world units
uniform float half_size = 52.0;     // half the quad's side, world units
uniform float width = 0.32;         // half the line's thickness, world units
uniform float segments = 20.0;      // planets, plus 1 when the beacon has a segment
uniform float beacon_seg = 1.0;     // 1: segment 0 is the beacon (solo); 0: planets only (match)
uniform float beacon_lit = 0.0;     // segment 0
uniform float planets_lit = 0.0;    // segments 1..planets_lit
uniform float complete = 0.0;       // 0..1, eased by the script
uniform float sweep = 1.0;          // capture: 0..1, the light running round the ring
uniform float flash = 0.0;          // capture: 1 at the end of the sweep, fading
uniform float held = 0.0;           // 0..1: another player owns the cluster

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * half_size;
	p.y = -p.y;
	float r = length(p);
	float w = width * (1.0 + flash * 1.6);
	float line = smoothstep(w, w * 0.35, abs(r - ring_radius));
	float glow = smoothstep(width * (7.0 + flash * 14.0), 0.0, abs(r - ring_radius)) * max(max(complete, flash), held * 0.75);
	if (line + glow < 0.004) {
		discard;
	}

	// Clockwise from the top, 0..1.
	float a = fract(atan(p.x, p.y) / 6.2831853 + 1.0);
	float s = a * segments;
	float seg = floor(s);
	float f = fract(s);
	float gap = smoothstep(0.0, 0.06, f) * smoothstep(1.0, 0.94, f);
	gap = mix(gap, 1.0, complete);

	float lit = (beacon_seg > 0.5 && seg < 0.5) ? beacon_lit : step(seg + 1.0 - beacon_seg, planets_lit);
	// While a capture plays, the light runs clockwise round the ring, a bright head first.
	// (sweep rests at 1 once done, so on someone else's ring it must not light everything.)
	float swept = step(a, sweep) * (1.0 - held);
	float head = smoothstep(0.08, 0.0, abs(a - sweep)) * step(sweep, 0.999);
	lit = max(lit, max(complete, swept));
	gap = mix(gap, 1.0, swept);
	vec3 col = mix(off_color.rgb * mix(0.55, 1.2, held), on_color.rgb * 1.25, lit);
	float alpha = line * gap * mix(mix(0.32, 0.8, held), 0.85, lit) + glow * (0.16 + flash * 0.5) + line * head * 1.5;
	// A slow shimmer running round a captured ring.
	alpha *= 1.0 + complete * 0.35 * sin(a * 6.2831853 * 3.0 - TIME * 1.2);
	ALBEDO = col * (1.0 + complete * 0.6 + flash * 2.0 + head * 2.0);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
