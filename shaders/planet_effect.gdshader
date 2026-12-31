shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// The animated aura round a planet with an effect (PlanetEffects.Effect). Drawn on a quad in
// the play plane, but measured along the line of sight, so it always hugs the globe.

#include "res://shaders/planet_common.gdshaderinc"

uniform int effect = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float planet_radius = 2.8;
uniform float flash = 0.0;       // 1 when something happens (a landing, a teleport), fading
uniform float strength = 1.0;    // dimmer on far zooms / unclaimed planets
uniform float heat = 0.0;        // TRAP: 0 smouldering, 0.5 after one loop, 1 after two
uniform float resting = 0.0;     // TRAP: 1 while it rests after a supernova


float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }

float noise1(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash1(i), hash1(i + 1.0), f * f * (3.0 - 2.0 * f));
}

// A soft glow hugging the rim, out to `reach` planet radii.
float rim(float rn, float reach) {
	return smoothstep(0.92, 1.0, rn) * smoothstep(reach, 1.0, rn);
}

// Rings moving through the band: dir 1 outward, -1 inward.
float rings(float rn, float dir, float speed, float count, float reach) {
	float band = smoothstep(1.0, 1.08, rn) * smoothstep(reach, reach * 0.7, rn);
	float x = fract(rn * count - TIME * speed * dir);
	return smoothstep(0.0, 0.12, x) * smoothstep(0.35, 0.12, x) * band;
}

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	rel_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - centre;
	rel_cam = CAMERA_POSITION_WORLD - centre;
}

