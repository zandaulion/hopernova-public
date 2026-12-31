shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// A round glow on a camera-facing quad: the heat haze round a meteor, a comet's coma.
// A few slow wisps keep it from looking like a flat disc.

#include "res://shaders/hazard_common.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0, 0.5, 0.2, 1.0);
uniform float energy = 1.2;
uniform float wisp = 0.35;
uniform float seed = 0.0;
uniform float pull = 8.0;

void vertex() {
	// Billboard: the quad always faces the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	// Pulled like the solid part it surrounds, which then hides the glow behind itself.
	POSITION = pulled_position(MODELVIEW_MATRIX, PROJECTION_MATRIX, VERTEX, pull);
}

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	float r = length(c);
	float ang = atan(c.y, c.x);
	float n = fbm3(vec3(cos(ang) * 1.5, sin(ang) * 1.5, TIME * 0.4 + seed));
	float g = exp(-r * r * 3.2) * (1.0 - wisp + wisp * n * 1.6);
	g *= 1.0 - smoothstep(0.8, 1.0, r);
	ALBEDO = color.rgb * g * energy;
	ALPHA = clamp(g, 0.0, 1.0);
}
