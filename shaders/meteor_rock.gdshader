shader_type spatial;
render_mode cull_back;

// A meteor's rock: a lumpy basalt boulder with lava glowing in its cracks and a hot rim on
// the side it is flying into. `tint` recolours the lava (defense comets wear their owner's
// colour). Drawn over the planets (hazard_common: pulled_position).

#include "res://shaders/hazard_common.gdshaderinc"

uniform vec4 rock_color : source_color = vec4(0.11, 0.085, 0.09, 1.0);
uniform vec4 lava_color : source_color = vec4(1.0, 0.42, 0.12, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.86, 0.5, 1.0);
uniform float lava_energy = 3.2;
uniform float lump = 0.22;
uniform float seed = 0.0;
uniform float crack_scale = 2.6;
uniform vec3 heading = vec3(1.0, 0.0, 0.0); // flight direction, world space
uniform float pull = 8.0;

varying vec3 obj;

void vertex() {
	obj = VERTEX * 1.0 + vec3(seed * 7.13, seed * 3.7, seed * 1.9);
	float n = fbm3(obj * 1.7);
	VERTEX += NORMAL * (n - 0.5) * lump * 2.0;
	POSITION = pulled_position(MODELVIEW_MATRIX, PROJECTION_MATRIX, VERTEX, pull);
}

void fragment() {
	float grain = fbm3(obj * 6.0);
	// Cracks: Voronoi edges, warped so they wander, and only where the noise opens them.
	vec3 warp = vec3(fbm3(obj * 2.1), fbm3(obj * 2.1 + 5.2), fbm3(obj * 2.1 + 9.7)) - 0.5;
	float crack = cell_edge(obj * crack_scale + warp * 1.4);
	float open = smoothstep(0.35, 0.65, fbm3(obj * 1.3 + 2.0));
	float lava = (1.0 - smoothstep(0.0, 0.06, crack)) * open;
	// Pores and pits darken; dust lightens the high spots.
	vec3 base = rock_color.rgb * (0.65 + grain * 0.8);
	ALBEDO = mix(base, lava_color.rgb * 0.4, lava * 0.6);
	ROUGHNESS = 0.82 - grain * 0.2;
	METALLIC = 0.05;
	// Lava pulses slowly, brighter where the cracks are widest.
	float pulse = 0.75 + 0.25 * sin(TIME * 3.0 + grain * 9.0 + seed * 5.0);
	vec3 e = mix(lava_color.rgb, hot_color.rgb, lava * lava) * lava * lava_energy * pulse;
	// The face it flies into is heated: a hot glow there, fading round the back.
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float front = clamp(dot(wn, normalize(heading)), 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	e += lava_color.rgb * (front * front * front * 0.9 + rim * 0.6);
	EMISSION = e;
}
