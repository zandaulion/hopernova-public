shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// A flat warning ring on a quad: dashes that turn slowly round, with a soft glow. A mine's
// "circle me" mark. Pulled in front of the planets like the mine.

#include "res://shaders/hazard_common.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0, 0.2, 0.45, 1.0);
uniform float energy = 1.6;
uniform float radius = 0.82;   // of the ring, in UV units (quad half-size = 1)
uniform float width = 0.05;
uniform float dashes = 12.0;
uniform float spin = 0.6;
uniform float pull = 8.0;

void vertex() {
	POSITION = pulled_position(MODELVIEW_MATRIX, PROJECTION_MATRIX, VERTEX, pull);
}

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	float r = length(c);
	float ang = atan(c.y, c.x) + TIME * spin;
	float dash = smoothstep(0.15, 0.3, abs(fract(ang / TAU * dashes) - 0.5) * 2.0);
	float line = 1.0 - smoothstep(width * 0.5, width, abs(r - radius));
	float glow = exp(-pow((r - radius) / (width * 3.0), 2.0)) * 0.35;
	float a = line * dash + glow;
	ALBEDO = color.rgb * a * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
