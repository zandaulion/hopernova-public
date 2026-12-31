shader_type spatial;
render_mode unshaded, cull_front, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// The glow round a planet, in its owner's colour: brightest where it meets the globe and gone
// before the end of the shell it is drawn on, so no edge of that shell ever shows. Only the
// far side of the shell is drawn: the globe and the ships are always in front of it. The
// light on the globe's own edge is planet_surface's rim.

#include "res://shaders/planet_common.gdshaderinc"

uniform vec4 rim_color : source_color = vec4(0.45, 0.72, 1.0, 1.0);
uniform float intensity : hint_range(0.1, 4.0) = 1.65;
uniform float pulse_speed = 1.8;
uniform float planet_radius = 2.8;
uniform float reach = 1.2; // where the glow ends, in planet radii

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	rel_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - centre;
	rel_cam = CAMERA_POSITION_WORLD - centre;
}

void fragment() {
	float b = length(nearest_to_centre()) / planet_radius;
	float t = clamp((b - 1.0) / (reach - 1.0), 0.0, 1.0);
	float glow = pow(1.0 - t, 2.2);
	// A firmer line right on the globe, so the owner's colour reads at any zoom.
	glow += 0.55 * smoothstep(0.34, 0.12, t);
	float pulse = 0.88 + 0.12 * sin(TIME * pulse_speed);
	ALBEDO = rim_color.rgb * intensity * pulse * 0.62;
	ALPHA = clamp(glow * 0.8, 0.0, 1.0);
}
