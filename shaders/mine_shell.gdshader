shader_type spatial;
render_mode cull_back;

// A void mine: a dark armoured ball of riveted plates with a glowing seam round its
// middle and warning lights that blink in turn. `danger` is the light colour.
// Used for the shell, the spikes (is_spike) and their glowing tips.

#include "res://shaders/hazard_common.gdshaderinc"

uniform vec4 plate_color : source_color = vec4(0.13, 0.12, 0.17, 1.0);
uniform vec4 danger : source_color = vec4(1.0, 0.16, 0.38, 1.0);
uniform float energy = 2.4;
uniform bool is_spike = false;
uniform float phase = 0.0;
uniform float pull = 8.0;

varying vec3 obj;
varying vec3 obj_n;

void vertex() {
	obj = VERTEX;
	obj_n = NORMAL;
	POSITION = pulled_position(MODELVIEW_MATRIX, PROJECTION_MATRIX, VERTEX, pull);
}

void fragment() {
	float blink = 0.5 + 0.5 * sin(TIME * 5.0 + phase);
	if (is_spike) {
		// Brushed metal, hotter and redder toward the tip (y up the cone).
		float tip = smoothstep(0.05, 0.27, obj.y);
		ALBEDO = mix(vec3(0.42, 0.42, 0.5), danger.rgb, tip * 0.7);
		METALLIC = 0.85;
		ROUGHNESS = 0.3;
		EMISSION = danger.rgb * tip * tip * energy * (0.6 + 0.8 * blink);
	} else {
		vec3 n = normalize(obj_n);
		float lat = asin(clamp(n.y, -1.0, 1.0));
		float lon = atan(n.z, n.x);
		// Plates: a grid in latitude/longitude, with a dark groove between them.
		float gu = abs(fract(lon / (TAU / 8.0)) - 0.5);
		float gv = abs(fract(lat / (PI / 6.0)) - 0.5);
		float groove = 1.0 - smoothstep(0.42, 0.48, max(gu, gv));
		// Rivets near each plate's corners.
		vec2 cell = vec2(fract(lon / (TAU / 8.0)), fract(lat / (PI / 6.0)));
		float rivet = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 c = vec2(float(i % 2) * 0.7 + 0.15, float(i / 2) * 0.7 + 0.15);
			rivet = max(rivet, 1.0 - smoothstep(0.03, 0.06, length(cell - c)));
		}
		float wear = fbm3(obj * 7.0);
		vec3 base = plate_color.rgb * (0.8 + wear * 0.5);
		base = mix(base * 0.35, base, groove);
		base = mix(base, vec3(0.5, 0.5, 0.58), rivet * 0.6);
		ALBEDO = base;
		METALLIC = 0.75;
		ROUGHNESS = 0.38 + wear * 0.3;
		// The seam round the middle glows; it beats like a heart.
		float seam = 1.0 - smoothstep(0.03, 0.07, abs(n.y));
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		EMISSION = danger.rgb * (seam * energy * (0.5 + blink) + rim * 0.5);
	}
}