void fragment() {
	vec3 near = nearest_to_centre();
	float r = length(near);
	vec2 p = near.xy * (r / max(length(near.xy), 0.0001));
	float rn = r / planet_radius;
	if (rn < 0.985 || rn > 1.95) {
		discard;
	}
	float a = atan(p.y, p.x); // -pi..pi
	float v = 0.0;
	vec3 col = tint.rgb;

	if (effect == 1) { // BOUNCE: a springy pulse leaping off the rim
		float pulse = fract(TIME * 0.7);
		v = rim(rn, 1.25) * (0.35 + 0.25 * sin(TIME * 5.0));
		float ring_r = 1.02 + pulse * 0.75;
		v += smoothstep(0.07, 0.0, abs(rn - ring_r)) * (1.0 - pulse) * 0.9;
	} else if (effect == 2) { // HEAVY: rings sinking into the planet
		v = rim(rn, 1.3) * 0.45 + rings(rn, -1.0, 0.45, 3.0, 1.85) * 0.7;
	} else if (effect == 3) { // REPAIR: green crosses drifting up and out
		v = rim(rn, 1.25) * (0.35 + 0.15 * sin(TIME * 2.0));
		for (int i = 0; i < 7; i++) {
			float fi = float(i);
			float t = fract(TIME * 0.32 + hash1(fi + 3.1));
			float ang = hash1(fi + 7.7) * TAU + t * 0.6;
			vec2 c = vec2(cos(ang), sin(ang)) * planet_radius * (1.08 + t * 0.75);
			vec2 d = abs(p - c);
			float s = planet_radius * 0.11;
			float plus = max(step(d.x, s * 0.32) * step(d.y, s), step(d.y, s * 0.32) * step(d.x, s));
			v += plus * (1.0 - t) * smoothstep(0.0, 0.15, t);
		}
	} else if (effect == 4) { // CHARGE: crackling arcs round the rim
		v = rim(rn, 1.2) * (0.3 + 0.3 * noise1(TIME * 9.0));
		// Lightning: short, jagged arcs (noise, not a sine, which read as a sawtooth glitch)
		// with a soft glow round each, flickering to a new place several times a second.
		for (int k = 0; k < 3; k++) {
			float fk = float(k);
			float seed = floor(TIME * 7.0 + fk * 13.0);
			float centre = hash1(seed + fk) * TAU - 3.14159;
			float span = 0.35 + hash1(seed * 1.7) * 0.4;
			float da = abs(mod(a - centre + 3.14159, TAU) - 3.14159);
			float on = smoothstep(span, span * 0.5, da);
			float arc_r = 1.1 + 0.12 * (noise1(a * 7.0 + seed * 3.0) - 0.5) + 0.05 * (noise1(a * 31.0 + seed * 5.0) - 0.5);
			float d = abs(rn - arc_r);
			v += on * (smoothstep(0.022, 0.0, d) * 1.5 + smoothstep(0.08, 0.0, d) * 0.4);
		}
		col = mix(tint.rgb, vec3(0.85, 0.97, 1.0), 0.3 + 0.25 * noise1(TIME * 11.0));
	} else if (effect == 5) { // TELEPORT: a portal spiral turning round the planet
		float sp = sin(a * 3.0 + log(rn) * 14.0 - TIME * 4.0);
		float band = smoothstep(1.0, 1.1, rn) * smoothstep(1.85, 1.3, rn);
		v = smoothstep(0.3, 1.0, sp) * band * 0.85 + rim(rn, 1.2) * 0.4;
	} else if (effect == 6) { // MAGNET: field lines pulled inward, red and blue poles
		v = rings(rn, -1.0, 0.9, 4.0, 1.9) * 0.6 * (0.6 + 0.4 * abs(sin(a)));
		v += rim(rn, 1.15) * 0.35;
		col = mix(vec3(0.4, 0.6, 1.0), vec3(1.0, 0.35, 0.35), step(0.0, p.y));
	} else if (effect == 7) { // SHIELD: six curved plates turning slowly, a light sweeping round
		float turn = fract((a + TIME * 0.25) / TAU * 6.0);
		float plate = smoothstep(0.05, 0.075, turn) * smoothstep(0.95, 0.925, turn);
		float fill = smoothstep(1.13, 1.33, rn) * smoothstep(1.36, 1.345, rn);
		float edge = smoothstep(0.022, 0.006, abs(rn - 1.345));
		float sweep = pow(0.5 + 0.5 * cos(a - TIME * 1.6), 6.0);
		v = plate * (fill * (0.22 + sweep * 0.35) + edge * (0.6 + sweep * 0.6)) + rim(rn, 1.12) * 0.3;
	} else if (effect == 8) { // STICKY: a wobbling layer of goo, with drips below
		float edge_r = 1.09 + 0.05 * sin(a * 5.0 + TIME * 1.3) + 0.035 * sin(a * 9.0 - TIME * 2.1);
		v = smoothstep(edge_r, edge_r - 0.04, rn) * smoothstep(0.97, 1.0, rn) * 0.55;
		v += smoothstep(0.03, 0.0, abs(rn - edge_r)) * 0.5;
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float t = fract(TIME * 0.35 + hash1(fi + 1.3));
			float ang = -1.5708 + (hash1(fi + 5.0) - 0.5) * 1.6;
			vec2 c = vec2(cos(ang), sin(ang)) * planet_radius * (1.1 + t * 0.6);
			float d = length((p - c) * vec2(1.0, 0.7));
			v += smoothstep(planet_radius * 0.07, planet_radius * 0.03, d) * (1.0 - t) * 0.8;
		}
	} else if (effect == 9) { // REPEL: rings pushed outward
		v = rim(rn, 1.25) * 0.4 + rings(rn, 1.0, 0.6, 3.0, 1.9) * 0.75;
	} else if (effect == 10) { // TRAP: an unstable star, breathing faster and flaring further as it heats
		float rate = mix(0.7, 3.2, heat);
		float breath = 0.5 + 0.5 * sin(TIME * rate * TAU);
		float reach = mix(1.34, 1.6, heat) + 0.06 * breath;
		// Flame tongues: a ragged edge that licks outward.
		float tongue = noise1(a * 4.0 + TIME * (1.2 + heat * 3.0)) * 0.6 + noise1(a * 11.0 - TIME * 2.3) * 0.4;
		float edge = 1.0 + (reach - 1.0) * (0.45 + 0.55 * tongue);
		v = smoothstep(0.95, 1.0, rn) * smoothstep(edge, 1.0, rn) * (0.7 + 0.5 * breath + heat * 0.3);
		// Embers drifting off it even when cold: it is never quite still.
		for (int i = 0; i < 6; i++) {
			float fi = float(i);
			float t = fract(TIME * (0.25 + heat * 0.5) + hash1(fi + 2.3));
			float ang = hash1(fi + 9.1) * TAU + t * 0.4;
			vec2 c = vec2(cos(ang), sin(ang)) * planet_radius * (1.05 + t * 0.7);
			v += smoothstep(planet_radius * 0.06, planet_radius * 0.015, length(p - c)) * (1.0 - t) * 0.9;
		}
		// Rays once it is hot: thin spokes flickering out past the flames.
		float spokes = pow(abs(sin(a * 6.0 + noise1(TIME * 3.0) * 2.0)), 24.0);
		v += heat * spokes * smoothstep(1.0, 1.1, rn) * smoothstep(1.9, 1.15, rn) * (0.4 + 0.6 * breath);
		// A warning ring pulled in towards the planet, faster the hotter it is.
		v += rings(rn, -1.0, 0.4 + heat * 1.2, 2.0, 1.9) * (0.15 + heat * 0.5);
		col = mix(tint.rgb, vec3(1.0, 0.97, 0.9), heat * breath * 0.6);
		// Resting after a blast: only a thin grey ember of a rim.
		v = mix(v, rim(rn, 1.12) * (0.25 + 0.1 * breath), resting);
		col = mix(col, vec3(0.55, 0.5, 0.6), resting);
	}

	v += flash * smoothstep(0.08, 0.0, abs(rn - (1.05 + (1.0 - flash) * 0.8))) * 1.5;
	v *= strength;
	if (v < 0.003) {
		discard;
	}
	ALBEDO = col * 1.6;
	ALPHA = clamp(v, 0.0, 1.0);
}
