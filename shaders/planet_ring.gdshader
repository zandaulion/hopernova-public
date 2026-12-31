shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

// The gold ring round a GILDED_RINGED planet. It is tilted towards the camera, so in true
// 3D its front half passes in front of a ship standing on the planet, which reads as the ring
// cutting through the ship. So the ring keeps where it is on screen, but its front half
// takes its depth from just in front of the globe where it crosses the globe, and from
// behind the plane the ships fly in everywhere else: the globe still hides its back half,
// it still crosses the globe's face, and ships are always drawn over it.
// Planetoid greys it with the rest of an unowned planet (ring_color, emission_color).

uniform vec4 ring_color : source_color = vec4(1.0, 0.85, 0.4, 0.72);
uniform vec4 emission_color : source_color = vec4(1.0, 0.85, 0.4, 1.0);
uniform float emission_energy = 1.1;
uniform float planet_radius = 2.6;
// How far behind the ships' plane the ring sits where it is off the globe.
uniform float behind = 0.9;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 to_centre = MODEL_MATRIX[3].xyz - cam;
	// Along the line of sight, so what moves is the depth and never the place on screen.
	float dist = length(world - cam);
	vec3 d = (world - cam) / dist;
	float mid = dot(to_centre, d);
	float b = length(to_centre - d * mid);
	if (dist < mid) { // the front half
		float r = planet_radius;
		// Clear of the globe: more so near its edge, where the surface curves away fastest
		// between one vertex and the next.
		float clear = 0.06 + 0.16 * r * smoothstep(r * 0.6, r * 0.9, b);
		float target = b < r ? mid - sqrt(r * r - b * b) - clear
			: mid - clear + (behind + clear) * smoothstep(r, r * 1.12, b);
		dist = max(dist, target);
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(cam + d * dist, 1.0);
}

void fragment() {
	ALBEDO = ring_color.rgb;
	ALPHA = ring_color.a;
	ROUGHNESS = 0.2;
	METALLIC = 0.55;
	EMISSION = emission_color.rgb * emission_energy;
}
