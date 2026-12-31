shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// A painted nebula behind everything. The plane follows the camera, but the painting is
// pinned to world space, so it shows true parallax for its depth. 980 (the universe) is a
// whole number of tiles in both directions, so wrapping round the universe never jumps.
uniform sampler2D tex_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_b : source_color, filter_linear_mipmap, repeat_enable;
uniform float mix_t = 0.0;          // 0 = tex_a, 1 = tex_b (crossfade between regions)
uniform vec2 tile = vec2(490.0, 245.0);
uniform float brightness = 0.85;

varying vec2 world_xy;

void vertex() {
	world_xy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy;
}

void fragment() {
	vec2 uv = vec2(world_xy.x, -world_xy.y) / tile;
	vec3 c = mix(texture(tex_a, uv).rgb, texture(tex_b, uv).rgb, mix_t);
	// Broad light and dark swells, periodic with the universe, so repeats of the painting
	// never look identical side by side.
	vec2 p = world_xy * (6.2831853 / 980.0);
	float swell = 0.82 + 0.12 * sin(p.x * 2.0 + 1.3) * sin(p.y * 3.0 + 0.4) + 0.08 * sin(p.x * 5.0 + p.y * 3.0);
	ALBEDO = c * brightness * swell;
}
