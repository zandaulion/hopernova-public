shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// A flowing tail on a flat quad: UV.x runs from the head (0) to the tip (1), UV.y across.
// Two colours fade along it, the edge is torn by moving noise so it looks like flame or
// gas streaming away, and it narrows to the tip. Additive; pulled in front of the planets
// like the head (so the head still covers the root of its tail).

#include "res://shaders/hazard_common.gdshaderinc"

uniform vec4 head_color : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform vec4 tail_color : source_color = vec4(1.0, 0.3, 0.1, 1.0);
uniform float energy = 2.2;
uniform float flow = 2.6;      // how fast the noise streams down the tail
uniform float taper = 1.3;     // >1: narrows faster
uniform float tear = 0.55;     // how ragged the edge is
uniform float seed = 0.0;
uniform float pull = 8.0;

void vertex() {
	POSITION = pulled_position(MODELVIEW_MATRIX, PROJECTION_MATRIX, VERTEX, pull);
}

void fragment() {
	float x = UV.x;
	float y = (UV.y - 0.5) * 2.0;
	float width = pow(1.0 - x, taper) * 0.92 + 0.04;
	vec3 p = vec3(x * 4.0 - TIME * flow, y * 2.0, seed * 3.1);
	float n = fbm3(p * 1.6);
	float n2 = fbm3(p * 3.7 + vec3(0.0, 0.0, TIME * 0.6));
	float edge = abs(y) / width + (n - 0.5) * tear * 2.0;
	float body = 1.0 - smoothstep(0.35, 1.0, edge);
	float core = 1.0 - smoothstep(0.0, 0.45, abs(y) / width);
	float along = pow(1.0 - x, 0.8) * smoothstep(0.0, 0.05, x + 0.02);
	float a = body * along * (0.55 + n2 * 0.6);
	vec3 col = mix(head_color.rgb, tail_color.rgb, smoothstep(0.0, 0.7, x));
	col = mix(col, vec3(1.0), core * (1.0 - x) * 0.45);
	ALBEDO = col * a * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
