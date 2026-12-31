shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Sparse twinkling stars on a plane between the backdrop and the planets: a second depth
// that moves at its own speed. Cells repeat every 980 units, like the universe.
uniform float cell = 2.0;           // 980 / cell must be a whole number
uniform float density = 0.07;       // share of cells with a star
uniform float brightness = 1.6;

varying vec2 world_xy;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	world_xy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy;
}

void fragment() {
	float n = 980.0 / cell;
	vec2 g = world_xy / cell;
	vec2 id = mod(floor(g), n);
	vec2 f = fract(g) - 0.5;
	float r = hash(id);
	vec3 col = vec3(0.0);
	if (r < density) {
		vec2 off = (vec2(hash(id + 7.1), hash(id + 3.7)) - 0.5) * 0.6;
		float size = mix(0.04, 0.12, hash(id + 1.9));
		float d = length(f - off);
		float s = smoothstep(size, 0.0, d);
		float tw = 0.6 + 0.4 * sin(TIME * mix(1.0, 3.0, hash(id + 5.5)) + r * 60.0);
		vec3 tint = mix(vec3(0.7, 0.9, 1.0), vec3(1.0, 0.9, 0.75), hash(id + 9.3));
		col = tint * s * s * tw * brightness;
	}
	ALBEDO = col;
}
