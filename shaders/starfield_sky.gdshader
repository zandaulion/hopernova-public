shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.014, 0.016, 0.055);
uniform vec3 horizon_color : source_color = vec3(0.035, 0.03, 0.11);
uniform vec3 nebula_primary : source_color = vec3(0.18, 0.08, 0.36);
uniform vec3 nebula_secondary : source_color = vec3(0.04, 0.22, 0.34);
uniform float star_density = 135.0;
uniform float twinkle_speed = 2.4;

float hash31(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * value_noise(p);
		p = p * 2.04 + vec3(7.1, 13.7, 5.3);
		a *= 0.5;
	}
	return v;
}

float star_layer(vec3 dir, float scale, float threshold, float time_val) {
	vec3 grid = dir * scale;
	vec3 cell = floor(grid);
	vec3 local = fract(grid) - 0.5;
	float rnd = hash31(cell);
	if (rnd < threshold) {
		return 0.0;
	}
	vec3 offset = vec3(
		hash31(cell + 11.3) - 0.5,
		hash31(cell + 27.9) - 0.5,
		hash31(cell + 53.1) - 0.5
	) * 0.65;
	float dist = length(local - offset);
	float size = mix(0.03, 0.11, fract(rnd * 91.7));
	float star = smoothstep(size, 0.0, dist);
	float twinkle = 0.65 + 0.35 * sin(time_val * twinkle_speed + rnd * 62.83);
	return star * star * twinkle * mix(0.7, 2.2, fract(rnd * 37.3));
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = abs(dir.y);
	vec3 col = mix(horizon_color, zenith_color, smoothstep(0.0, 0.85, elev));

	// Flowing cosmic calligraphy nebula ribbons
	vec3 neb_p = dir * 2.6 + vec3(TIME * 0.008, -TIME * 0.004, 0.0);
	float n1 = fbm(neb_p);
	float n2 = fbm(neb_p * 1.9 + vec3(n1 * 1.4, -n1 * 0.8, 3.1));
	float band = exp(-pow((dir.y + (n1 - 0.5) * 0.65) * 2.4, 2.0));
	col += nebula_primary * pow(n2, 1.8) * band * 1.15;
	col += nebula_secondary * pow(n1 * n2, 1.5) * (0.45 + 0.55 * band) * 1.1;

	// Multi-scale crisp twinkling stars
	float s1 = star_layer(dir, star_density, 0.94, TIME);
	float s2 = star_layer(dir, star_density * 0.48, 0.965, TIME * 0.8);
	vec3 warm_star = vec3(1.0, 0.92, 0.78);
	vec3 cool_star = vec3(0.72, 0.92, 1.0);
	col += mix(cool_star, warm_star, hash31(floor(dir * star_density))) * s1;
	col += vec3(1.0, 0.96, 0.88) * s2 * 1.4;

	COLOR = col;
}
