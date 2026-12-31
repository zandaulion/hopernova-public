// Shared by the meteor, comet and mine shaders.

// Draw in front of the planets without changing where the thing is on screen: the vertex
// keeps its projected x/y, but its depth is taken from a point `pull` metres nearer the
// camera. A planet's globe (or its glowing atmosphere) can then never cut it, and its own
// parts still hide each other properly, which turning the depth test off would not do.
vec4 pulled_position(mat4 modelview, mat4 projection, vec3 vertex, float pull) {
	vec4 vp = modelview * vec4(vertex, 1.0);
	vec4 clip = projection * vp;
	// Never past the camera: at most 60% of the way to it.
	float p = min(pull, -vp.z * 0.6);
	vec4 near_clip = projection * vec4(vp.xy, vp.z + p, 1.0);
	return vec4(clip.xy * (near_clip.w / clip.w), near_clip.z, near_clip.w);
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453123);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), u.x),
			mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), u.x), u.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), u.x),
			mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), u.x), u.y), u.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

// Distance to the nearest cell edge of a 3D Voronoi pattern (0 on a crack).
float cell_edge(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int z = -1; z <= 1; z++)
	for (int y = -1; y <= 1; y++)
	for (int x = -1; x <= 1; x++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 o = hash33(i + g);
		float d = length(g + o - f);
		if (d < d1) {
			d2 = d1;
			d1 = d;
		} else if (d < d2) {
			d2 = d;
		}
	}
	return d2 - d1;
}
