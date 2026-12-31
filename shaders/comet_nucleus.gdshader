shader_type spatial;
render_mode cull_back;

// A fuel comet's head: a chunk of golden ice, faceted and frosted, lit from inside so it
// glows through its thin edges. `spent` dims it while it recharges.

#include "res://shaders/hazard_common.gdshaderinc"

uniform vec4 ice_color : source_color = vec4(1.0, 0.9, 0.62, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.72, 0.22, 1.0);
uniform float energy = 2.6;
uniform float spent = 0.0;
uniform float seed = 0.0;
uniform float pull = 8.0;

varying vec3 obj;

void vertex() {
	obj = VERTEX + vec3(seed * 5.1, seed * 2.3, seed * 7.7);
	VERTEX += NORMAL * (fbm3(obj * 2.2) - 0.5) * 0.16;
	POSITION = pulled_position(MODELVIEW_MATRIX, PROJECTION_MATRIX, VERTEX, pull);
}

void fragment() {
	float facet = cell_edge(obj * 3.2);
	float frost = fbm3(obj * 9.0);
	float edge_line = 1.0 - smoothstep(0.0, 0.08, facet);
	ALBEDO = ice_color.rgb * (0.55 + frost * 0.5);
	ROUGHNESS = 0.25 + frost * 0.35;
	METALLIC = 0.35;
	SPECULAR = 0.8;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float twinkle = 0.8 + 0.2 * sin(TIME * 4.0 + facet * 30.0);
	vec3 e = glow_color.rgb * (0.55 + rim * 1.4 + edge_line * 0.9 * twinkle);
	EMISSION = e * energy * mix(1.0, 0.12, spent);
}
